# R38 larger sweep, partial

Native Q4_0, 1024 genuine input tokens, 256 output tokens; no speculative tokens.

- 512 MiB: 314 actual cache experts, measured 17.51 tok/s, 6224 MiB board peak.
- 1024 MiB: 629 actual cache experts, measured 17.65 tok/s, 6736 MiB board peak.
- 1280 MiB: device headroom guard aborted before a valid throughput sample.
- Board peaks include the original unmodified 8080 service.
- Prior runner did not persist exact failing sample. New bounded series logs
  board samples without relaxing the 1000 MiB minimum reserve or other guards.
- Two valid output hashes differ, so no numerical parity or statistically
  supported advantage of 1024 MiB is claimed.
