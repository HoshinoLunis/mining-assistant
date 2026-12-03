@echo off
node "%~dp0mumu-local-adb.cjs" %*
exit /b %ERRORLEVEL%
