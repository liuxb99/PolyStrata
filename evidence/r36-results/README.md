# O87 R36 controlled R34/R35 comparison (2026-12-08)

Executed via RDC on O87, NVIDIA RTX 4060 Laptop 8 GiB / CUDA 13.3, SM89. Tested the original existing R34 (`65c6f9e`) and R35 (`1fede16`) executables, whose SHA-256 values were recorded per arm. Benchmarks used copies, not the live executable. The original R35 API and its configuration stayed in place during these six measurements; its engine log and active connections were checked between runs. Board readings include the idle live service.

| Arm | Single Decode tok/s, three valid runs | Median Decode | Median Prefill |
| --- | --- | ---: | ---: |
| R34 | 17.67, 17.28, 16.55 | 17.28 | 83.0 |
| R35 | 17.29, 18.09, 16.59 | 17.29 | 83.3 |

Each run measured 1,024 input IDs and exactly 256 output IDs at context 4,352, resident 256, Packed Q4_0 only. Single stream, greedy seed 20261208, MTP window 4, CPU threads 16, CPU expert cap 4,096 MiB, zero GPU expert slots, sparse journal on. Both binaries returned the same IDs in every run; all accepted all 192 drafts. Board sampled at up to 5,782 MiB across the six runs, including idle production. Harness wall time includes launch and safety bookkeeping; the rates are engine timings. Prior five-token production figures are not a comparable single-stream Decode measurement.

Result: **no measurable direct CLI Decode regression between these two builds for this fixture**. The R34-to-R35 engine diff only gates packed-Q4 co-reads in `serve()`, not the CLI Decode path. This is a repetitive synthetic sequence (16 distinct input IDs), not a general or HTTP speed claim. Natural prose, the older R28 comparison, and HTTP serialization are separate outstanding checks. No production deployment or FP16 fallback.

Run from the O87 worktree:
```powershell
powershell -NoProfile -File evidence/run-o87-r36.ps1 -KeepProduction -Repeats 3
python evidence/summarize-o87-r36.py <run-directory>
python evidence/make-o87-r36-prompt.py <installed-tokenizer-directory> README.md <new-prompt.ids>
powershell -NoProfile -File evidence/run-o87-r36.ps1 -KeepProduction -Repeats 1 -PromptIdsFile <new-prompt.ids>
```

Use a new output path. The audited JSON contains hashes of exact generated IDs, stdout, stderr and the executables, the source prompt digest, and all 6 timings. The earlier coexisting and isolated memory-guard runs aborted before 256 and are excluded.
