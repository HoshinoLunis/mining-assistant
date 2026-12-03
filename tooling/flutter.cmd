@echo off
setlocal
for %%I in ("%~dp0..\.toolchain") do set "MINING_TOOLCHAIN=%%~fI"
set "MINING_FLUTTER_CONFIG=%MINING_TOOLCHAIN%\flutter-config"
if not exist "%MINING_FLUTTER_CONFIG%" (
    mkdir "%MINING_FLUTTER_CONFIG%"
    if errorlevel 1 exit /b 1
)
rem Flutter on Windows reads its settings directory from APPDATA.
set "APPDATA=%MINING_FLUTTER_CONFIG%"
set "LOCALAPPDATA=%MINING_FLUTTER_CONFIG%"
set "FLUTTER_SUPPRESS_ANALYTICS=true"
rem The verified local SDK can be shared between the workspace and sandbox users.
if not defined GIT_CONFIG_COUNT set "GIT_CONFIG_COUNT=0"
set "GIT_CONFIG_KEY_%GIT_CONFIG_COUNT%=safe.directory"
set "GIT_CONFIG_VALUE_%GIT_CONFIG_COUNT%=%MINING_TOOLCHAIN:\=/%/flutter"
set /a GIT_CONFIG_COUNT+=1
call "%MINING_TOOLCHAIN%\flutter\bin\flutter.bat" %*
exit /b %ERRORLEVEL%
