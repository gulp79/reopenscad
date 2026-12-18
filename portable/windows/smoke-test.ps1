[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$StagedDir,

    [int]$Port = 5185,

    [int]$TimeoutSeconds = 20,

    [string]$LogDir = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath $StagedDir -PathType Container)) {
    throw "Staged directory not found: $StagedDir"
}

$resolvedStage = (Resolve-Path -LiteralPath $StagedDir).Path
$tempBase = if ($env:RUNNER_TEMP) { $env:RUNNER_TEMP } else { [System.IO.Path]::GetTempPath() }
$testParent = Join-Path $tempBase ("ReOpenSCAD Smoke Test " + [Guid]::NewGuid().ToString('N').Substring(0, 8))
$testRoot = Join-Path $testParent 'Portable App'

if ([string]::IsNullOrWhiteSpace($LogDir)) {
    $LogDir = Join-Path $tempBase 'reopenscad-smoke-logs'
}
New-Item -ItemType Directory -Path $LogDir -Force | Out-Null

$script:ServerProcess = $null

function Start-PortableServer {
    param(
        [Parameter(Mandatory = $true)][string]$RootPath,
        [Parameter(Mandatory = $true)][string]$DataPath,
        [Parameter(Mandatory = $true)][int]$ListenPort,
        [Parameter(Mandatory = $true)][int]$ReadyTimeoutSeconds,
        [Parameter(Mandatory = $true)][string]$StdoutPath,
        [Parameter(Mandatory = $true)][string]$StderrPath
    )

    $exePath = Join-Path $RootPath 'reopenscad-server.exe'
    $webPath = Join-Path $RootPath 'web'

    $psi = [System.Diagnostics.ProcessStartInfo]::new()
    $psi.FileName = $exePath
    $psi.Arguments = "--host 127.0.0.1 --port $ListenPort"
    $psi.WorkingDirectory = $RootPath
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true

    $psi.Environment['REOPENSCAD_WEB_ROOT'] = $webPath
    $psi.Environment['REOPENSCAD_DATA_DIR'] = $DataPath
    $psi.Environment.Remove('DATABASE_URL') | Out-Null
    $psi.Environment.Remove('REOPENSCAD_PUBLIC_ORIGIN') | Out-Null

    $proc = [System.Diagnostics.Process]::new()
    $proc.StartInfo = $psi
    if (-not $proc.Start()) {
        throw "Failed to start $exePath"
    }
    $script:ServerProcess = $proc

    $stdoutTask = $proc.StandardOutput.ReadToEndAsync()
    $stderrTask = $proc.StandardError.ReadToEndAsync()

    $healthUrl = "http://127.0.0.1:$ListenPort/api/health"
    $deadline = (Get-Date).AddSeconds($ReadyTimeoutSeconds)
    $ready = $false

    while ((Get-Date) -lt $deadline) {
        if ($proc.HasExited) {
            break
        }
        try {
            $resp = Invoke-WebRequest -UseBasicParsing -Uri $healthUrl -TimeoutSec 2
            if ($resp.StatusCode -eq 200) {
                $healthJson = $resp.Content | ConvertFrom-Json
                if ($healthJson.ok -eq $true) {
                    $ready = $true
                    break
                }
            }
        } catch {
            Start-Sleep -Milliseconds 300
        }
    }

    if (-not $ready) {
        Stop-PortableServer -StdoutTask $stdoutTask -StderrTask $stderrTask -StdoutPath $StdoutPath -StderrPath $StderrPath
        throw "Server failed to become ready at $healthUrl within $ReadyTimeoutSeconds s. See logs in $LogDir"
    }

    return @{
        Process    = $proc
        StdoutTask = $stdoutTask
        StderrTask = $stderrTask
    }
}

