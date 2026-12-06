# Native Q4 KV: CUDA and Metal

Baseline: 7cef9524. Existing Qwen4 Q4_0 storage expands nibbles into Q8 codes with identical FP16 scales. Both CUDA and Metal have this path. Do not change quantization or introduce Hadamard rotation in this work.

Shared contract: packed 18-byte block, 32 values, low/high nibble minus 8, original FP16 scale. Preserve row stride, ring mapping, sequence isolation, graph replay and cache serialization. Keep legacy Q8 expansion as fallback until parity passes.

CUDA: engine/src/poly/qwen4.cu, split and batch including G8; tests qwen4_test.cu.
Metal: engine/metal/src/poly/qwen4.cpp and qwen4.metal, split, batch and MMA; tests engine/metal/poly_tests/qwen4_parity.cpp.
Shared lifecycle: engine/src/poly/qwen4.cpp. Audit allocation, append, staging, restore and multi-sequence paths before removing expanded storage. Audit other backends before changing shared interfaces.

Acceptance: compare same packed blocks against exact Q8 expansion, then attention outputs for ring/non-ring, 128/256 head dims, split/batch, MTP and cache restore. Measure actual allocation and end-to-end throughput. CUDA SM89 first; Metal ARM64 separately. No production service replacement until runtime validation. No model weights or local configs in Git.

Status: design only; no kernel changes or runtime claims.
