@echo off
setlocal EnableExtensions

rem Portable launcher for ReOpenSCAD v2 (Windows x64).
rem Binds exclusively to 127.0.0.1 and keeps viewer state under data\cache\.

set "PORTABLE_ROOT=%~dp0"
if "%PORTABLE_ROOT:~-1%"=="\" set "PORTABLE_ROOT=%PORTABLE_ROOT:~0,-1%"

set "EXE_PATH=%PORTABLE_ROOT%\reopenscad.exe"
set "CACHE_ROOT=%PORTABLE_ROOT%\data\cache"
set "DEFAULT_DESIGN=%PORTABLE_ROOT%\examples\starter-case.reopenscad"

if not exist "%EXE_PATH%" (
    echo [ERROR] Missing binary: "%EXE_PATH%"
    echo Make sure you extracted the entire portable ZIP archive.
    goto :fail
)

if defined PORT (
    set "SERVER_PORT=%PORT%"
) else (
    set "SERVER_PORT=7373"
)

echo %SERVER_PORT%| findstr /R "^[0-9][0-9]*$" >nul
if errorlevel 1 (
    echo [ERROR] Invalid PORT "%SERVER_PORT%". Use a number between 1 and 65535.
    goto :fail
)
if %SERVER_PORT% LSS 1 (
    echo [ERROR] Invalid PORT "%SERVER_PORT%". Use a number between 1 and 65535.
    goto :fail
)
if %SERVER_PORT% GTR 65535 (
    echo [ERROR] Invalid PORT "%SERVER_PORT%". Use a number between 1 and 65535.
    goto :fail
)

if "%~1"=="" (
    set "DESIGN_FILE=%DEFAULT_DESIGN%"
) else (
    set "DESIGN_FILE=%~f1"
)

if not exist "%DESIGN_FILE%" (
    echo [ERROR] Design file not found: "%DESIGN_FILE%"
    echo Pass or drag a .reopenscad file onto Start-ReOpenSCAD.cmd.
    goto :fail
)

if not exist "%CACHE_ROOT%" (
    mkdir "%CACHE_ROOT%" >nul 2>&1
)
if not exist "%CACHE_ROOT%" (
    echo [ERROR] Cannot create cache directory: "%CACHE_ROOT%"
    echo Move the portable folder to a user-writable location.
    goto :fail
)

set "WRITE_TEST=%CACHE_ROOT%\.write-test-%RANDOM%"
echo ok>"%WRITE_TEST%" 2>nul
if errorlevel 1 (
    echo [ERROR] Cache directory is not writable: "%CACHE_ROOT%"
    echo Move the portable folder to a user-writable location.
    goto :fail
)
del /q "%WRITE_TEST%" >nul 2>&1

set "XDG_CACHE_HOME=%CACHE_ROOT%"
set "REOPENSCAD_NO_UPDATE_CHECK=1"

echo ============================================================
echo ReOpenSCAD Portable (Windows x64)
echo Viewer port : %SERVER_PORT% (127.0.0.1 only)
echo Design file : %DESIGN_FILE%
echo Cache dir   : %CACHE_ROOT%\reopenscad
echo CLI usage   : "%EXE_PATH%" check ^<file.reopenscad^>
echo Stop viewer : Press Ctrl+C or close this window
echo ============================================================
echo.

"%EXE_PATH%" open "%DESIGN_FILE%" --port %SERVER_PORT%
set "EXIT_CODE=%ERRORLEVEL%"

if not "%EXIT_CODE%"=="0" (
    echo.
    echo [ERROR] ReOpenSCAD exited with code %EXIT_CODE%.
    goto :fail
)

endlocal
exit /b 0

:fail
echo.
pause
endlocal
exit /b 1
