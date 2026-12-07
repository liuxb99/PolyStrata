# R35 service batch regression — O87, 2026-12-07 UTC

Canonical Qwen4 Packed Q4 BasinKV on RTX 4060 Laptop 8 GiB, CUDA SM89. The production footprint is Q4_0 / Resident256 / context 4352 / MTP window 4 / four engine slots / incremental checkpoints. No FP16 KV fallback, new models, public listeners, Tailscale map changes, or Mac actions.

Prior build advertised generic BCO ahead-read and hit two fully co-read prompts, then fatal BasinKV non-contiguous decode append and HTTP 503. The service change suppresses BCO advertisement/collection and execution only on the validated canonical `--basinkv-kv-quant q4_0` configuration. BGEN and batch-MTP continue. It is an isolation fix, not a claim that BCO itself is repaired. CLI aliases were not part of this deployed binary or validation.

On-device build linked `build-msvc89/strata-poly-r35.exe` independently of the live prior executable (SHA256 `879b9ff7ffc580c88966c46ec60ecad4d9866111e40e081f41cada082269f38f`). Original fallback unchanged `1d9ffde4c113e2ec30b541d41c30010774c3f49d3ddd47b3327404aec84a40a7`. Launch replacement used the same launcher logic with this allowlisted alternate path and explicit four slots. Local 8080 health stayed loaded after the test. Engine log reported Q4_0, Resident256, BCO guard active, BGEN prompt admissions; busy/idle device readings captured approximately 3277–3279 MiB board usage, not a sampler peak.

Authenticated same-node Tailscale IPv4 end-to-end:
- Short regression, 4 simultaneous clients: 4/4 expected answers, all stop/2 tokens; 1.49, 4.13, 3.29, 2.43 seconds by request order.
- Long regression, 4 simultaneous clients: 4/4 substantive answers, all stop; generated 42/73/85/80 tokens at 11.52/16.80/17.27/16.80 seconds. No 503 and same engine remains loaded.
- No-bearer GET /v1/models HTTP 401 in both. No wildcards. Only the existing tailnet-only TCP forward; independent tailnet peer, reboot persistence, and sustained soak are not verified.

Commands on O87:
```powershell
.\evidence\build-o87-r35.ps1
.\evidence\start-o87-r35.ps1 -Parallel 4
.\evidence\smoke-o87-r35.ps1 -Parallel 4
.\evidence\smoke-o87-r35.ps1 -Parallel 4 -Long
curl.exe -fsS http://127.0.0.1:8080/health
```
The start script refuses occupied local 8080; do not run it against a live instance. Serial emergency rollback uses `-Parallel 1` with the original validated binary. Rebuilt executables must be hashed and allowlisted after validation. The build helper must not overwrite a live candidate; stop the owned process first or use a separate test filename.
