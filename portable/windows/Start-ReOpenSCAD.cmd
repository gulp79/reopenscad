@echo off
setlocal EnableExtensions

rem Internal helper mode used to poll /api/health and open the browser only when ready.
if "%~1"=="--wait-and-open" goto :wait_and_open

set "PORTABLE_ROOT=%~dp0"
if "%PORTABLE_ROOT:~-1%"=="\" set "PORTABLE_ROOT=%PORTABLE_ROOT:~0,-1%"

set "EXE_PATH=%PORTABLE_ROOT%\reopenscad-server.exe"
set "WEB_ROOT=%PORTABLE_ROOT%\web"
set "DATA_DIR=%PORTABLE_ROOT%\data"

set "BIND_HOST=127.0.0.1"
set "SERVER_PORT=5180"
if not "%PORT%"=="" set "SERVER_PORT=%PORT%"

rem Validate port is numeric and within 1..65535.
echo(%SERVER_PORT%| findstr /R "^[0-9][0-9]*$" >nul
if errorlevel 1 (
    echo [ERROR] Invalid PORT value "%SERVER_PORT%". Expected an integer between 1 and 65535.
    goto :fail
)
if %SERVER_PORT% LSS 1 (
    echo [ERROR] Invalid PORT value "%SERVER_PORT%". Must be between 1 and 65535.
    goto :fail
)
if %SERVER_PORT% GTR 65535 (
    echo [ERROR] Invalid PORT value "%SERVER_PORT%". Must be between 1 and 65535.
    goto :fail
)

rem Enforce loopback-only binding.
if not "%HOST%"=="" (
    if /I not "%HOST%"=="127.0.0.1" (
        echo [ERROR] Non-loopback HOST="%HOST%" is blocked by default in portable mode.
        echo         Unset HOST or set HOST=127.0.0.1 to keep the server local-only.
        goto :fail
    )
)

rem Validate required files and directories.
if not exist "%EXE_PATH%" (
    echo [ERROR] Server executable not found:
    echo         "%EXE_PATH%"
    echo         Extract the complete portable ZIP before running this launcher.
    goto :fail
)

if not exist "%WEB_ROOT%\index.html" (
    echo [ERROR] Required web assets not found:
    echo         "%WEB_ROOT%\index.html"
    echo         Extract the complete portable ZIP before running this launcher.
    goto :fail
)

if not exist "%DATA_DIR%" (
    mkdir "%DATA_DIR%" 2>nul
    if errorlevel 1 (
        echo [ERROR] Could not create data directory:
        echo         "%DATA_DIR%"
        echo         Check folder write permissions or move the portable folder to a user-writable path.
        goto :fail
    )
)

rem Check if the target loopback port is already in use without killing any process.
netstat -ano -p tcp 2>nul | findstr /R /C:"127\.0\.0\.1:%SERVER_PORT% .*LISTENING" /C:"0\.0\.0\.0:%SERVER_PORT% .*LISTENING" >nul
if not errorlevel 1 (
    echo [ERROR] Port %SERVER_PORT% on %BIND_HOST% is already in use.
    echo         If ReOpenSCAD is already running, open http://%BIND_HOST%:%SERVER_PORT%/ in your browser.
    echo         Otherwise close the application using port %SERVER_PORT% or run with a different port:
    echo           set PORT=5181 ^&^& "%~nx0"
    goto :fail
)

rem Scope environment variables strictly to this process tree.
set "REOPENSCAD_WEB_ROOT=%WEB_ROOT%"
set "REOPENSCAD_DATA_DIR=%DATA_DIR%"
set "HOST=%BIND_HOST%"
set "PORT=%SERVER_PORT%"
set "DATABASE_URL="
set "REOPENSCAD_PUBLIC_ORIGIN="

pushd "%PORTABLE_ROOT%" || (
    echo [ERROR] Failed to change working directory to "%PORTABLE_ROOT%".
    goto :fail
)

echo Starting ReOpenSCAD Portable...
echo   URL:  http://%BIND_HOST%:%SERVER_PORT%/
echo   MCP:  http://%BIND_HOST%:%SERVER_PORT%/mcp
echo   Data: "%DATA_DIR%"
echo.
echo Waiting for local server readiness. Press Ctrl+C or close this window to stop ReOpenSCAD.
echo.

start "" /B cmd /c ""%~f0" --wait-and-open %SERVER_PORT%"
"%EXE_PATH%" --host %BIND_HOST% --port %SERVER_PORT%
set "EXIT_CODE=%ERRORLEVEL%"

popd
if not "%EXIT_CODE%"=="0" (
    echo.
    echo [ERROR] ReOpenSCAD server exited with code %EXIT_CODE%.
    goto :fail
)

echo.
echo ReOpenSCAD server stopped.
endlocal
exit /b 0

:wait_and_open
set "CHECK_PORT=%~2"
set "HEALTH_URL=http://127.0.0.1:%CHECK_PORT%/api/health"
set "APP_URL=http://127.0.0.1:%CHECK_PORT%/"
set /a ATTEMPT=0
set /a MAX_ATTEMPTS=15

:poll_loop
set /a ATTEMPT+=1
where curl.exe >nul 2>&1
if not errorlevel 1 (
    curl.exe -fsS --max-time 1 "%HEALTH_URL%" >nul 2>&1
    if not errorlevel 1 goto :server_ready
) else (
    powershell -NoProfile -Command "try { $r = Invoke-WebRequest -UseBasicParsing -Uri '%HEALTH_URL%' -TimeoutSec 1; if ($r.StatusCode -eq 200) { exit 0 } else { exit 1 } } catch { exit 1 }" >nul 2>&1
    if not errorlevel 1 goto :server_ready
)

if %ATTEMPT% GEQ %MAX_ATTEMPTS% (
    echo.
    echo [WARN] ReOpenSCAD did not report ready at %HEALTH_URL% within %MAX_ATTEMPTS% seconds.
    echo        The browser was not opened. Check the server output above for errors.
    exit /b 1
)

ping -n 2 127.0.0.1 >nul
goto :poll_loop

:server_ready
echo [OK] ReOpenSCAD is ready. Opening %APP_URL%
start "" "%APP_URL%"
exit /b 0

:fail
echo.
pause
endlocal
exit /b 1
