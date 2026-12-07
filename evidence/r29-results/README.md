# O87 R29 — Resident 256 Packed Q4, single vs batch

RTX 4060 Laptop GPU (SM89), Windows MSVC CUDA 13.3; same R28 executable for all nine cases.
SHA256: `7d872fa7b67dcf181087a7477be5779fdc5a2f3a05261d1cf44e2c5cb0c8cd1a`.
Greedy 32-token continuation after each requested prompt length; compare to standalone per sequence.
Four-way prompts remove initial tokens by sequence, so the shortest is three tokens below the listed maximum.
Repeated deterministic IDs and CPU-resident experts isolate state correctness, not eventual production quality or speed.
No FP16 KV fallback. Board memory includes all resident GPU processes. Wall time includes model load, prefill and checks.

| Prompt max tokens | Batch | Matched generated IDs | Draft accepted / attempted | Wall s | GPU board MiB |
|---:|---:|---:|---:|---:|---:|
| 300 | 1 | 32 / 32 | 16 / 16 | 24.45 | 2667 |
| 300 | 2 | 64 / 64 | 32 / 32 | 30.27 | 2801 |
| 300 | 4 | 128 / 128 | 64 / 64 | 43.68 | 3071 |
| 1024 | 1 | 32 / 32 | 16 / 16 | 37.86 | 2673 |
| 1024 | 2 | 64 / 64 | 32 / 32 | 60.01 | 2809 |
| 1024 | 4 | 128 / 128 | 64 / 64 | 112.08 | 3079 |
| 4096 | 1 | 32 / 32 | 16 / 16 | 107.62 | 2705 |
| 4096 | 2 | 64 / 64 | 32 / 32 | 207.12 | 2841 |
| 4096 | 4 | 128 / 128 | 64 / 64 | 396.7 | 3117 |

Run: `powershell -NoProfile -ExecutionPolicy Bypass -File evidence/run-o87-q4-matrix.ps1`.
Recheck: `python evidence/summarize-o87-r29.py evidence/<exact-matrix-dir>`.
Archived text files are LF-normalized; SHA fields refer to original raw Windows outputs.
