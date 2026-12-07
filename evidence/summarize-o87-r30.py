from pathlib import Path
import json,re,sys,time
run=Path(sys.argv[1]); out=Path(sys.argv[2])
base="14814e2d46d16c5e8b7a8e488aa77df3a35d8ec4"
end=time.monotonic()+240
while not (run/'summary.json').exists() and time.monotonic()<end:time.sleep(5)
rows=json.loads((run/'summary.json').read_text(encoding='utf-8-sig'))
assert len(rows)==2 and {r['prompt'] for r in rows}=={96,300} and all(r['passed'] for r in rows)
assert len({r['executable_sha256'] for r in rows})==1
for row in rows:
 n=row['prompt']; logs=[(run/f'{n}-{mode}.stderr.txt').read_text() for mode in ('serial','fused')]
 traces=[re.findall(r'^q4-draft-audit[^\n]*',s,re.M) for s in logs]
 assert traces[0] and traces[0]==traces[1]
 assert all('host=q4_0' in s for s in logs)
 p=[re.findall(r'check-batch: sequence (\d+): the first (\d+) of (\d+) tokens as on its own',s) for s in logs]
 assert len(p[0])==4 and p[0]==p[1] and all(a==b for _,a,b in p[0])
 times=[int(re.search(r'check-batch:.*steps.* in ([0-9]+) ms(?:\s|\()',s).group(1)) for s in logs]
 row['continuation_step_ms_serial'],row['continuation_step_ms_fused']=times
out.mkdir(exist_ok=False)
for f in sorted(run.glob('*.stderr.txt'))+sorted(run.glob('*.args.txt')):
 (out/f.name).write_bytes(f.read_bytes().replace(b'\r\n',b'\n'))
(out/'summary.json').write_bytes((json.dumps(rows,indent=2)+'\n').encode())
lines=['# O87 R30 — opt-in Packed Q4 batch draft fusion','','R29 base: '+base+'. CUDA 13.3 / MSVC SM89; RTX 4060 Laptop.',
 'Grouped embedding, hyperconnection, attention projections, FFN and output head; independent per-sequence packed attention/cache state.',
 'Draft-only checkpoints enforce rollback without changing the existing R27 verifier transaction. Fused path is opt-in, serial remains default.',
 'Both cases compared exact ordered draft IDs and the greedy committed outputs against the serial draft path and standalone sequence decode.',
 '', '| Prompt | Serial/Fused accepted of attempted | Actual grouped calls | Continuation serial ms | Continuation fused ms |',
 '|---:|---:|---:|---:|---:|']
for r in rows:
 lines.append(f"| {r['prompt']} | {r['serial_accepted']}/{r['serial_attempted']} = {r['fused_accepted']}/{r['fused_attempted']} | {r['fused_calls']} | {r['continuation_step_ms_serial']} | {r['continuation_step_ms_fused']} |")
lines+=['','Repeat: powershell -NoProfile -ExecutionPolicy Bypass -File evidence/run-o87-r30-ab.ps1.',
 '96-token test staggers and exercises rejects. 300-token test starts all sequences beyond resident 256.',
 'One paired run per prompt; not sufficient evidence of a speedup. No default promotion, no FP16 KV fallback.',
 'Exact executable SHA256: '+rows[0]['executable_sha256']+'.']
(out/'README.md').write_bytes(('\n'.join(lines)+'\n').encode())
