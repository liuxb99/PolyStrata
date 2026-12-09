# O87: original Strata Qwen4 comparator

Single RTX 4060 Laptop GPU, existing Qwen4-35B-A3B Abliterated UD-IQ4_XS only. No replacement, download, or requantization of model weights.

| Item | Verified evidence |
|---|---|
| Latest upstream main at review | 3c18849d1ec6a9d737c05a691b0f339f502da6e5 |
| Stable tag (peeled) | v0.2.29 / 3f72fa282604d2405e00a73c928c5076bc0c0df0 |
| Official Windows CUDA13 asset | v0.2.29 / component 0.1.77 / 694765674 bytes |
| Archive SHA256 | 01fadbf3d2e33d00c9a1be936c80a99563525a59e82b1d6fd6141341fc52b808 |
| Component build manifest | 84b1e8307f54+cuda13.0; sm_89 included; manifest entrypoint strata.exe |
| Companion q4-lite binary SHA256 | 7016d4bb7d0a38fd2f7f5debaf2d1a35c41adf48a1e8034bbea2d0531115d63c |
| Actual executable probe | version 0.1.77; vision, MTP, loop, parallel, serve, dflash2 advertised |
| Existing GGUF header | qwen4exp / qwen4 tokenizer / 41 blocks / one nextn layer, six blk.40.nextn tensors; both local shards read |
| Load / inference / MTP / performance | NOT TESTED by this receipt |

Use the package's GGUF entrypoint and inspect run arguments, not only the component name. The companion strata-q4-lite CLI source advertises .strata-native model input; do not substitute those weights for the player's GGUF. Confirm whether the release entrypoint accepts the original pair directly or needs an unchanged-data view. Audit any draft packing step separately: "native" expert packing does not promise that other tensors are never requantized. First match no-draft Q4_0 KV on all arms. Only try MTP if compatible with the exact existing draft tensors and quality gate. Tool parser tests belong to the host plus engine protocol, not the feature banner.

Keep production on its current binary. The least-disruptive next experiment is a side-by-side upstream GGUF adapter under the existing application host; do not assume that upstream's KV layout is PolyStrata's, or commit to a rebase before real timings, correctness and multi-model regression. Compare to latest llama.cpp on the same GPU and settings; report non-comparable behavior separately. No production changes.
