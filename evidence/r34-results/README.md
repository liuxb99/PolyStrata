# R34: first-write journal for mapped Packed Q4 and Quest
RTX 4060 laptop, MSVC/CUDA 13.3 SM89; Qwen4 35B A3B UD-IQ4_XS,
Resident 256, MTP window 4. Same binary, 4096-token prompt, 32 generated.
Build: call build.cmd strata-poly poly_basinkv_test
Run: powershell -NoProfile -ExecutionPolicy Bypass -File evidence/run-o87-r34-journal.ps1

| Allocated context / batch | full snapshot bytes | journal bytes | full/journal wall s |
|---|---:|---:|---:|
| 4352 / 4 | 2084760832 | 121762432 | 188.04 / 187.68 |
| 16384 / 1 | 1879651136 | 31499424 | 58.94 / 58.44 |

These are cumulative snapshot bytes, not peak RAM; no speedup claimed.
In the second row, 16K is allocated capacity, not actual prompt length.
Ordered drafts matched and per-sequence check-batch greedy outputs passed.
GPU unit tests passed both modes for rollback, writes to sealed history,
byte-exact Quest and page tables, lazy boundary seal and commit.
STRATA_Q4_SPARSE_CHECKPOINT=1 journals backing and Quest, not resident,
scratch, page maps or other engine state. The default remains exact R26.
The opt-in disables dynamic KV graph recording, not the independent R32
tail-only experiment. No native packed Q4 fallback to FP16 KV.