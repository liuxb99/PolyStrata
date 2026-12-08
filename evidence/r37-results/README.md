# R37 profile markers (instrumentation smoke, not the model profile)

An opt-in CUDA build, STRATA_POLY_NVTX=ON, emits independent poly.prefill
and poly.decode ranges for Session::generate. Normal builds do not have
NVTX markers or timer overhead. Exception and early return scopes close
their ranges safely.

O87 MSVC compiled and ran the standalone probe with and without the
macro. NVIDIA Nsight Systems 2026.1.3 imported the opt-in executable's
real trace and reported one completed range each, including an
idempotent explicit finish and a destructor finish.

These are CPU marker checks, not any quantized inference profiling,
throughput gain, or proof of the remaining Decode bottleneck. The
historical real-workload jobs stay separate from profiler activity.
