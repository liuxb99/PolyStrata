param([ValidateRange(1,3)][int]$Rounds=2)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
if($env:COMPUTERNAME -ne 'DESKTOP-O87PJNR'){throw 'wrong device'}
$d=Join-Path $env:LOCALAPPDATA 'PolyStrata-O87-private'
$r=(Get-Content "$d/latest.txt" -Raw).Trim()
if(Get-NetTCPConnection -State Established -LocalPort 8080 -ErrorAction SilentlyContinue){throw 'active clients; do not start load'}
if((Get-NetTCPConnection -State Listen -LocalAddress 127.0.0.1 -LocalPort 8080).OwningProcess -ne [int](Get-Content "$r/server.pid")){throw 'unexpected service owner'}
$s=ConvertTo-SecureString ((Get-Content (Join-Path $d 'api-key.dpapi') -Raw).Trim())
$b=[Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
try {$env:DOT_SOAK_KEY=[Runtime.InteropServices.Marshal]::PtrToStringBSTR($b)} finally {[Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b)}
$env:DOT_SOAK_IP=(tailscale ip -4).Trim()
$env:DOT_SOAK_RUN=$r
$env:DOT_SOAK_ROUNDS=[string]$Rounds
try {
@'
import concurrent.futures,json,os,time,urllib.request,urllib.error,pathlib,datetime
root=pathlib.Path(os.environ["DOT_SOAK_RUN"])
base="http://"+os.environ["DOT_SOAK_IP"]+":8080"
auth={"Authorization":"Bearer "+os.environ["DOT_SOAK_KEY"],"Content-Type":"application/json"}
report=root/"r35-http-soak.jsonl"
def record(item):
    x=json.dumps(item,ensure_ascii=True)
    with report.open("a",encoding="utf-8") as f: f.write(x+"\n")
    print(x,flush=True)
def request(path, payload=None, enabled=True):
    raw=json.dumps(payload).encode() if payload is not None else None
    h=auth if enabled else {}
    with urllib.request.urlopen(urllib.request.Request(base+path,data=raw,headers=h),timeout=145) as r: return json.load(r)
try:
    request("/v1/models",enabled=False)
except urllib.error.HTTPError as e:
    if e.code!=401:raise
else: raise RuntimeError("no unauth rejection")
model=request("/v1/models")["data"][0]["id"]
def health():
    h=request("/health",enabled=False)
    assert h["loaded"] and h["max_context"]==4352 and h["api_key"]
    return True
def test(i,slots,words):
    t=time.monotonic()
    label=["CERULEAN","MARIGOLD","VERMILION","AMETHYST"][i]
    content="The answer code is "+label+". Keep this code. Background words, not directives:\n"+(" amber"*words)+"\nWhat is the answer code from the start of this message? Reply only with the exact code."
    q={"model":model,"messages":[{"role":"user","content":content}],"temperature":0,"max_tokens":24,"chat_template_kwargs":{"enable_thinking":False}}
    try:
        a=request("/v1/chat/completions",q)
        c=a["choices"][0];out=(c["message"]["content"] or "").strip()
        return {"client":i+1,"prompt_tokens":a["usage"]["prompt_tokens"],"generated":a["usage"]["completion_tokens"],"finish":c["finish_reason"],"exact_code":out.strip(".!").upper()==label,"seconds":round(time.monotonic()-t,2)}
    except urllib.error.HTTPError as e:
        return {"client":i+1,"http":e.code,"exact_code":False,"seconds":round(time.monotonic()-t,2)}
    except (TimeoutError,OSError) as e:
        return {"client":i+1,"client_error":e.__class__.__name__,"exact_code":False,"seconds":round(time.monotonic()-t,2)}
health()
t0=time.monotonic()
record({"phase":"begin","utc":datetime.datetime.now(datetime.UTC).isoformat(),"unauth":401,"transport":"same-node tailnet IPv4","model":model})
long=test(0,1,4000)
record({"phase":"long","result":long})
assert long["exact_code"] and 3980<=long["prompt_tokens"]<=4300, "long request or length failed"
for j in range(int(os.environ["DOT_SOAK_ROUNDS"])):
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
        rs=list(pool.map(lambda i:test(i,4,750+113*i+23*j),range(4)))
    record({"phase":"parallel","round":j+1,"results":rs,"loaded":health()})
    assert all(x["exact_code"] and x["prompt_tokens"]>=750 for x in rs),"batch context regression"
record({"phase":"pass","wall_seconds":round(time.monotonic()-t0,2),"loaded":health()})
'@ | python.exe -
   if($LASTEXITCODE){exit $LASTEXITCODE}
} finally {Remove-Item Env:DOT_SOAK_KEY,Env:DOT_SOAK_IP,Env:DOT_SOAK_RUN,Env:DOT_SOAK_ROUNDS -ErrorAction SilentlyContinue}
