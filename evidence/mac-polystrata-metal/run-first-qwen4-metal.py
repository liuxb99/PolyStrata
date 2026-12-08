#!/usr/bin/env python3
"""Run only the first bounded real Qwen4 Metal smoke. This does not start 8081."""
import argparse
import hashlib
import json
import re
import signal
import subprocess as sp
import time
from pathlib import Path
from urllib.request import urlopen

BASE=Path(__file__).resolve().parents[2]
MODEL_NAMES=[f"Qwen4-35B-A3B-abliterated-UD-IQ4_XS-{i:05d}-of-00002.gguf" for i in (1,2)]
MODEL_BYTES=[20516282464,11520258240]
EXPECTED_HEALTH="8e7f2d953d931f53c37f9663cc834fe3d58daf3909c44e9201725e81a3a7376c"

def state():
    t=time.monotonic()
    with urlopen("http://127.0.0.1:8080/health",timeout=1) as r:
        raw=r.read()
    dt=time.monotonic()-t
    if hashlib.sha256(raw).hexdigest()!=EXPECTED_HEALTH or dt>0.95:
        raise RuntimeError("Original 8080 read-only health guard")
    s=sp.check_output(["sysctl","-n","vm.swapusage"],text=True)
    p=sp.check_output(["memory_pressure","-Q"],text=True)
    return float(re.search(r"used\s*=\s*([0-9.]+)M",s)[1]),int(re.search(r"free percentage:\s*(\d+)%",p)[1]),dt

def digest(p):
    with p.open("rb") as f:
        return hashlib.file_digest(f,"sha256").hexdigest()

def main():
    a=argparse.ArgumentParser()
    a.add_argument("model_dir",type=Path)
    a.add_argument("verified_o87_shard_hashes_json",type=Path)
    a.add_argument("prompt_ids",type=Path)
    a.add_argument("new_output_dir",type=Path)
    a.add_argument("--generated-tokens",type=int,choices=(32,256),default=32)
    a.add_argument("--expected-prompt-tokens",type=int,choices=(128,1024),default=None)
    a=a.parse_args()
    if sp.check_output(["git","-C",str(BASE),"branch","--show-current"],text=True).strip()!="rd/mac-polystrata-metal":
        raise RuntimeError("Wrong workspace")
    # Check actual model existence before opening hashes or making a process.
    models=[(a.model_dir/name).resolve(strict=True) for name in MODEL_NAMES]
    hashes=json.loads(a.verified_o87_shard_hashes_json.read_text())
    for model,expected_size,name in zip(models,MODEL_BYTES,MODEL_NAMES):
        if model.stat().st_size!=expected_size or digest(model)!=hashes[name]:
            raise ValueError("Shard bytes do not match verified source")
    raw=a.prompt_ids.read_text(encoding="ascii").strip()
    if not re.fullmatch(r"\d+(,\d+){31,1023}",raw) or any(int(i)>=248320 for i in raw.split(",")):
        raise ValueError("Require genuine 32–1024 token Qwen4 fixture")
    prompt_tokens=len(raw.split(","))
    if a.expected_prompt_tokens is not None and prompt_tokens != a.expected_prompt_tokens:
        raise ValueError("Expected prompt token count does not match actual fixture")
    context=2048 if prompt_tokens>384 else 1024
    exe=(BASE/"build-macos-metal/strata-poly").resolve(strict=True)
    footprint=(BASE/".local-r01/footprint-probe").resolve(strict=True)
    a.new_output_dir.mkdir(parents=False,exist_ok=False)
    out=a.new_output_dir.resolve()
    ids=out/"prompt.ids"
    ids.write_text(raw,encoding="ascii")
    preflight = []
    for i in range(4):
        preflight.append(state())
        (out / "preflight.json").write_text(json.dumps(preflight, indent=2) + "\n")
        if preflight[-1][1] < 80:
            raise RuntimeError("Preflight free memory pressure below 80%")
        if i:
            first, second = preflight[-2:]
            if second[0] <= first[0] + 16:
                break
        if i < 3:
            time.sleep(3)
    else:
        raise RuntimeError("Preflight swap grew by more than 16 MiB in three consecutive intervals")
    if sp.run(["lsof","-nP","-iTCP:8081","-sTCP:LISTEN","-t"],stdout=sp.DEVNULL).returncode==0:
        raise RuntimeError("8081 already owned by another service")
    arg=[str(exe),"--model",str(models[0]),"--kv","q4_0","--no-draft","--lookup","0","--no-gpu-experts",
         "--max-context",str(context),"--max-new",str(a.generated_tokens),"--eos-ids","2147483647","--prompt-batch","32","--temperature","0",
         "--threads","8","--seed","20261208","--tokens","@"+str(ids)]
    (out/"command.json").write_text(json.dumps(arg)+"\n")
    def on_signal(sig,frame):
        raise InterruptedError("Interrupted")
    signal.signal(signal.SIGTERM,on_signal)
    samples=[]
    deadline=time.monotonic()+150
    base_swap=second[0]
    elevated=0
    with (out/"stdout.txt").open("w") as so,(out/"stderr.txt").open("w") as se:
        child=sp.Popen(arg,cwd=BASE,stdout=so,stderr=se)
        try:
            while child.poll() is None:
                used,free,prod=state()
                v=sp.run([str(footprint),str(child.pid)],capture_output=True,text=True)
                if v.returncode:
                    if child.poll() is None: raise RuntimeError("Cannot read owned process footprint")
                    break
                mem=int(v.stdout)
                samples.append(dict(swap_mib=used,free_pct=free,health_s=prod,child_footprint_bytes=mem))
                elevated=elevated+1 if used>base_swap+128 else 0
                if mem>=30_000_000_000 or free<70 or elevated>=3 or time.monotonic()>=deadline:
                    raise RuntimeError("Memory, swap, pressure, or runtime guard")
                time.sleep(0.6)
            if child.returncode!=0: raise RuntimeError("Real model smoke failed; see engine stderr")
        finally:
            if child.poll() is None:
                child.terminate()
                try: child.wait(timeout=3)
                except sp.TimeoutExpired: child.kill(); child.wait(timeout=4)
            (out/"resource.json").write_text(json.dumps(samples,indent=2)+"\n")
    state()
    output=(out/"stdout.txt").read_text()
    ids_rows=re.findall(r"(?m)^\d+(?:,\d+)+$",output)
    if len(ids_rows)!=1 or len(ids_rows[0].split(","))!=a.generated_tokens:
        raise RuntimeError("Unexpected number of actual model output IDs")
    log=(out/"stderr.txt").read_text()
    if not re.search(rf"\bprompt {prompt_tokens} tokens\b",log):
        raise RuntimeError("Engine did not report expected prompt token count")
    if "Qwen4 q4_0 KV cache" not in log or not re.search(r"\b0 of 0 guessed tokens right\b",log):
        raise RuntimeError("Expected packed Q4 and zero draft/lookup proposals")
    print("Actual bounded model smoke emitted IDs; review output and receipts before promotion")

if __name__=="__main__":
    main()
