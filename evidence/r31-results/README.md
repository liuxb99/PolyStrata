# R31: exact-prefix packed Q4 prefill with a bounded gather buffer

The baseline already stages packed data; this round caps that temporary, not an entire FP16 cache.
No full FP16 KV fallback. Existing online-softmax merging combines packed gathered pieces.
Same executable + O87 RTX 4060 Laptop / MSVC SM89 / CUDA 13.3.
Test: powershell -NoProfile -ExecutionPolicy Bypass -File evidence/run-o87-r31-prefill.ps1

| Prompt tokens | Baseline packed K+V staging | Capped staging | 32 greedy outputs |
|---:|---:|---:|---|
| 1103 | 672192 bytes (1167 rows) | 589824 bytes (1024 rows) | identical SHA256 |
| 4096 | 2359296 bytes (4096 rows) | 589824 bytes (1024 rows) | identical SHA256 |

4096-row case is 75% smaller for this temporary only, not total VRAM. Probabilities in summary are top-five comparisons from rounded CLI logs, not full logits. Single wall-time runs do not prove a speedup. Cap remains opt-in. R30 draft fusion did not run in this test.

Top-five rank lists differ (only 3/32 identical on 1103, 6/32 on 4096); the largest common printed probability deltas are 0.059784 and 0.003272 respectively. This passes greedy token identity only; not logit parity or evidence for a default change.
