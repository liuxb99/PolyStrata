import json,re,sqlite3,sys
from pathlib import Path

def validate(path):
    with sqlite3.connect(str(path)) as conn:
        streams = conn.execute("""SELECT f.value, c.value FROM ProcessStreams p
          JOIN StringIds f ON f.id=p.filenameId
          JOIN StringIds c ON c.id=p.contentId""").fetchall()
    out=[s for n,s in streams if Path(n).name.startswith('stdout_')]
    err=[s for n,s in streams if Path(n).name.startswith('stderr_')]
    if len(out)!=1 or len(err)!=1:
        raise ValueError("Expected one captured application stdout and stderr")
    rows=[x for x in out[0].splitlines() if re.fullmatch(r'\d+(?:,\d+){255}',x)]
    rate=re.search(r'prompt 1024 tokens ([0-9.]+) tok/s, generated 256 tokens ([0-9.]+) tok/s \(length\)',err[0])
    if len(rows)!=1 or not rate or 'host=q4_0' not in err[0]:
        raise ValueError("Trace validation failed: expected native Q4 and exact workload")
    return {"host_kv":"q4_0","prompt_tokens":1024,"generated_tokens":256,
            "profiled_prefill_tokens_s":float(rate[1]),"profiled_decode_tokens_s":float(rate[2])}

if __name__=="__main__":
    print(json.dumps(validate(Path(sys.argv[1])),indent=2))
