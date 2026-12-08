param()
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
Set-Location -LiteralPath $root
if($env:COMPUTERNAME -ne 'DESKTOP-O87PJNR' -or (git branch --show-current) -ne 'rd/o87-qwen4-native-q4'){throw 'Wrong device or branch'}
$baseline='61b529a114b88c62bf7bba45f9ac6b0b51555a04'
$work=Join-Path (Split-Path $root) '.dot-r36-r28'
if(!(Test-Path $work)){
 git worktree add --detach $work $baseline
 if($LASTEXITCODE){throw 'Could not create detached historical worktree'}
}
if((git -C $work rev-parse HEAD) -ne $baseline -or (git -C $work branch --show-current) -or (git -C $work status --porcelain --untracked-files=no)){throw 'Historic worktree mismatch or dirty; not touching it'}
$build=Join-Path $work 'build-dot-r36-r28-msvc'
New-Item -ItemType Directory -Force $build | Out-Null
$batch=Join-Path $build 'configure-and-build.cmd'
$recipe=@"
@echo off
set "PATH=%SystemRoot%\System32;%SystemRoot%;%SystemRoot%\System32\Wbem;C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v13.3\bin"
call "C:\Program Files\Microsoft Visual Studio\18\Community\VC\Auxiliary\Build\vcvars64.bat" >nul
if errorlevel 1 exit /b 1
"C:\Program Files\CMake\bin\cmake.exe" -S "$work\engine" -B "$build" -G Ninja -DCMAKE_C_COMPILER=cl.exe -DCMAKE_CXX_COMPILER=cl.exe -DCMAKE_BUILD_TYPE=Release -DCMAKE_MAKE_PROGRAM=C:/msys64/ucrt64/bin/ninja.exe "-DCMAKE_CUDA_COMPILER=C:/Program Files/NVIDIA GPU Computing Toolkit/CUDA/v13.3/bin/nvcc.exe" -DCMAKE_CUDA_ARCHITECTURES=89 -DSTRATA_ENABLE_CUDA=ON -DSTRATA_ENABLE_HIP=OFF -DSTRATA_ENABLE_SYCL=OFF -DSTRATA_BUILD_POLY=ON -DSTRATA_BUILD_SPLIT=OFF -DSTRATA_BUILD_HY4=OFF -DSTRATA_BUILD_TESTS=ON -DSTRATA_OWN_CPU_QUANT=ON -DSTRATA_NATIVE_EXPERTS=ON -DSTRATA_POLY_MMQ=OFF -DSTRATA_GEOMETRY=flash_next
if errorlevel 1 exit /b 1
"C:\Program Files\CMake\bin\cmake.exe" --build "$build" --target strata-poly --parallel 2
exit /b %errorlevel%
"@
[IO.File]::WriteAllText($batch,$recipe,[Text.Encoding]::ASCII)
$started=Get-Date
cmd.exe /c $batch
if($LASTEXITCODE){throw 'Historical CUDA build failed'}
$bin=Join-Path $build 'strata-poly.exe'
$compiler=& 'C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v13.3\bin\nvcc.exe' --version
[pscustomobject]@{
 commit=$baseline; cuda=($compiler|Where-Object {$_ -match '^Cuda compilation tools'}); sm=89
 type='fresh detached historical rebuild (not original archived executable)'
 binary_sha256=(Get-FileHash $bin).Hash.ToLower(); elapsed_s=[Math]::Round(((Get-Date)-$started).TotalSeconds,3)
}|ConvertTo-Json -Depth 3;
