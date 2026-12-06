@echo off
rem build.cmd - MSVC-initialized ninja build for build-msvc89 (usage: build.cmd [targets])
call "C:\Program Files\Microsoft Visual Studio\18\Community\VC\Auxiliary\Build\vcvars64.bat" >nul
if errorlevel 1 exit /b 1
cmake --build build-msvc89 --target %*
