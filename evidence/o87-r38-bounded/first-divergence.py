"""Compare emitted token sequences, not floating-point logits."""
import json
import re
import sys
from pathlib import Path
from itertools import combinations

def emitted(path, n=256):
    matches = [row for row in path.read_text().splitlines()
               if re.fullmatch(r"[0-9]+(?:,[0-9]+)*", row)
               and row.count(",") == n - 1]
    if len(matches) != 1:
        raise ValueError(f"expected exactly one validated {n}-token row: {path.name}")
    return tuple(map(int, matches[0].split(",")))

def compare(a,b):
    first=next((i for i,(x,y) in enumerate(zip(a,b)) if x!=y),None)
    if len(a)!=len(b):
        raise ValueError("comparison length mismatch")
    return {"shared_prefix":len(a) if first is None else first,
            "first_1based":None if first is None else first+1,
            "tokens":None if first is None else [a[first],b[first]]}

def main(root):
    receipts=json.loads((root/"partial-summary.json").read_bytes())
    rows=[]
    for a,b in combinations(receipts,2):
        if a["budget_mib"]!=b["budget_mib"]:
            continue
        pair=[a["case"],b["case"]]
        rows.append(dict(cases=pair,budget_mib=a["budget_mib"],
                    **compare(*(emitted(root/(x+".out")) for x in pair))))
    return rows

if __name__=="__main__":
    assert compare((1,2,3),(1,2,4))["first_1based"]==3
    assert compare((1,2,3),(1,2,3))["first_1based"] is None
    print(json.dumps(main(Path(sys.argv[1])),indent=2))
