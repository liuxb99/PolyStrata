$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$root='D:\AI-llama-cpp\PolyStrata\rd-q4'
Set-Location $root
if($env:COMPUTERNAME -ne 'DESKTOP-O87PJNR' -or (git branch --show-current) -ne 'rd/o87-qwen4-native-q4'){throw 'wrong target'}
$build=(Resolve-Path 'build-msvc89').Path
$n=[IO.File]::ReadAllText((Join-Path $build 'build.ninja'))
$m=[regex]::Match($n,'(?ms)^build strata-poly\.exe: CXX_EXECUTABLE_LINKER__strata-poly_Release .*?(?=^# ===)')
if(!$m.Success){throw 'expected CMake link stanza missing'}
$alt=$m.Value.Replace('build strata-poly.exe:','build strata-poly-r35.exe:').Replace('TARGET_FILE = strata-poly.exe','TARGET_FILE = strata-poly-r35.exe').Replace('TARGET_IMPLIB = strata-poly.lib','TARGET_IMPLIB = strata-poly-r35.lib').Replace('TARGET_PDB = strata-poly.pdb','TARGET_PDB = strata-poly-r35.pdb')
[IO.File]::WriteAllText((Join-Path $build 'build-r35.ninja'),$n+[Environment]::NewLine+$alt,(New-Object Text.UTF8Encoding($false)))
$t=@'
@echo off
call "C:\Program Files\Microsoft Visual Studio\18\Community\VC\Auxiliary\Build\vcvars64.bat" >nul
if errorlevel 1 exit /b 1
C:\msys64\ucrt64\bin\ninja.exe -C build-msvc89 -f build-r35.ninja -j 2 strata-poly-r35.exe
'@
$t | Set-Content (Join-Path $build 'build-r35.cmd') -Encoding ascii
cmd.exe /c build-msvc89\build-r35.cmd
if($LASTEXITCODE){exit $LASTEXITCODE}
(Get-FileHash (Join-Path $build 'strata-poly-r35.exe')).Hash
