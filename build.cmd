@echo off
rem Builds dist\vampy.exe and the files that must travel with it.
rem   build          build only
rem   build test     check and test first
setlocal
cd /d "%~dp0"
where blood >nul 2>nul || set "PATH=%LOCALAPPDATA%\Programs\Blood\bin;%PATH%"
set "PATH=%CD%\ghostty\vendor\bin;%PATH%"
if /i "%~1"=="test" (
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
