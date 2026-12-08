# Mac Metal packed Q4_0 attention component

The Metal online-softmax kernel reads each canonical 18-byte Q4_0 block
directly, with the scale and nibble decoded in registers. It never creates an
FP16 or Q8 K/V plane. The batch entry selects this same causal kernel for
packed input rather than the F16/Q8 flash path. Separate prefill flash
optimization, sparse BasinKV mapping/transactions, and end-to-end model
integration are not yet tested.

Mac Studio M5 Max: native ARM64 test supplied **null FP16 and Q8**
buffers and workspaces. Actual GPU packed bytes were checked against
an independent host packer; outputs were compared against double-precision
causal attention on those host Q4 bytes.

| Case | Head dim | Position | Queries | Ring / window | K+V bytes | Exact packed bytes | Max abs error |
|---|---:|---:|---:|---|---:|---|---:|
| Decode | 256 | 19 | 1 | none | 11520 | yes | 4.7193692e-08 |
| Batched prefill | 64 | 5 | 8 | none | 1872 | yes | 1.0090661e-07 |
| Split decode | 128 | 279 | 1 | none | 80640 | yes | 1.2057581e-08 |
| Ring | 256 | 313 | 1 | 32 / 30 | 18432 | yes | 3.7182891e-08 |

One process: 0.48 s wall, 18,808,832 B max RSS and 178,995,848 B peak
physical footprint. Original 8080 health SHA-256 and system swap snapshots
matched before and after. These small workloads establish ABI and numerical
correctness only, not full inference speed, model support, HTTP, or multiple
independent request slots.

```sh
cmake --build build-macos-metal --parallel 2 --target strata-poly poly_packed_q4_attention_metal_test
./build-macos-metal/poly_packed_q4_attention_metal_test
```
