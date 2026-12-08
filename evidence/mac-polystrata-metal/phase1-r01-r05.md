# Mac PolyStrata Metal Phase 1: R01–R05 baseline

Mac Studio: Apple M5 Max, 18 CPU cores, 40 GPU cores, arm64, 128 GiB unified memory.
macOS 27.2.1 (26B131), Apple clang 21.0.0, CMake 4.4.4. Real Metal device probe:
recommended working set 115,448,725,504 B, maximum buffer 86,586,540,032 B.
Initial free disk 242 GiB internal and 70 GiB existing external model volume.
Memory Pressure reported 95% free, but system swap was already 65,170.06 MiB.
Do not infer a 30 GB safe additional model allocation from the free percentage.
No memory-cap adjustment.

Mac 8080: initial and post-test health both SHA-256
8e7f2d953d931f53c37f9663cc834fe3d58daf3909c44e9201725e81a3a7376c (loaded, 262,144 context).
The running backend command includes --kv q4_0, --vision and --batch 4, which differs
from the planning note's batch 2; the configured/effective server concurrency is
unverified. No changes were made to the command, listener or service. Port 8081
was unoccupied at the initial check. No new HTTP service or model has started.

O87 reference commit ac75057620bf7ca2411c36456ac1a130c31d76ad, verified against
the remote before checkout. Read-only metadata reports these Qwen4 IQ4_XS
model shard sizes, in bytes: 20,516,282,464 and 11,520,258,240.
The 902,822,144-byte mmproj is separate and is not needed for the initial
text-only Metal run. Actual O87 bytes have not been read for SHA-256 while its
CUDA benchmark is active; no duplicate model found in searched Mac locations
and no transfer yet. Do not treat a published hash or same file size as local
verification. No model downloads.

Native build initially found no local header path. Reusing the already installed
metal-cpp headers read-only exposed seven unresolved BasinKV symbols. The Metal
target now implements explicit unavailable methods, including a false packed
capability result, with no FP16 replacement for requested packed rows.
The actual macOS arm64 executable built and opened its CLI help (SHA-256:
b29b5a5266ee4f67d298951c40a40dc7cebe7923929b8080fe373f506a179e22).
Actual Metal norm/Q8_1 activation parity: 50 passed in 1.08 seconds; process RSS
116,719,616 B, physical footprint 232,588,008 B. This is not a Q8 KV fallback,
an end-to-end inference test, or any Packed Q4 KV acceptance. Swap decreased
65,154.06 to 65,146.06 MiB during this small test. 8080 health hash stayed exact.

## Cross-platform findings so far

- The Metal runtime, model host core, GGUF loader and Fast/Qwen4 GPU primitives are
  already present; macOS should build against those instead of a CUDA simulation.
- Metal already writes canonical Q4_0 rows with the same 18-byte format as CUDA.
  The general Metal attention reader currently only handles FP16 and Q8 views.
  Qwen4's dense native packed route needs direct nibble decoding; CUDA sparse
  BasinKV additionally requires explicit policy, state and transaction porting.
- Server, scheduler and tokenizer files are shared but exact model loading, real
  batching, cancellation, prefix reuse, MTP and long context are not yet tested.
- The only existing model candidates found so far are too large or incompatible
  for an unverified parallel full-model load. Use bounded operator tests and a
  verified transfer path before testing 8081 with real inference.

```sh
cmake -S engine/metal -B build-macos-metal -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_OSX_ARCHITECTURES=arm64 -DMETAL_CPP_DIR="<existing-metal-cpp-directory>" \
  -DSTRATA_METAL_POLY=ON -DSTRATA_METAL_ENGINE=ON -DSTRATA_BUILD_TESTS=OFF
cmake --build build-macos-metal --parallel 2 --target strata-poly poly_norm_q8_metal_test
./build-macos-metal/strata-poly --help
./build-macos-metal/poly_norm_q8_metal_test
```
