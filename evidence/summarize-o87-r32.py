from pathlib import Path
import json,re,time,sys
source=Path(sys.argv[1]); out=Path(sys.argv[2]); limit=time.monotonic()+450
j=source/'summary.json'
while not j.exists() and time.monotonic()<limit:time.sleep(5)
a=json.loads(j.read_text(encoding='utf-8-sig'))
assert len(a)==2 and {r['prompt'] for r in a}=={96,300} and all(r['passed'] for r in a)
assert len({r['executable_sha256'] for r in a})==1
assert all(r['forced_failure_fallback_pass'] for r in a) and a[1]['runs']['graphs']['split_reused'] > 0
assert min(r['runs']['graphs']['captured'] for r in a)>0
assert min(r['runs']['graphs']['reused'] for r in a)>0
for row in a:
 n=row['prompt']
 base=(source/f'{n}-eager.stderr.txt').read_text()
 for mode in ['graphs','forced-resource']:
  t=(source/f'{n}-{mode}.stderr.txt').read_text()
  for exp in [r'^q4-draft-audit[^\n]*',r'^check-batch: sequence [^\n]*']:
   x,y=[re.findall(exp,q,re.M) for q in (base,t)]
   assert x and x==y,(n,mode,exp)
out.mkdir(exist_ok=False)
for f in sorted(source.glob('*.stderr.txt'))+sorted(source.glob('*.args.txt')):
 (out/f.name).write_bytes(f.read_bytes().replace(b'\r\n',b'\n'))
(out/'summary.json').write_bytes((json.dumps(a,indent=2)+'\n').encode())
b=['# O87 R32 — opt-in packed Q4 batch tail graphs','',
   'This is a bounded tail-only graph, not a whole-step graph. Recurrent/attention heads, host-managed packed KV appends, drafting, and routing remain eager.',
   'Same binary RTX 4060 Laptop / CUDA 13.3 / MSVC SM89. No FP16 KV fallback.',
   'STRATA_Q4_BATCH_TAIL_GRAPH=1 activates the stable Qwen4 fixed-layer residual-write in normal and split-batch lanes; the default remains eager.',
   'R32 validation captured and replayed real graphs, and forced graph-instantiation failure to verify eager fallback without losing token parity.',
   '', '| Prompt | captures | replays from cache | continuation eager ms | graph ms | forced eager fallback calls |','|---:|---:|---:|---:|---:|---:|']
for r in sorted(a,key=lambda z:z['prompt']):
 g=r['runs']['graphs'];e=r['runs']['eager'];q=r['runs'].get('forced-resource',{})
 b.append(f"| {r['prompt']} | {g['captured']} | {g['reused']} | {e['continuation_ms']} | {g['continuation_ms']} | {q.get('eager_fallback','not run')} |")
b+=['','All emitted draft IDs and committed greedy IDs match case-for-case. 96 staggers prompts and includes rejects; 300 exercises beyond resident 256.',
    'Both early trials missed the R300 split-batch branch; this fix keys by shifted scratch row offset and row width. Pending MoE combines remain eager. Per-mode single runs are not a throughput claim. Repeat: powershell -NoProfile -ExecutionPolicy Bypass -File evidence/run-o87-r32-tailgraph.ps1.',
    'Same executable SHA256: '+a[0]['executable_sha256']]
(out/'README.md').write_bytes(('\n'.join(b)+'\n').encode())