function Stop-PortableServer {
    param(
        $StdoutTask = $null,
        $StderrTask = $null,
        [string]$StdoutPath = '',
        [string]$StderrPath = ''
    )

    if ($null -ne $script:ServerProcess) {
        try {
            if (-not $script:ServerProcess.HasExited) {
                $script:ServerProcess.Kill()
                $script:ServerProcess.WaitForExit(5000) | Out-Null
            }
        } finally {
            $script:ServerProcess.Dispose()
            $script:ServerProcess = $null
        }
    }

    if ($null -ne $StdoutTask -and -not [string]::IsNullOrWhiteSpace($StdoutPath)) {
        try {
            $StdoutTask.Wait(2000) | Out-Null
            if ($StdoutTask.IsCompletedSuccessfully) {
                [System.IO.File]::WriteAllText($StdoutPath, $StdoutTask.Result, [System.Text.UTF8Encoding]::new($false))
            }
        } catch {}
    }

    if ($null -ne $StderrTask -and -not [string]::IsNullOrWhiteSpace($StderrPath)) {
        try {
            $StderrTask.Wait(2000) | Out-Null
            if ($StderrTask.IsCompletedSuccessfully) {
                [System.IO.File]::WriteAllText($StderrPath, $StderrTask.Result, [System.Text.UTF8Encoding]::new($false))
            }
        } catch {}
    }
}

$run1 = $null
$run2 = $null

