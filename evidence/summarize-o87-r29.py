"""Summarize the fixed resident-256 R29 matrix. Never treats missing/mismatched evidence as a pass."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import time

def dig(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

p = argparse.ArgumentParser()
p.add_argument("matrix", type=Path)
p.add_argument("--wait", type=int, default=0, help="seconds for the already running experiment to finish")
p.add_argument("--out", type=Path)
a = p.parse_args()
cases = [(n,b,f"prompt-{n}-batch-{b}") for n in (300,1024,4096) for b in (1,2,4)]
deadline = time.monotonic() + a.wait
while True:
    waiting = [k for n,b,k in cases if not (a.matrix/(k+".result.json")).is_file()
               and not (a.matrix/(k+".failed.txt")).is_file()]
    if not waiting or time.monotonic() >= deadline:
        break
    time.sleep(min(15, max(0, deadline - time.monotonic())))
binary = (a.matrix/"exe.sha256").read_text().strip().lower()
assert re.fullmatch(r"[a-f0-9]{64}", binary)
receipts=[]
for n,b,k in cases:
    jf=a.matrix/(k+".result.json")
    ef=a.matrix/(k+".stderr.txt")
    af=a.matrix/(k+".args.txt")
    row={"prompt_tokens":n,"batch":b,"case":k,"status":"INCOMPLETE"}
    if jf.is_file() and ef.is_file() and af.is_file():
        rec=json.loads(jf.read_text())
        log=ef.read_text()
        args=af.read_text()
        launch=args.split()
        opts={launch[i]: launch[i+1] for i in range(len(launch)-1) if launch[i].startswith("--")}
        pairs=[(int(s),int(got),int(new)) for s,got,new in re.findall(r"check-batch: sequence (\d+): the first (\d+) of (\d+) tokens as on its own",log)]
        dr=re.search(r",\s*(\d+)\s+of\s+(\d+)\s+guesses right",log)
        true=(rec.get("case")==k and rec.get("exit")==0 and rec.get("packed") is True
              and rec.get("exe_sha256","").lower()==binary and "host=q4_0" in log
              and "resident 256 tok" in log and "--basinkv" in launch and "--kv" not in launch
              and "--batch-mtp" in launch and opts.get("--basinkv-kv-quant")=="q4_0"
              and opts.get("--basinkv-resident")=="256" and opts.get("--batch")==str(b)
              and opts.get("--check-batch")==str(b) and opts.get("--max-new")=="32"
              and len(opts.get("--tokens","").split(","))==n
              and pairs==[(i,32,32) for i in range(1,b+1)]
              and dr is not None and 0 <= int(dr.group(1)) <= int(dr.group(2)) and int(dr.group(2))>0)
        row.update(status="PASS" if true else "FAIL", matched=pairs,
                   drafts_accepted=int(dr.group(1)) if dr else None,
                   drafts_attempted=int(dr.group(2)) if dr else None,
                   wall_s=rec.get("wall_s"),gpu_board_peak_MiB=rec.get("gpu_board_peak_MiB"),
                   raw_log_sha256=dig(ef),raw_args_sha256=dig(af))
    receipts.append(row)
summary={"matrix":a.matrix.name,"binary_sha256":binary,"passed":sum(r["status"]=="PASS" for r in receipts),"cases":receipts}
print(json.dumps(summary,indent=2),flush=True)
if summary["passed"]!=len(cases):
    raise SystemExit(1)
if a.out:
    a.out.mkdir(exist_ok=False, parents=True)
    (a.out/"summary.json").write_bytes((json.dumps(summary,indent=2)+"\n").encode())
    for n,b,k in cases:
        for ext in (".args.txt",".stderr.txt",".result.json"):
            f=a.matrix/(k+ext)
            (a.out/f.name).write_bytes(f.read_bytes().replace(b"\r\n",b"\n"))
    md = ["# O87 R29 — Resident 256 Packed Q4, single vs batch", "",
          "RTX 4060 Laptop GPU (SM89), Windows MSVC CUDA 13.3; same R28 executable for all nine cases.",
          f"SHA256: `{binary}`.",
          "Greedy 32-token continuation after each requested prompt length; compare to standalone per sequence.",
          "Four-way prompts remove initial tokens by sequence, so the shortest is three tokens below the listed maximum.",
          "Repeated deterministic IDs and CPU-resident experts isolate state correctness, not eventual production quality or speed.",
          "No FP16 KV fallback. Board memory includes all resident GPU processes. Wall time includes model load, prefill and checks.",
          "", "| Prompt max tokens | Batch | Matched generated IDs | Draft accepted / attempted | Wall s | GPU board MiB |","|---:|---:|---:|---:|---:|---:|"]
    for r in receipts:
        md.append(f"| {r['prompt_tokens']} | {r['batch']} | {32*r['batch']} / {32*r['batch']} | {r['drafts_accepted']} / {r['drafts_attempted']} | {r['wall_s']} | {r['gpu_board_peak_MiB']} |")
    md += ["", "Run: `powershell -NoProfile -ExecutionPolicy Bypass -File evidence/run-o87-q4-matrix.ps1`.",
           "Recheck: `python evidence/summarize-o87-r29.py evidence/<exact-matrix-dir>`.",
           "Archived text files are LF-normalized; SHA fields refer to original raw Windows outputs."]
    (a.out/"README.md").write_bytes(("\n".join(md)+"\n").encode())
