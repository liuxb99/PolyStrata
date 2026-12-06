# Native Q4 KV: CUDA and Metal

Baseline: 7cef9524. Existing Qwen4 Q4_0 storage expands nibbles into Q8 codes with identical FP16 scales. Both CUDA and Metal have this path. Do not change quantization or introduce Hadamard rotation in this work.

Shared contract: packed 18-byte block, 32 values, low/high nibble minus 8, original FP16 scale. Preserve row stride, ring mapping, sequence isolation, graph replay and cache serialization. Keep legacy Q8 expansion as fallback until parity passes.

CUDA: engine/src/poly/qwen4.cu, split and batch including G8; tests qwen4_test.cu.
Metal: engine/metal/src/poly/qwen4.cpp and qwen4.metal, split, batch and MMA; tests engine/metal/poly_tests/qwen4_parity.cpp.
Shared lifecycle: engine/src/poly/qwen4.cpp. Audit allocation, append, staging, restore and multi-sequence paths before removing expanded storage. Audit other backends before changing shared interfaces.

Acceptance: compare same packed blocks against exact Q8 expansion, then attention outputs for ring/non-ring, 128/256 head dims, split/batch, MTP and cache restore. Measure actual allocation and end-to-end throughput. CUDA SM89 first; Metal ARM64 separately. No production service replacement until runtime validation. No model weights or local configs in Git.

Status: design only; no kernel changes or runtime claims.

## Full Q4 scope
Audit all supported model families, not just Qwen4. engine.cpp:2553 currently gates Q4 to qwen35, qwen4, inkling2 and inkling2_loop. Qwen35 also expands Q4 to Q8 in qwen35.cpp (append, ring staging, restore and multi-sequence). Inkling2 native support must be audited rather than assumed complete. Other families require explicit support or clear rejection, never silent fallback.
Acceptance matrix: allocation, prefill, decode, MTP, DFlash2, vision, prompt/conversation cache, streaming, ring, BasinKV, multi-model switch, CUDA and Metal. Persistent full Q8/FP16 replicas are forbidden in native Q4 mode; bounded transient scratch and higher precision accumulation are allowed. Unsupported combinations must be reported explicitly. No production changes until verified.

## Scope correction (owner decision)
Only the installed Qwen4-35B-A3B abliterated UD-IQ4_XS model is in scope. The earlier all-family expansion is superseded. Do not modify other model families. Complete all applicable Qwen4 KV paths on CUDA, then Metal. Shared interfaces must preserve other families' behavior. DFlash2 and BasinKV are compatibility gates, not claims of existing support.

## 2026-12-06 storage-unit decision (basin_pack_q4 byte-parity PASSED on GPU)

Implementation: `engine/src/poly/basinkv_q4_storage.cuh` (CUDA).

- Storage unit = the canonical 18-byte `block_q4_0` (`static_assert sizeof==18`), NOT a
  second format: `BasinQ4Block = strata::poly::block_q4_0`
  (`include/strata/poly/kernels.hpp:167`); the sibling QSA contract
  (`include/strata/kernels/kv_q4.hpp:24`) has the identical layout. A Metal backend
  must satisfy both: `d` fp16 written first, `qs[16]`, element j in the low nibble of
  `qs[j % 16]` and element j+16 in the high nibble, value = `(code - 8) * d`.
- Quantization rule must be byte-identical to `store_q4_kernel`:
  1. block max chosen by |v|, ties going to the greater (positive) value `mval`;
  2. `d = mval / -8` (scale keeps the sign);
  3. `code = __float2int_rz(x / d + 8.5f)` clamped to [0, 15].
  The first takeover draft tracked the first-encountered |max|, which flips the scale
  sign when a block contains both +max and -max; that byte difference would split the
  format into two incompatible variants, so it is now pinned by Test 0.
- Geometry (Qwen4-35B-A3B): one 256-dim head row = 8 blocks = 144 B; K+V of 2 KV heads
  per token = 576 B vs 1024 B in raw FP16 (~2.8x).
- Verification: `poly_basinkv_test.exe` Test 0 compares `basin_pack_q4` output against
  `store_q4` output byte-for-byte on GPU for six data sets (integers, +max-then-max and
  -max-then-plus ties, lone negative max, fixed-seed random, all-zero), plus exact
  integer roundtrip through `basin_q4_at`; all 9 tests PASSED on RTX 4060 Laptop
  (CC 8.9, CUDA 13.3). Evidence: `evidence/q4/basinkv-parity-run2.log`.
- Still open: BasinKV hot slab / cold tier allocation and the attention read path are
  not yet wired to this storage unit — with `--kv-bits 4` the BasinKV hot slab is still
  the 40 MiB FP16 slab. R01–R15 wiring must be proven with real VRAM numbers. The
  Metal side must implement the same rule and run the same test vectors.
