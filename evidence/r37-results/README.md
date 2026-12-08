# O87 R37: Full-model Native Q4 Decode Trace

Single capture, original R35 service stayed up. The diagnostic is built from
ac75057620bf7ca2411c36456ac1a130c31d76ad with optional NVTX scopes.
Run on O87 in the branch root with the independently built executable receipt:

    powershell -NoProfile -ExecutionPolicy Bypass -File evidence/run-o87-r37-nsys.ps1 -BuildReceipt <NVTX-build-receipt>

With Nsight Systems, stdout and stderr for the child may live only in the
exported ProcessStreams table. Before accepting a capture, the validator checks
both the engine's native Q4 declaration and the exact 1024/256 workload,
including the complete generated ID count. No prompt or generated IDs are
included in the checked-in checkpoint. Expert GPU residency intentionally off
for this control; the 4 GiB host expert cache was enabled. Resident Q4 KV 256,
max context 4352, MTP window 4. The benchmark used the existing fixed English
input from R36 (SHA-256 in the runner).

- Decode NVTX range: 33.389 s. The union of traced GPU kernel/copy time was
  7.904 s (23.7%). The complement (25.485 s) is an attribution gap, not proof
  of CPU utilization or that the GPU was idle for every nanosecond.
- Traced copy union: 1.151 s; just 0.024 ms overlapped kernels. D2H events:
  6.900 GB over 23,810 events; H2D: 0.749 GB over 2,001. These are traced copy
  bytes, not measured PCIe bus throughput.
- CUDA host synchronization API union: 7.510 s. It can overlap other
  intervals and is not additive with the reported attribution.
- Engine reported 37.9 ms/token for CPU experts, 9.6 ms/token for router
  waiting, and 101/114 MTP draft guesses; stage time can overlap. This
  points to testing expert residency, sync and transfer behavior before
  spending most of the effort on Q4 Attention kernels.
- Profiled rate 7.64 tokens/s is diagnostic only, not an uninstrumented
  throughput regression or speed measurement.

Next: same-binary MTP on/off forced replay, and GPU expert residency sweeps
with measured total VRAM and production restore guards. No new deployment.
