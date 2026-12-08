# R03 transfer readiness and first real-model guard

The O87 Tailscale agent matched the Mac's independently read stable peer ID
and verified a direct route, one response without DERP. The actual 38-byte
O87 canary was received in the Mac's Downloads directory as expected:
SHA-256 0765ceedd278f13dae1e9999a784d56a99b5151126dfbd73fc535f1187c60b1f.
No connection changes and no cloud computer carried the data.
Windows SSH currently listens only on loopback. Only the exact model shards,
their source hash manifest, and validated tokenizer assets follow the canary.

The sender waits until existing O87 CUDA timing/profile work is complete.
The receiver recognizes only the uniquely named incoming files. It checks
known sizes and original SHA-256, validates the actual written copies and
will not replace a pre-existing model. Full-size transfer is still PENDING.

The first actual-model smoke is separate, not HTTP. The compiled macOS
footprint probe measured a 1,229,040-byte owned process, and the runner
rejected a missing model before writing output or launching a process.
Do not call this a model or 8081 test. The real first test requires both
exact shards (32,036,540,704 B on disk), true Qwen4 prompt IDs and adequate
headroom. It starts at context 1,024, with the 30 GB physical footprint guard,
and watches baseline 8080 health, system pressure and swap trend. It sends
no generation requests to production.

## Direct tokenizer receipt

After O87 completed the Nsight capture, the direct sender delivered its source
manifest and Qwen4 tokenizer archive. Mac-side verification recomputed the archive
SHA-256 against the transferred sender hash and used this branch's tokenizer to
encode/decode English, Traditional Chinese, and C++ exactly (11, 12, 16 tokens).
Reproduce with the local Python 3.12 environment:

    python evidence/mac-polystrata-metal/verify-transferred-tokenizer.py archive.zip sender-sha256.txt

This tests the received tokenizer only, not Qwen4 inference. Neither GGUF
shard is counted as received until the separate receiver verifies it.
