# Mac Qwen4 dense single-session route

The common Qwen4 host now selects Metal's packed writers and readers for
explicit `--kv q4_0 --no-draft`. No Q8 K/V shadow buffers or Q8-to-FP16
workspaces are allocated for this route. It rejects unaligned heads, batch
slots, host-window paging, MTP and BasinKV in this early Metal configuration
rather than silently falling back. CUDA behavior is unchanged.

Actual native ARM64 build and all six Metal packed-storage/attention
component regressions passed, including QSA variants. The Qwen4 GGUF itself
has not been loaded on this Mac; complete model correctness, latency,
HTTP and output quality remain NOT_TESTED.

Binary SHA-256 f84901e8fa5873df6a40c330719b48a2804fb92fcef77f7a8b596df37f1a6bda.
