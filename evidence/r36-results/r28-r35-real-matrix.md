# R36 R28/R35: 18 native Packed Q4 real-workload measurements

O87 reconstructed R28 at source 61b529a114b88c62bf7bba45f9ac6b0b51555a04
with MSVC, CUDA 13.3.33, SM89 (756.139 s). Rebuilt executable SHA-256
8154ce093d076e717a080b82a87bd61cc6beae8fad6edf7b3bc84747efcfb586.
This is not a byte-identical archive of the earlier executable. The R35
reference is the original deployed binary, tested through an independent copy.

Each prompt was tokenized from existing repository English prose, Chinese
prose, or C++ source, respectively. Each of the two versions produced a
verified 256 tokens per run, three runs per version per fixture. Same model,
1,024 prompt tokens, context 4,352, resident 256, native Packed Q4_0, 4,096 MiB
CPU expert budget, no GPU expert cache, greedy seed, MTP window four. The
original 8080 service was not paused or replaced for these runs.

| Genuine fixture | R28 median Prefill / Decode tok/s | R35 median Prefill / Decode tok/s | Pairwise shared output prefix (tokens) |
|---|---:|---:|---|
| English | 57.1 / 11.64 | 56.0 / 13.46 | 77, 71, 71 |
| Chinese | 53.7 / 10.61 | 55.1 / 12.26 | 52, 128, 52 |
| C++ | 56.6 / 10.84 | 55.3 / 11.94 | 20, 71, 6 |

R35's measured Decode was faster on these fixture medians. This does not
prove a same-output speedup or that this R28 binary was the fastest historical
release. Even within each version, each prompt's three greedy continuations
differed. No evidence yet separates MTP rollback, backend floating-point
behavior, or any other source of numeric divergence. The next repeatability
check pairs same-version no-MTP runs with MTP and uses a shared fixed token
trajectory to control route changes. Single-stream 25 tok/s was not achieved.
Raw records were checked for exact emitted length, Q4 storage, binary and
content hashes, and counts in the executable's own output. Synthetic prior
results are a separate fixture and were not averaged into this table.
