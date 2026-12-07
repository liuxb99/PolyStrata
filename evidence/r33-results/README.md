# O87 R33: optional CUDA expert slot byte ceiling

STRATA_GPU_EXPERT_BUDGET_MIB restricts the starting priority prefix by slot payload bytes, not expert count. The CUDA reserve and allocation alignment still apply separately. It freezes the priority on one CUDA card and prevents later growth; it does not cap global board usage. The exact-count test knob and default adaptive behavior are unchanged.

RTX 4060 Laptop 8 GB native packed Q4 Resident 256, batch 4 MTP, MSVC/CUDA SM89. Explicit 0, 110 and 220 MiB tested, exact-count matches and packed ordered drafts matched per pair; long case crosses 4096 input tokens. Two invalid configurations fail before serving.

| Test | experts | slot bytes if capped | board peak MiB | tokens/s together |
|---|---:|---:|---:|---:|
| budget0 | 0 | 0 | 3233 | 37.8 |
| exact0 | 0 |  | 3233 | 37.7 |
| budget110 | 67 | 114775936 | 3343 | 37.2 |
| exact110-match | 67 |  | 3343 | 36.3 |
| budget220 | 134 | 230008656 | 3453 | 38 |
| exact220-match | 134 |  | 3453 | 36.7 |
| budget110-long | 67 | 114775936 | 3389 | 27.8 |
| exact110-long-match | 67 |  | 3389 | 27.3 |
| default | 0 |  | 6169 | 36.9 |

The earlier two-repeat 0/64/128 sweep is stored separately (same R32 binary). Throughput varied across repeats; no general speed gain is claimed.
Commands: call build.cmd strata-poly, then powershell -NoProfile -ExecutionPolicy Bypass -File evidence/run-o87-r33-byte-budget.ps1.
Build SHA256: 07b7af673b3a8972b762aea037035047b3cd13710038fccfe78c9243c26cc087
Parent: 9f4d196780916344326089f30180a984a2e0b7eb
