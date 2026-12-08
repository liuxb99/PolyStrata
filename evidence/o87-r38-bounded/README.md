# R38 guarded cache budget sweep (O87)
256 output tokens per completed case, 1024-token authentic English fixture, packed q4_0 host KV, no draft; identical context 4352. Production remained running. Total board peaks include production.
512 MiB: 17.30 tok/s (one completed, 6224 MiB peak). 768 MiB: 16.43 and 15.62 (6480 MiB). 1024 MiB: 17.90 and 17.33 (6736 MiB).
The last 512 MiB repeat aborted on a production health probe timeout; restored no services, no result for that case. A later independent health read returned loaded=true and context 4352. The five completed output hashes differ; this is not a numerical parity or deployment result. Do not infer monotonic cache scaling.
Reproduce in isolated checkout with evidence/run-o87-r38-cache-pilot.ps1 -Series bounded; guard thresholds unchanged.
