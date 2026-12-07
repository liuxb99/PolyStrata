# O87 R30 — opt-in Packed Q4 batch draft fusion

R29 base: 14814e2d46d16c5e8b7a8e488aa77df3a35d8ec4. CUDA 13.3 / MSVC SM89; RTX 4060 Laptop.
Grouped embedding, hyperconnection, attention projections, FFN and output head; independent per-sequence packed attention/cache state.
Draft-only checkpoints enforce rollback without changing the existing R27 verifier transaction. Fused path is opt-in, serial remains default.
Both cases compared exact ordered draft IDs and the greedy committed outputs against the serial draft path and standalone sequence decode.

| Prompt | Serial/Fused accepted of attempted | Actual grouped calls | Continuation serial ms | Continuation fused ms |
|---:|---:|---:|---:|---:|
| 96 | 31/46 = 31/46 | 15 | 5391 | 5601 |
| 300 | 64/64 = 64/64 | 16 | 3288 | 3517 |

Repeat: powershell -NoProfile -ExecutionPolicy Bypass -File evidence/run-o87-r30-ab.ps1.
96-token test staggers and exercises rejects. 300-token test starts all sequences beyond resident 256.
One paired run per prompt; not sufficient evidence of a speedup. No default promotion, no FP16 KV fallback.
Exact executable SHA256: 6a6ea1327608e26fa6cf4e211f2a7a82d1230746b4209a147fbc731f39085964.
