@echo off
call "C:\Program Files\Microsoft Visual Studio\2022\Enterprise\VC\Auxiliary\Build\vcvars64.bat" >nul
lib /def:mpv.def /name:libmpv-2.dll /machine:x64 /out:mpv.lib
