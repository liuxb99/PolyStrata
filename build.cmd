@echo off
set "PATH=%SystemRoot%\System32;%SystemRoot%;%SystemRoot%\System32\Wbem;C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v13.3\bin"
call "C:\Program Files\Microsoft Visual Studio\18\Community\VC\Auxiliary\Build\vcvars64.bat" >nul
if errorlevel 1 goto fail
"C:\Program Files\CMake\bin\cmake.exe" -S "D:\AI-llama-cpp\PolyStrata\.dot-r38-state-sample-c28\engine" -B "D:\AI-llama-cpp\PolyStrata\.dot-r38-state-sample-c28\build-diag" -G Ninja -DCMAKE_C_COMPILER=cl.exe -DCMAKE_CXX_COMPILER=cl.exe -DCMAKE_BUILD_TYPE=Release -DCMAKE_MAKE_PROGRAM=C:/msys64/ucrt64/bin/ninja.exe "-DCMAKE_CUDA_COMPILER=C:/Program Files/NVIDIA GPU Computing Toolkit/CUDA/v13.3/bin/nvcc.exe" -DCMAKE_CUDA_ARCHITECTURES=89 -DSTRATA_ENABLE_CUDA=ON -DSTRATA_ENABLE_HIP=OFF -DSTRATA_ENABLE_SYCL=OFF -DSTRATA_BUILD_POLY=ON -DSTRATA_BUILD_SPLIT=OFF -DSTRATA_BUILD_HY4=OFF -DSTRATA_BUILD_TESTS=ON -DSTRATA_OWN_CPU_QUANT=ON -DSTRATA_NATIVE_EXPERTS=ON -DSTRATA_POLY_MMQ=OFF -DSTRATA_GEOMETRY=flash_next
if errorlevel 1 goto fail
"C:\Program Files\CMake\bin\cmake.exe" --build "D:\AI-llama-cpp\PolyStrata\.dot-r38-state-sample-c28\build-diag" --target strata-poly --parallel 2
if errorlevel 1 goto fail
echo 0 > "D:\AI-llama-cpp\PolyStrata\.dot-r38-state-sample-c28\build.exit"
exit /b 0
:fail
echo 1 > "D:\AI-llama-cpp\PolyStrata\.dot-r38-state-sample-c28\build.exit"
exit /b 1