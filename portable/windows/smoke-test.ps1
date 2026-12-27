<#
.SYNOPSIS
    Smoke-tests a staged ReOpenSCAD v2 Windows x64 portable package.

.DESCRIPTION
    Copies the staged portable directory into a temporary path containing spaces,
    then verifies:
    - Required package files are present.
    - CLI commands: --help, guide, check (pass + expected failure), info, render (PNG), export (STL).
    - Embedded viewer server: /api/viewer, /, /style.css, /js/main.js, /icon.svg, /api/designs.
    - Portable state persistence under data\cache\reopenscad\ (XDG_CACHE_HOME).
    - Clean shutdown via POST /api/quit (using X-Viewer-Token without logging it) and restart persistence.

    Does not modify the staged directory or write outside the temporary test directory.

.PARAMETER StagedDir
    Path to the staged portable folder containing reopenscad.exe.

.PARAMETER Port
    Loopback port for temporary viewer verification (default: 7385).

.PARAMETER TimeoutSeconds
    Maximum wait time for the viewer HTTP server to become ready (default: 25).

.PARAMETER LogDir
    Optional directory where viewer stdout/stderr logs are saved.

.PARAMETER KeepTemp
    Keep the temporary copy after completion for inspection.

.EXAMPLE
    .\portable\windows\smoke-test.ps1 -StagedDir .\dist\ReOpenSCAD-Portable-Windows-x64

.PREREQUISITES
    Windows with PowerShell 5.1 or PowerShell 7. No administrator privileges required.

.EXIT CODES
    0 - All smoke tests passed.
    2 - Invalid input or missing prerequisite; tests were not executed.
    3 - One or more smoke tests failed.

.ROLLBACK
    The script operates exclusively inside a temporary copy and removes it automatically unless -KeepTemp is passed.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$StagedDir,

    [ValidateRange(1, 65535)]
    [int]$Port = 7385,

    [ValidateRange(5, 120)]
    [int]$TimeoutSeconds = 25,

    [string]$LogDir = '',

    [switch]$KeepTemp
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Write-Log {
    param(
        [Parameter(Mandatory)][string]$Level,
        [Parameter(Mandatory)][string]$Message
    )
    $ts = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ')
    Write-Host "[$ts] [$Level] $Message"
}

