#pragma once
// src/poly/basinkv_q4_storage.cuh - canonical Q4_0 storage for the BasinKV hot slab.
//
// One 18-byte block_q4_0 (fp16 scale + 16 bytes of packed nibbles, element j
// in the low nibble of qs[j], j + 16 in the high one) per 32 values, the same
// format as the dense KV path and the QSA layers (include/strata/kernels/kv_q4.hpp).
// Packing MUST match store_q4_kernel bit-for-bit, including the scale rule:
// the block max is chosen by absolute value with ties going to the greater
// (positive) value, then d = mval / -8 and codes = __float2int_rz(x / d + 8.5)
// clamped to [0, 15].  A first-hit max tracker would pick the opposite scale
// sign when +/-max tie, which would split the format into two incompatible
// variants across CUDA/Metal, so it is not allowed here.
#include "strata/poly/kernels.hpp"

#include <cuda_runtime.h>
#include <cuda_fp16.h>
#include <cstdint>
#include <cstddef>

namespace strata::poly {

/// BasinKV hot-slab storage unit: the canonical block, not a second format.
using BasinQ4Block = block_q4_0;
static_assert(sizeof(BasinQ4Block) == 18, "basin Q4 block must be the canonical 18-byte block_q4_0");

/// Quantizes `blocks` blocks of 32 floats to Q4_0 (parity with store_q4_kernel).
__global__ void basin_pack_q4(const float* src, BasinQ4Block* dst, size_t blocks) {
    const size_t b = blockIdx.x * blockDim.x + threadIdx.x;
    if (b >= blocks) return;
    const float* x = src + b * 32;
    float amax = 0.f, mval = 0.f;
#pragma unroll
    for (int i = 0; i < 32; ++i) {
        const float v = x[i];
        const float a = fabsf(v);
        if (a > amax || (a == amax && v > mval)) {
            amax = a;
            mval = v;
        }
    }
    const float d = mval / -8.0f;
    const float id = d != 0.f ? 1.0f / d : 0.f;
    const half hd = __float2half(d);
    dst[b].d = *reinterpret_cast<const uint16_t*>(&hd);
#pragma unroll
    for (int i = 0; i < 16; ++i) {
        const int q0 = __float2int_rz(x[i] * id + 8.5f);
        const int q1 = __float2int_rz(x[i + 16] * id + 8.5f);
        const uint8_t c0 = (uint8_t) (q0 < 0 ? 0 : (q0 > 15 ? 15 : q0));
        const uint8_t c1 = (uint8_t) (q1 < 0 ? 0 : (q1 > 15 ? 15 : q1));
        dst[b].qs[i] = (uint8_t) (c0 | (c1 << 4));
    }
}

/// Direct read of one quantized value (same mapping as packed_kv_value).
__device__ inline float basin_q4_at(const BasinQ4Block* p, size_t i) {
    const block_q4_0& b = p[i / 32];
    const size_t j = i % 32;
    const unsigned q = b.qs[j % 16];
    return __half2float(*reinterpret_cast<const half*>(&b.d)) * (int (j < 16 ? q & 15u : q >> 4) - 8);
}

}  // namespace strata::poly
