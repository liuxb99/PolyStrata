# R35 extended HTTP validation — 2026-12-07 UTC

Run on O87 with the exact deployed native Q4 / Resident256 / context 4352 / MTP / batch4 image from the base R35 report. No restart, config change, new weight download or FP16 KV fallback.

```powershell
.\evidence\soak-o87-r35.ps1 -Rounds 2
```

The harness goes through the authenticated same-machine Tailscale IPv4 forwarding path and aborts start if the listener owner or current work is unexpected. It checks the unauthenticated 401, then one 4,062-token prompt and two bursts of four requests. Each must recover its exact early code; all 9 passed. Long request 20.59 s, 5 tokens out, native engine 2/2 MTP proposals accepted. Concurrent requests 812–1,174 prompt tokens, 4.34–19.52 s end to end. Total 56.18 s, identical server/engine processes, no matching restart/error signatures, final loaded state true. Board usage samples 3,279–3,569 MiB out of 8,188 MiB (21 two-second samples, not a true peak).

Same-node Tailscale IPv6 /health loaded successfully; 8080 forward is still tailnet-only and goes to 127.0.0.1; no wildcard listener. The restricted scope did not use any independent peer or test reboot. Acceptance is for tested local deployment and same-node overlay, not for other peers/ACLs or a multi-hour soak.