function Assert-SafeTargetPath {
    param([Parameter(Mandatory)][string]$PathValue)

    if ([string]::IsNullOrWhiteSpace($PathValue)) {
        throw "Path must not be empty or whitespace."
    }
    $resolved = [IO.Path]::GetFullPath($PathValue).TrimEnd('\')
    $root = [IO.Path]::GetPathRoot($resolved).TrimEnd('\')
    if ($resolved -eq $root) {
        throw "Refusing to use drive root '$resolved'."
    }
    $blocked = @(
        $env:SystemRoot,
        $env:ProgramFiles,
        ${env:ProgramFiles(x86)},
        $env:USERPROFILE
    ) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | ForEach-Object { $_.TrimEnd('\') }

    foreach ($b in $blocked) {
        if ($resolved -ieq $b) {
            throw "Refusing to use protected directory '$resolved'."
        }
    }
    return $resolved
}

function Invoke-CliCheck {
    param(
        [Parameter(Mandatory)][string]$ExePath,
        [Parameter(Mandatory)][string[]]$Arguments,
        [Parameter(Mandatory)][int]$ExpectedExitCode,
        [Parameter(Mandatory)][string]$WorkDir,
        [Parameter(Mandatory)][string]$Label
    )

    Write-Log 'INFO' "CLI [$Label]: reopenscad.exe $($Arguments -join ' ')"
    $previousLocation = Get-Location
    try {
        Set-Location -LiteralPath $WorkDir
        $output = & $ExePath @Arguments 2>&1
        $exitCode = $LASTEXITCODE
    } finally {
        Set-Location -LiteralPath $previousLocation
    }

    if ($exitCode -ne $ExpectedExitCode) {
        $text = ($output | Out-String).Trim()
        throw "CLI [$Label] exited with $exitCode (expected $ExpectedExitCode). Output: $text"
    }
    return ($output | Out-String)
}

function Wait-ForViewer {
    param(
        [Parameter(Mandatory)][int]$ViewerPort,
        [Parameter(Mandatory)][int]$WaitSeconds
    )

    $deadline = [DateTime]::UtcNow.AddSeconds($WaitSeconds)
    $uri = "http://127.0.0.1:$ViewerPort/api/viewer"
    while ([DateTime]::UtcNow -lt $deadline) {
        try {
            $resp = Invoke-RestMethod -Uri $uri -Method Get -TimeoutSec 2
            if ($resp.viewer -eq 'reopenscad') {
                return
            }
        } catch {
            Start-Sleep -Milliseconds 250
        }
    }
    throw "Viewer did not respond with viewer='reopenscad' at $uri within $WaitSeconds s."
}

function Start-PortableViewer {
    param(
        [Parameter(Mandatory)][string]$ExePath,
        [Parameter(Mandatory)][string]$DesignPath,
        [Parameter(Mandatory)][int]$ViewerPort,
        [Parameter(Mandatory)][string]$WorkDir,
        [Parameter(Mandatory)][string]$StdOutPath,
        [Parameter(Mandatory)][string]$StdErrPath
    )

    $argList = @('open', "`"$DesignPath`"", '--port', "$ViewerPort", '--no-browser')
    $proc = Start-Process -FilePath $ExePath `
        -ArgumentList $argList `
        -WorkingDirectory $WorkDir `
        -RedirectStandardOutput $StdOutPath `
        -RedirectStandardError $StdErrPath `
        -PassThru `
        -NoNewWindow
    return $proc
}

function Stop-PortableViewer {
    param(
        [Parameter(Mandatory)][System.Diagnostics.Process]$Process,
        [Parameter(Mandatory)][int]$ViewerPort,
        [Parameter(Mandatory)][string]$StateDir
    )

    if (-not $Process.HasExited) {
        $infoFile = Join-Path $StateDir "viewer-$ViewerPort.json"
        if (Test-Path -LiteralPath $infoFile -PathType Leaf) {
            try {
                $info = Get-Content -LiteralPath $infoFile -Raw -Encoding utf8 | ConvertFrom-Json
                if ($null -ne $info.token -and -not [string]::IsNullOrWhiteSpace([string]$info.token)) {
                    $headers = @{ 'X-Viewer-Token' = [string]$info.token }
                    Invoke-RestMethod -Uri "http://127.0.0.1:$ViewerPort/api/quit" -Method Post -Headers $headers -TimeoutSec 3 | Out-Null
                    $null = $Process.WaitForExit(5000)
                }
            } catch {
                Write-Log 'WARN' "Graceful /api/quit failed ($($_.Exception.Message)); falling back to process stop."
            }
        }
    }

    if (-not $Process.HasExited) {
        Stop-Process -Id $Process.Id -Force -ErrorAction SilentlyContinue
        $null = $Process.WaitForExit(3000)
    }
}

# Validate input preconditions (exit code 2 on failure)
try {
    $resolvedStaged = Assert-SafeTargetPath -PathValue $StagedDir
    if (-not (Test-Path -LiteralPath $resolvedStaged -PathType Container)) {
        throw "StagedDir does not exist or is not a directory: '$resolvedStaged'."
    }
} catch {
    Write-Log 'ERROR' $_.Exception.Message
    exit 2
}

$requiredFiles = @(
    'reopenscad.exe',
    'Start-ReOpenSCAD.cmd',
    'README-PORTABLE.md',
    'BUILD-INFO.txt',
    'LICENSE',
    'examples\starter-case.reopenscad',
    'designs\README.md'
)

foreach ($rel in $requiredFiles) {
    $p = Join-Path $resolvedStaged $rel
    if (-not (Test-Path -LiteralPath $p -PathType Leaf)) {
        Write-Log 'ERROR' "Missing required staged file: '$p'"
        exit 2
    }
}

if (-not $PSCmdlet.ShouldProcess($resolvedStaged, "Run portable smoke tests against temporary copy on 127.0.0.1:$Port")) {
    exit 0
}

$tempBase = Join-Path ([IO.Path]::GetTempPath()) ("ReOpenSCAD Portable Smoke " + [Guid]::NewGuid().ToString('N').Substring(0, 8))
$copyDir = Join-Path $tempBase 'app dir'
$outDir = Join-Path $tempBase 'out dir'
$effectiveLogDir = if ([string]::IsNullOrWhiteSpace($LogDir)) { Join-Path $tempBase 'logs' } else { [IO.Path]::GetFullPath($LogDir) }

$prevXdgCache = $env:XDG_CACHE_HOME
$prevNoUpdate = $env:REOPENSCAD_NO_UPDATE_CHECK
$viewerProc = $null

try {
    New-Item -ItemType Directory -Force -Path $copyDir, $outDir, $effectiveLogDir | Out-Null
    Write-Log 'INFO' "Copying staged package to path with spaces: '$copyDir'"
    Copy-Item -Path (Join-Path $resolvedStaged '*') -Destination $copyDir -Recurse -Force

    $exePath = Join-Path $copyDir 'reopenscad.exe'
    $cacheRoot = Join-Path $copyDir 'data\cache'
    $stateDir = Join-Path $cacheRoot 'reopenscad'
    $starterDesign = Join-Path $copyDir 'examples\starter-case.reopenscad'
    New-Item -ItemType Directory -Force -Path $cacheRoot | Out-Null

    $env:XDG_CACHE_HOME = $cacheRoot
    $env:REOPENSCAD_NO_UPDATE_CHECK = '1'

    # 1. CLI --help and guide
    $null = Invoke-CliCheck -ExePath $exePath -Arguments @('--help') -ExpectedExitCode 0 -WorkDir $copyDir -Label 'help'
    $guideOut = Invoke-CliCheck -ExePath $exePath -Arguments @('guide') -ExpectedExitCode 0 -WorkDir $copyDir -Label 'guide'
    if ([string]::IsNullOrWhiteSpace($guideOut)) {
        throw "CLI [guide] returned empty output."
    }

    # 2. CLI check (pass text + pass json + expected wall failure)
    $checkText = Invoke-CliCheck -ExePath $exePath -Arguments @('check', $starterDesign) -ExpectedExitCode 0 -WorkDir $copyDir -Label 'check-pass'
    if ($checkText -notmatch 'PASS') {
        throw "CLI [check-pass] did not report PASS. Output: $checkText"
    }

    $checkJsonRaw = Invoke-CliCheck -ExePath $exePath -Arguments @('check', $starterDesign, '--json') -ExpectedExitCode 0 -WorkDir $copyDir -Label 'check-json'
    $null = $checkJsonRaw | ConvertFrom-Json

    $null = Invoke-CliCheck -ExePath $exePath -Arguments @('check', $starterDesign, '-D', 'wall=1.2') -ExpectedExitCode 1 -WorkDir $copyDir -Label 'check-fail-expected'

    # 3. CLI info
    $infoOut = Invoke-CliCheck -ExePath $exePath -Arguments @('info', $starterDesign) -ExpectedExitCode 0 -WorkDir $copyDir -Label 'info'
    if ([string]::IsNullOrWhiteSpace($infoOut)) {
        throw "CLI [info] returned empty output."
    }

    # 4. CLI render -> PNG
    $pngPath = Join-Path $outDir 'starter preview.png'
    $null = Invoke-CliCheck -ExePath $exePath -Arguments @('render', $starterDesign, '-o', $pngPath, '--size', '640x480') -ExpectedExitCode 0 -WorkDir $copyDir -Label 'render-png'
    if (-not (Test-Path -LiteralPath $pngPath -PathType Leaf)) {
        throw "Rendered PNG not found: '$pngPath'"
    }
    $pngBytes = [IO.File]::ReadAllBytes($pngPath)
    if ($pngBytes.Length -lt 100 -or $pngBytes[0] -ne 0x89 -or $pngBytes[1] -ne 0x50 -or $pngBytes[2] -ne 0x4E -or $pngBytes[3] -ne 0x47) {
        throw "Rendered file is not a valid PNG: '$pngPath' ($($pngBytes.Length) bytes)"
    }
    Write-Log 'INFO' "Verified PNG render ($($pngBytes.Length) bytes)."

    # 5. CLI export -> binary STL (2 parts: starter-Case.stl, starter-Lid.stl)
    $stlBase = Join-Path $outDir 'starter.stl'
    $null = Invoke-CliCheck -ExePath $exePath -Arguments @('export', $starterDesign, '-o', $stlBase) -ExpectedExitCode 0 -WorkDir $copyDir -Label 'export-stl'
    foreach ($partFile in @('starter-Case.stl', 'starter-Lid.stl')) {
        $partPath = Join-Path $outDir $partFile
        if (-not (Test-Path -LiteralPath $partPath -PathType Leaf)) {
            throw "Expected exported STL not found: '$partPath'"
        }
        $len = (Get-Item -LiteralPath $partPath).Length
        if ($len -le 84) {
            throw "Exported STL is too small ($len bytes): '$partPath'"
        }
        Write-Log 'INFO' "Verified STL export '$partFile' ($len bytes)."
    }

    # 6. Viewer launch #1 & embedded assets verification
    $stdOut1 = Join-Path $effectiveLogDir 'viewer-run1.stdout.log'
    $stdErr1 = Join-Path $effectiveLogDir 'viewer-run1.stderr.log'
    Write-Log 'INFO' "Starting viewer run #1 on 127.0.0.1:$Port"
    $viewerProc = Start-PortableViewer -ExePath $exePath -DesignPath $starterDesign -ViewerPort $Port -WorkDir $copyDir -StdOutPath $stdOut1 -StdErrPath $stdErr1
    Wait-ForViewer -ViewerPort $Port -WaitSeconds $TimeoutSeconds

    $baseUrl = "http://127.0.0.1:$Port"
    $indexResp = Invoke-WebRequest -Uri "$baseUrl/" -UseBasicParsing -TimeoutSec 5
    if ($indexResp.StatusCode -ne 200 -or $indexResp.Content -notmatch 'ReOpenSCAD') {
        throw "GET / failed or did not contain ReOpenSCAD (HTTP $($indexResp.StatusCode))."
    }

    foreach ($asset in @('/style.css', '/js/main.js', '/icon.svg')) {
        $assetResp = Invoke-WebRequest -Uri "$baseUrl$asset" -UseBasicParsing -TimeoutSec 5
        if ($assetResp.StatusCode -ne 200 -or $assetResp.RawContentLength -le 0) {
            throw "Embedded asset '$asset' check failed (HTTP $($assetResp.StatusCode), bytes $($assetResp.RawContentLength))."
        }
        Write-Log 'INFO' "Verified embedded asset '$asset' ($($assetResp.RawContentLength) bytes)."
    }

    $designsResp = Invoke-RestMethod -Uri "$baseUrl/api/designs" -Method Get -TimeoutSec 5
    $designsJson = $designsResp | ConvertTo-Json -Depth 6
    if ($designsJson -notmatch 'starter-case\.reopenscad') {
        throw "GET /api/designs did not include starter-case.reopenscad. Response: $designsJson"
    }
    Write-Log 'INFO' "Verified /api/designs includes starter-case.reopenscad."

    # 7. Verify portable state files inside data\cache\reopenscad\
    $viewerInfoFile = Join-Path $stateDir "viewer-$Port.json"
    $designsFileName = if ($Port -eq 7373) { 'designs.json' } else { "designs-$Port.json" }
    $designsInfoFile = Join-Path $stateDir $designsFileName

    foreach ($sf in @($viewerInfoFile, $designsInfoFile)) {
        if (-not (Test-Path -LiteralPath $sf -PathType Leaf)) {
            throw "Expected portable viewer state file missing: '$sf'"
        }
    }
    Write-Log 'INFO' "Verified portable viewer state files under '$stateDir'."

    Stop-PortableViewer -Process $viewerProc -ViewerPort $Port -StateDir $stateDir
    $viewerProc = $null
    Write-Log 'INFO' "Stopped viewer run #1."

    # 8. Viewer restart #2 & persistence check
    $stdOut2 = Join-Path $effectiveLogDir 'viewer-run2.stdout.log'
    $stdErr2 = Join-Path $effectiveLogDir 'viewer-run2.stderr.log'
    Write-Log 'INFO' "Starting viewer run #2 on 127.0.0.1:$Port"
    $viewerProc = Start-PortableViewer -ExePath $exePath -DesignPath $starterDesign -ViewerPort $Port -WorkDir $copyDir -StdOutPath $stdOut2 -StdErrPath $stdErr2
    Wait-ForViewer -ViewerPort $Port -WaitSeconds $TimeoutSeconds

    $designsAfter = (Invoke-RestMethod -Uri "$baseUrl/api/designs" -Method Get -TimeoutSec 5) | ConvertTo-Json -Depth 6
    if ($designsAfter -notmatch 'starter-case\.reopenscad') {
        throw "Persisted design list missing starter-case.reopenscad after restart. Response: $designsAfter"
    }
    Write-Log 'INFO' "Verified design list persisted across viewer restart."

    Stop-PortableViewer -Process $viewerProc -ViewerPort $Port -StateDir $stateDir
    $viewerProc = $null

    Write-Log 'INFO' "ALL PORTABLE SMOKE TESTS PASSED."
    exit 0
} catch {
    Write-Log 'ERROR' "Smoke test failed: $($_.Exception.Message)"
    exit 3
} finally {
    if ($null -ne $viewerProc -and -not $viewerProc.HasExited) {
        try {
            Stop-Process -Id $viewerProc.Id -Force -ErrorAction SilentlyContinue
        } catch {
            # Best-effort cleanup
        }
    }
    $env:XDG_CACHE_HOME = $prevXdgCache
    $env:REOPENSCAD_NO_UPDATE_CHECK = $prevNoUpdate

    if (-not $KeepTemp -and (Test-Path -LiteralPath $tempBase)) {
        try {
            Remove-Item -LiteralPath $tempBase -Recurse -Force -ErrorAction SilentlyContinue
        } catch {
            Write-Log 'WARN' "Could not remove temporary directory '$tempBase': $($_.Exception.Message)"
        }
    }
}
