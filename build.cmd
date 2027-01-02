@echo off
rem Builds dist\vampy.exe and the files that must travel with it.
rem   build             build only
rem   build test        check and test first
rem   build benchmark   also measure dist\vampy.exe and save dist\benchmark-<version>.csv
rem   build installer   also build dist\Vampy-Setup-<version>.exe (needs Inno Setup 6)
setlocal enabledelayedexpansion
cd /d "%~dp0"
set "DO_TEST=0"
set "DO_INSTALLER=0"
set "DO_BENCH=0"
for %%A in (%*) do (
    if /i "%%~A"=="test" set "DO_TEST=1"
    if /i "%%~A"=="installer" set "DO_INSTALLER=1"
    if /i "%%~A"=="benchmark" set "DO_BENCH=1"
)
where blood >nul 2>nul || set "PATH=%LOCALAPPDATA%\Programs\Blood\bin;%PATH%"
set "PATH=%CD%\ghostty\vendor\bin;%PATH%"
if "%DO_TEST%"=="1" (
    blood check --all-errors || exit /b 1
    blood test ghostty || exit /b 1
    blood test vampy || exit /b 1
)
if not exist dist mkdir dist
blood build vampy.main --release -o dist\vampy.exe || exit /b 1
copy /y ghostty\vendor\bin\ghostty-vt.dll dist\ >nul || exit /b 1
copy /y LICENSE dist\LICENSE.txt >nul || exit /b 1
xcopy /y /i /e /q licenses dist\licenses >nul || exit /b 1
xcopy /y /i /e /q vampy\assets\fonts dist\fonts >nul || exit /b 1
echo Done: %CD%\dist\vampy.exe

if "%DO_BENCH%"=="1" (
    powershell -NoProfile -ExecutionPolicy Bypass -File tools\benchmark.ps1 -Stress || exit /b 1
)

if "%DO_INSTALLER%"=="1" (
    set "APP_VERSION="
    for /f "tokens=2 delims=:" %%V in ('findstr /r /c:"^[ ]*version:" vampy\package.blood') do (
        set "RAW_VER=%%V"
        set "RAW_VER=!RAW_VER: =!"
        set "APP_VERSION=!RAW_VER:"=!"
    )
    if "!APP_VERSION!"=="" (
        echo Could not read version from vampy\package.blood 1>&2
        exit /b 1
    )
    set "ISCC="
    for /f "delims=" %%I in ('where iscc 2^>nul') do if not defined ISCC set "ISCC=%%I"
    if not defined ISCC if exist "%LOCALAPPDATA%\Programs\Inno Setup 6\ISCC.exe" set "ISCC=%LOCALAPPDATA%\Programs\Inno Setup 6\ISCC.exe"
    if not defined ISCC if exist "%ProgramFiles(x86)%\Inno Setup 6\ISCC.exe" set "ISCC=%ProgramFiles(x86)%\Inno Setup 6\ISCC.exe"
    if not defined ISCC if exist "%ProgramFiles%\Inno Setup 6\ISCC.exe" set "ISCC=%ProgramFiles%\Inno Setup 6\ISCC.exe"
    if not defined ISCC (
        echo Inno Setup 6 ^(ISCC.exe^) not found. Install it with: winget install JRSoftware.InnoSetup 1>&2
        exit /b 1
    )
    "!ISCC!" /Qp "/DAppVersion=!APP_VERSION!" installer\vampy.iss || exit /b 1
    echo Done: %CD%\dist\Vampy-Setup-!APP_VERSION!.exe
)
