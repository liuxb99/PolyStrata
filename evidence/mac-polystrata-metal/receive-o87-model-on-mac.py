#!/usr/bin/env python3
"""Receive only the two named phase-1 shards via direct Taildrop Downloads."""
import hashlib
import fcntl
import json
import os
import re
import shutil
import stat
import subprocess
import time
import zipfile
from pathlib import Path, PurePosixPath
from urllib.request import urlopen

DOWNLOAD=Path.home()/"Downloads"
MODEL_ROOT=Path("/Volumes/SSD2T/models/PolyStrata-Qwen4-35B-A3B-UD-IQ4_XS")
NAMES={f"Qwen4-35B-A3B-abliterated-UD-IQ4_XS-{i:05d}-of-00002.gguf":n
       for i,n in ((1,20516282464),(2,11520258240))}
MANIFEST="dot-polystrata-model-sha256-v1.json"
INCOMING="dot-polystrata-incoming-v1-"
ZIP="dot-polystrata-qwen4-tokenizer-v1.zip"
ZIP_HASH="dot-polystrata-qwen4-tokenizer-sha-v1.txt"
RECEIVER_LOCK=Path(__file__).resolve().parents[2]/".local-r01"/"o87-receive.lock"
BASELINE="8e7f2d953d931f53c37f9663cc834fe3d58daf3909c44e9201725e81a3a7376c"

def health():
    with urlopen("http://127.0.0.1:8080/health",timeout=1) as r:
        if hashlib.sha256(r.read()).hexdigest()!=BASELINE:
            raise RuntimeError("Live Mac 8080 health identity changed")

def size(p):
    try:
        st=p.lstat()
        if not stat.S_ISREG(st.st_mode): raise RuntimeError("Unexpected inbound non-regular file")
        return st.st_size
    except FileNotFoundError:
        return -1

def waitfor(name,test,until):
    path=DOWNLOAD/name
    while time.monotonic()<until:
        if test(size(path)):
            return path
        time.sleep(5)
    raise TimeoutError("No verified receipt for "+name)

def digest(p):
    with p.open("rb") as f:
        return hashlib.file_digest(f,"sha256").hexdigest()

def publish_verified(part, dest):
    """Same-volume no-clobber publish; hard links and RENAME_EXCL fail on ExFAT."""
    part_stat=part.lstat()
    if size(dest)!=-1:
        raise FileExistsError(dest)
    if part.parent != dest.parent or not stat.S_ISREG(part_stat.st_mode):
        raise ValueError("Unexpected publish paths")
    subprocess.run(["/bin/mv","-n",str(part),str(dest)],check=True)
    # macOS mv -n returns zero even if it skipped an existing destination.
    if size(part)!=-1 or size(dest)!=part_stat.st_size:
        raise RuntimeError("No-clobber publish did not move the verified file")

def main():
    RECEIVER_LOCK.parent.mkdir(exist_ok=True)
    with RECEIVER_LOCK.open("a") as lock:
        fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
        receive()

def receive():
    until=time.monotonic()+115*60
    mf=waitfor(MANIFEST,lambda n:20<n<4096,until)
    raw=json.loads(mf.read_text(encoding="ascii"))
    if set(raw)!=set(NAMES) or any(not re.fullmatch(r"[0-9a-f]{64}",raw[n]) for n in raw):
        raise ValueError("Bad source manifest")
    if not MODEL_ROOT.parent.is_dir():
        raise ValueError("Model volume is not present")
    MODEL_ROOT.mkdir(exist_ok=True)
    if MODEL_ROOT.is_symlink():
        raise ValueError("Unexpected model path symlink")
    verified=[]
    for name,n in NAMES.items():
        dest=MODEL_ROOT/name
        if dest.exists():
            if size(dest)!=n or digest(dest)!=raw[name]:
                raise ValueError("Existing model differs; never overwrite")
            verified.append({"name":name,"bytes":n,"sha256":raw[name],"from":"existing verified"})
            continue
        source=waitfor(INCOMING+name,lambda sz:sz==n,until)
        started=time.monotonic()
        part=dest.with_suffix(dest.suffix+".partial")
        health()
        if size(part)!=-1:
            # Resume the file already copied and fsynced by the prior invocation.
            if size(part)!=n or digest(part)!=raw[name]:
                raise ValueError("Existing partial differs; never overwrite")
        else:
            if shutil.disk_usage(MODEL_ROOT).free<n+30_000_000_000:
                raise RuntimeError("Not enough guarded SSD capacity; leave incoming file intact")
            h=hashlib.sha256()
            with source.open("rb") as src, part.open("xb") as dst:
                remaining=n
                while remaining:
                    block=src.read(min(8<<20,remaining))
                    if not block: raise EOFError("Short inbound shard")
                    dst.write(block);h.update(block);remaining-=len(block)
                    if remaining%(512<<20)<len(block): health()
                dst.flush();os.fsync(dst.fileno())
            if size(part)!=n or h.hexdigest()!=raw[name] or digest(part)!=raw[name]:
                raise ValueError("Shard verification failed; preserve both inputs")
        health()
        publish_verified(part,dest)
        source.unlink()  # Only the newly received unique transit copy, after full verification.
        verified.append({"name":name,"bytes":n,"sha256":raw[name],
                         "local_move_verify_seconds":round(time.monotonic()-started,3)})
        print("MODEL_SHARD_VERIFIED",name,flush=True)
    hfile=waitfor(ZIP_HASH,lambda n:63<n<80,until)
    expected=hfile.read_text().strip()
    zp=waitfor(ZIP,lambda n:0<n<150_000_000,until)
    if not re.fullmatch(r"[0-9a-f]{64}",expected) or digest(zp)!=expected:
        raise ValueError("Tokenizer zip SHA mismatch")
    td=MODEL_ROOT/"tokenizer"; td.mkdir(exist_ok=False)
    with zipfile.ZipFile(zp) as arc:
        files=arc.infolist()
        for item in files:
            unit=PurePosixPath(item.filename)
            if (unit.is_absolute() or ".." in unit.parts or "\\" in item.filename or
                    stat.S_ISLNK(item.external_attr>>16)):
                raise ValueError("Invalid tokenizer archive entry")
        if sum(x.file_size for x in files)>150_000_000: raise ValueError("Tokenizer exceeds size")
        arc.extractall(td)
    if not (td/"vocab.json").is_file(): raise RuntimeError("Tokenizer vocab missing")
    health()
    with (MODEL_ROOT/"verified-o87-shards.json").open("x") as f:
        json.dump(raw,f,indent=2); f.write("\n")
    with (MODEL_ROOT/"transfer-receipt.json").open("x") as f:
        json.dump({"shards":verified,"tokenizer_sha256":expected},f,indent=2); f.write("\n")
    print("MAC_MODEL_TRANSFER_COMPLETE",flush=True)

if __name__=="__main__":
    main()
