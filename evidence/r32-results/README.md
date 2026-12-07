# O87 R32 — opt-in packed Q4 batch tail graphs

This is a bounded tail-only graph, not a whole-step graph. Recurrent/attention heads, host-managed packed KV appends, drafting, and routing remain eager.
Same binary RTX 4060 Laptop / CUDA 13.3 / MSVC SM89. No FP16 KV fallback.
STRATA_Q4_BATCH_TAIL_GRAPH=1 activates the stable Qwen4 fixed-layer residual-write in normal and split-batch lanes; the default remains eager.
R32 validation captured and replayed real graphs, and forced graph-instantiation failure to verify eager fallback without losing token parity.

| Prompt | captures | replays from cache | continuation eager ms | graph ms | forced eager fallback calls |
|---:|---:|---:|---:|---:|---:|
| 96 | 400 | 1560 | 5461 | 5443 | 1960 |
| 300 | 80 | 1200 | 3279 | 3477 | 1280 |

All emitted draft IDs and committed greedy IDs match case-for-case. 96 staggers prompts and includes rejects; 300 exercises beyond resident 256.
Both early trials missed the R300 split-batch branch; this fix keys by shifted scratch row offset and row width. Pending MoE combines remain eager. Per-mode single runs are not a throughput claim. Repeat: powershell -NoProfile -ExecutionPolicy Bypass -File evidence/run-o87-r32-tailgraph.ps1.
Same executable SHA256: 997b096f6febe63d4248806312de9a039de7e75deb44162be41d0f61226c2a01
