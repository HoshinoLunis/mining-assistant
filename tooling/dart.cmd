@echo off
setlocal
for %%I in ("%~dp0..\.toolchain") do set "MINING_TOOLCHAIN=%%~fI"
set "APPDATA=%MINING_TOOLCHAIN%\flutter-config"
set "LOCALAPPDATA=%MINING_TOOLCHAIN%\flutter-config"
"%MINING_TOOLCHAIN%\flutter\bin\cache\dart-sdk\bin\dart.exe" --suppress-analytics %*
exit /b %ERRORLEVEL%
