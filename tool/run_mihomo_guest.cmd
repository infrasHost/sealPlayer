@echo off
setlocal
pushd "%~dp0" || exit /b 1
if not exist "runtime\python.exe" goto incomplete
if not exist "run_mihomo_guest.py" goto incomplete
"runtime\python.exe" -I -u "run_mihomo_guest.py"
set "rc=%ERRORLEVEL%"
echo.
echo If RESULT.txt was created this run, send it back. No passwords needed.
pause
popd
exit /b %rc%
:incomplete
echo Extract the ENTIRE ZIP to a writable folder in the guest before running.
pause
popd
exit /b 1
