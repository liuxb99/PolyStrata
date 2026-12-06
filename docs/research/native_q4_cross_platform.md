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
