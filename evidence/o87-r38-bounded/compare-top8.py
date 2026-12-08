"""Compare printed top probabilities only; no inference about unobserved tails."""
import json,sys,math,re,hashlib
from pathlib import Path
root=Path(sys.argv[1])
budget=int(sys.argv[2]) if len(sys.argv)>2 else 1024
receipt=json.loads((root/"partial-summary.json").read_text())
assert len(receipt)==2 and all(row["budget_mib"]==budget and row["draft_attempt"]==0 for row in receipt)
follow=(root/"forced.ids").read_text().strip()
assert hashlib.sha256(follow.encode("ascii")).hexdigest()=="6cea72b679cbc75ae6ded35c23521132a60d98e7cd036ff2cb52994c302ee409"
def read(stem):
    log=(root/(stem+".err")).read_text()
    emit=(root/(stem+".out")).read_text().splitlines()
    assert follow in emit and "host=q4_0" in log
    rows=[]
    for line in log.splitlines():
        if line.startswith("top "):
            pairs=[(int(i),float(p)) for i,p in (t.split(":") for t in line[4:].split())]
            assert len(pairs)==len({i for i,_ in pairs})==8 and all(math.isfinite(p) and 0<=p<=1 for _,p in pairs)
            rows.append(pairs)
    assert len(rows)==256,len(rows)
    return rows
a,b=[read(row["case"]) for row in receipt]
mismatch=[i+1 for i,(x,y) in enumerate(zip(a,b)) if x[0][0]!=y[0][0]]
changed=[i+1 for i,(x,y) in enumerate(zip(a,b)) if x!=y]
delta=max(abs(dict(x)[k]-dict(y)[k]) for x,y in zip(a,b) for k in dict(x).keys()&dict(y).keys())
print(json.dumps(dict(top1_mismatch_positions=mismatch,changed_printed_top8_rows=len(changed),first_changed_printed_top8=changed[:1],max_shared_printed_probability_delta=delta,pos191=[a[190],b[190]],limitation="Forced replay reads host logits; original greedy device pick route is not proven identical."),indent=2))