try {
    Write-Host "Copying staged directory to path with spaces: $testRoot"
    New-Item -ItemType Directory -Path $testRoot -Force | Out-Null
    Copy-Item -Path (Join-Path $resolvedStage '*') -Destination $testRoot -Recurse -Force

    foreach ($required in @('reopenscad-server.exe', 'Start-ReOpenSCAD.cmd', 'README-PORTABLE.md', 'BUILD-INFO.txt', 'web\index.html')) {
        $p = Join-Path $testRoot $required
        if (-not (Test-Path -LiteralPath $p -PathType Leaf)) {
            throw "Missing expected staged file: $p"
        }
    }

    $dataDir = Join-Path $testRoot 'data'
    if (-not (Test-Path -LiteralPath $dataDir -PathType Container)) {
        New-Item -ItemType Directory -Path $dataDir -Force | Out-Null
    }

    $stdout1 = Join-Path $LogDir 'server-run1-stdout.log'
    $stderr1 = Join-Path $LogDir 'server-run1-stderr.log'
    $stdout2 = Join-Path $LogDir 'server-run2-stdout.log'
    $stderr2 = Join-Path $LogDir 'server-run2-stderr.log'

    $baseUrl = "http://127.0.0.1:$Port"

    Write-Host '--- Run 1: Starting packaged executable from path with spaces ---'
    $run1 = Start-PortableServer -RootPath $testRoot -DataPath $dataDir -ListenPort $Port -ReadyTimeoutSeconds $TimeoutSeconds -StdoutPath $stdout1 -StderrPath $stderr1

    Write-Host '1. Verifying UI and static assets...'
    $indexResp = Invoke-WebRequest -UseBasicParsing -Uri "$baseUrl/" -TimeoutSec 5
    if ($indexResp.StatusCode -ne 200 -or $indexResp.Content -notmatch 'ReOpenSCAD') {
        throw "Unexpected response from $baseUrl/ (status $($indexResp.StatusCode))"
    }

    foreach ($asset in @('/app.js', '/styles.css', '/legacy-assets/icons/reopenscad.svg', '/examples/manifest.json')) {
        $assetResp = Invoke-WebRequest -UseBasicParsing -Uri "$baseUrl$asset" -TimeoutSec 5
        if ($assetResp.StatusCode -ne 200 -or $assetResp.RawContentLength -le 0) {
            throw "Asset check failed for $asset (status $($assetResp.StatusCode))"
        }
    }
    $manifest = (Invoke-WebRequest -UseBasicParsing -Uri "$baseUrl/examples/manifest.json" -TimeoutSec 5).Content | ConvertFrom-Json
    if ($null -eq $manifest) {
        throw 'examples/manifest.json parsed to null'
    }

    Write-Host '2. Verifying MCP endpoint (/mcp JSON-RPC 2.0 over POST)...'
    $getMcpStatus = 0
    try {
        Invoke-WebRequest -UseBasicParsing -Uri "$baseUrl/mcp" -Method Get -TimeoutSec 5 | Out-Null
    } catch {
        if ($_.Exception.Response) {
            $getMcpStatus = [int]$_.Exception.Response.StatusCode
        }
    }
    if ($getMcpStatus -ne 405) {
        throw "Expected GET /mcp to return 405 Method Not Allowed, got $getMcpStatus"
    }

    $mcpInitBody = '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"smoke-test","version":"1.0"}}}'
    $mcpInitResp = Invoke-RestMethod -Uri "$baseUrl/mcp" -Method Post -ContentType 'application/json' -Body $mcpInitBody -TimeoutSec 5
    if (-not $mcpInitResp.result.serverInfo.name) {
        throw 'MCP initialize response missing result.serverInfo.name'
    }

    $mcpToolsBody = '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}'
    $mcpToolsResp = Invoke-RestMethod -Uri "$baseUrl/mcp" -Method Post -ContentType 'application/json' -Body $mcpToolsBody -TimeoutSec 5
    if (-not $mcpToolsResp.result.tools -or $mcpToolsResp.result.tools.Count -eq 0) {
        throw 'MCP tools/list returned no tools'
    }

    Write-Host '3. Verifying minimal .scad render and STL export...'
    $renderBody = '{"code":"cube([10,10,10]);","mode":"preview","requestId":"smoke-render-1"}'
    $renderResp = Invoke-RestMethod -Uri "$baseUrl/api/render" -Method Post -ContentType 'application/json' -Body $renderBody -TimeoutSec 15
    if ($renderResp.ok -ne $true) {
        throw 'POST /api/render did not return ok=true'
    }

    $exportBody = '{"code":"cube([10,10,10]);","format":"stl","name":"smoke-cube"}'
    $exportResp = Invoke-WebRequest -UseBasicParsing -Uri "$baseUrl/api/export" -Method Post -ContentType 'application/json' -Body $exportBody -TimeoutSec 15
    if ($exportResp.StatusCode -ne 200 -or $exportResp.RawContentLength -le 84) {
        throw "POST /api/export failed or returned empty STL (status $($exportResp.StatusCode), bytes $($exportResp.RawContentLength))"
    }

    Write-Host '4. Verifying workspace creation and persistence across restart...'
    $testCode = 'cube([12,12,12]);'
    $createBody = (@{ code = $testCode; name = 'Smoke Persistence' } | ConvertTo-Json -Compress)
    $createResp = Invoke-RestMethod -Uri "$baseUrl/api/designs" -Method Post -ContentType 'application/json' -Body $createBody -TimeoutSec 5
    $designId = $createResp.designId
    if ([string]::IsNullOrWhiteSpace($designId)) {
        throw 'POST /api/designs did not return designId'
    }

    Stop-PortableServer -StdoutTask $run1.StdoutTask -StderrTask $run1.StderrTask -StdoutPath $stdout1 -StderrPath $stderr1
    $run1 = $null

    $savedJsonPath = Join-Path $dataDir "$designId.json"
    if (-not (Test-Path -LiteralPath $savedJsonPath -PathType Leaf)) {
        throw "Expected persisted workspace file inside data/: $savedJsonPath"
    }

    Write-Host '--- Run 2: Restarting server and verifying persisted design ---'
    $run2 = Start-PortableServer -RootPath $testRoot -DataPath $dataDir -ListenPort $Port -ReadyTimeoutSeconds $TimeoutSeconds -StdoutPath $stdout2 -StderrPath $stderr2

    $loadedResp = Invoke-RestMethod -Uri "$baseUrl/api/designs/$designId" -Method Get -TimeoutSec 5
    if ($loadedResp.workspace.code -ne $testCode) {
        throw "Persisted code mismatch after restart. Expected '$testCode', got '$($loadedResp.workspace.code)'"
    }

    Stop-PortableServer -StdoutTask $run2.StdoutTask -StderrTask $run2.StderrTask -StdoutPath $stdout2 -StderrPath $stderr2
    $run2 = $null

    Write-Host '[PASS] All automated Windows portable smoke tests passed.'
} finally {
    if ($null -ne $run1) {
        Stop-PortableServer -StdoutTask $run1.StdoutTask -StderrTask $run1.StderrTask -StdoutPath (Join-Path $LogDir 'server-run1-stdout.log') -StderrPath (Join-Path $LogDir 'server-run1-stderr.log')
    }
    if ($null -ne $run2) {
        Stop-PortableServer -StdoutTask $run2.StdoutTask -StderrTask $run2.StderrTask -StdoutPath (Join-Path $LogDir 'server-run2-stdout.log') -StderrPath (Join-Path $LogDir 'server-run2-stderr.log')
    }
    Stop-PortableServer

    if (Test-Path -LiteralPath $testParent) {
        Remove-Item -LiteralPath $testParent -Recurse -Force -ErrorAction SilentlyContinue
    }
}
