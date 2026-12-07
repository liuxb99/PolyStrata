# R35 restoration checkpoint — PARTIAL

Hardware: DESKTOP-O87PJNR, RTX 4060 Laptop 8 GiB. Binary built at R34 65c6f9e50998f4098ec0e6febdfe6589d6fabfd1, SHA256 1d9ffde4c113e2ec30b541d41c30010774c3f49d3ddd47b3327404aec84a40a7. Real Qwen4-35B UD-IQ4_XS. No FP16 KV fallback enabled. No new model downloads.

Run on O87 with Windows PowerShell from the dedicated worktree:
```powershell
.\evidence\start-o87-r35.ps1           # production recovery: single inference lane
curl.exe -fsS http://127.0.0.1:8080/health
tailscale serve status
.\evidence\smoke-o87-r35.ps1 -Parallel 4
```

Existing Tailscale TCP 8080 mapping is tailnet only and forwards to 127.0.0.1:8080. No firewall, Funnel, other device or Strata service changes. Listeners: one loopback Python server plus the existing Tailscale IPv4/IPv6 listeners, no wildcard. Offline mode, API bearer authentication using CurrentUser DPAPI outside Git. HTTP health is unauthenticated; models without bearer key returned 401. The authenticated end-to-end smoke went through the O87 own tailnet address, not an independent peer. Reboot/autostart and separate-peer policy not verified.

- 2026-12-07 16:55 UTC, batch-4 server: loopback /health loaded=true, one authenticated request generated 16 tokens. Four concurrent short requests then hit HTTP 503; real engine terminated: `strata-poly: batch: BasinKV: non-contiguous decode append (pos > seq_len)`. Engine log showed full-prompt reuse for two ahead-read requests directly before failure. This is not a batch pass; prior offline GPU matrices did not exercise this HTTP schedule.
- 16:57 UTC, recovery with serial execution and native q4_0, Resident256, context 4352, MTP window 4, sparse checkpoints enabled: four simultaneous HTTP clients completed via a single engine lane in 3.99/5.41/6.49/8.31 seconds (completion order), with correct answers (Earth, Five, Seven, yellow), all finish=stop, final loaded=true and unauthenticated probe returned HTTP 401. Real engine output reported drafts accepted 4 of 8 for the last request. This is not a parallel CUDA batch test.
- Provisioned only the authorized O87 service. Mac Strata 8080 untouched. Clean launcher defaults audit off; the first serial recovery instance still emitted bounded test-session audit lines because the audited code gates on environment presence instead of value. A later planned service restart should use the clean default.

Do not switch the live listener to batch 4 until the HTTP promotion/co-read/prefix regression passes. Reproduce the failing mode only on an isolated test port (or a guarded maintenance window), as it can stop the engine. Preserve the existing unstaged basinkv.cpp edits.
