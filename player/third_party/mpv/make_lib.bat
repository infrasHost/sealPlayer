@echo off
cd /d "%~dp0"
call "C:\Program Files\Microsoft Visual Studio\2022\Enterprise\VC\Auxiliary\Build\vcvars64.bat" >nul
echo working dir: %CD%
if not exist mpv.def ( echo ERROR: mpv.def missing & exit /b 1 )
lib.exe /def:mpv.def /machine:x64 /out:mpv.lib
echo lib.exe exit code: %ERRORLEVEL%
