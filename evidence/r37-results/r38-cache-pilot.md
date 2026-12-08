# O87 R38: bounded expert-cache pilot

Actual native packed Q4 on RTX 4060 SM89, unchanged diagnostic R35 binary.
One genuine English 1024-token prompt and 256 emitted tokens each. Explicit
no draft and no lookup; two trials per arm in 0/512/512/0 MiB order.
Loaded production was not interrupted. Board samples include production.

- Zero cache: 13.62 / 13.95 tok/s; 13.785 median, 5712 MiB sampled board peak.
- 512 MiB cap: 15.25 / 14.99 tok/s; 15.12 median, 6224 MiB sampled board peak.
- 314 actual cached experts, 535764384 slot bytes with configured 512 MiB cap.
- Four output hashes differ; this is throughput evidence, not output parity.
- The full board peak is not the cache payload. No claim of 25/30 tok/s,
  context generalization, or standalone 4/5/6/7 GB validation.
