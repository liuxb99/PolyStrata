param([ValidateSet(1,4)][int]$Parallel=1,[switch]$Long)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$d=Join-Path $env:LOCALAPPDATA 'PolyStrata-O87-private'
$s=ConvertTo-SecureString ((Get-Content (Join-Path $d 'api-key.dpapi') -Raw).Trim())
$b=[Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
try {$env:DOT_SMOKE_KEY=[Runtime.InteropServices.Marshal]::PtrToStringBSTR($b)} finally {[Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b)}
$env:DOT_SMOKE_IP=(tailscale ip -4).Trim()
$env:DOT_SMOKE_PARALLEL=[string]$Parallel
$env:DOT_SMOKE_LONG=[string][int]$Long.IsPresent
try {
@'
import concurrent.futures, json, os, time, urllib.request, urllib.error
def request(path, payload=None, auth=True):
    h = {"Authorization": "Bearer " + os.environ["DOT_SMOKE_KEY"]} if auth else {}
    if payload is not None:
        h["Content-Type"] = "application/json"
    raw = json.dumps(payload).encode() if payload is not None else None
    with urllib.request.urlopen(urllib.request.Request(base + path, headers=h, data=raw), timeout=125) as r:
        return json.load(r)
base = "http://" + os.environ["DOT_SMOKE_IP"] + ":8080"
try:
    request("/v1/models", auth=False)
except urllib.error.HTTPError as e:
    assert e.code == 401, e.code
else:
    raise AssertionError("unauthenticated models request succeeded")
model = request("/v1/models")["data"][0]["id"]
questions = ["What is two plus three?", "Name the planet where people live.", "Write the English word for the number seven.", "Name the color of ripe bananas."]
long = os.environ["DOT_SMOKE_LONG"] == "1"
expected = [("five","5"),("earth",),("seven","7"),("yellow",)]
def one(pair):
    i, q = pair
    start = time.monotonic()
    try:
        a = request("/v1/chat/completions", {"model": model, "messages": [{"role": "user", "content": q + (" Start with the answer, then explain it in three full sentences for a school textbook." if long else " Answer in one or two words.")}], "temperature": 0, "max_tokens": 128 if long else 48, "chat_template_kwargs": {"enable_thinking": False}})
        c = a["choices"][0]
        answer = (c["message"]["content"] or "").strip()
        return {"i":i+1, "answer":answer[:64], "ok": any(s in answer.lower() for s in expected[i]), "tokens":a["usage"]["completion_tokens"], "stop":c["finish_reason"], "seconds":round(time.monotonic()-start,2)}
    except urllib.error.HTTPError as e:
        return {"i":i+1,"http_error":e.code,"ok":False}
with concurrent.futures.ThreadPoolExecutor(max_workers=int(os.environ["DOT_SMOKE_PARALLEL"])) as pool:
    results = list(pool.map(one,enumerate(questions)))
health = request("/health",auth=False)
print(json.dumps({"transport":"same-node tailnet IPv4","unauth":401,"model":model,"results":results,"loaded":health["loaded"]}))
assert health["loaded"] and all(x["ok"] for x in results)
'@ | python.exe -
    if($LASTEXITCODE -ne 0){exit $LASTEXITCODE}
} finally {Remove-Item Env:DOT_SMOKE_KEY,Env:DOT_SMOKE_IP,Env:DOT_SMOKE_PARALLEL,Env:DOT_SMOKE_LONG -ErrorAction SilentlyContinue}
