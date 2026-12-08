import itertools,json,sys
from pathlib import Path
root=Path(sys.argv[1])
base=Path("evidence/o87-r38-bounded/compare-top8.py").read_text().split("a,b=[read",1)[0]
base=base.replace("len(receipt)==2","len(receipt)==4")
exec(compile(base,"compare-top8 shared input gates","exec"))
order=("off","on","on","off")
observed=[read(row["case"]) for row in receipt]
def compare(a,b):
    change=[i+1 for i,(x,y) in enumerate(zip(a,b)) if x!=y]
    top1=[i+1 for i,(x,y) in enumerate(zip(a,b)) if x[0][0]!=y[0][0]]
    return dict(changed_top8=len(change),first_changed=change[0] if change else None,top1_count=len(top1),top1_positions=top1)
print(json.dumps(dict(binary_sha256="d4aca9effabe4f940a784269e64d013c1f3cb5b1817b51d152f1d0d37058ee86",batch=2,arms=list(order),runs=receipt,pairs=[dict(run=[i+1,j+1],arm=[order[i],order[j]],**compare(observed[i],observed[j])) for i,j in itertools.combinations(range(4),2)],scope="Host printed top 8 on forced replay. Not device greedy, not a throughput comparison against existing binary. Fence placement tests only the main stream at the chosen prefill boundary."),indent=2))
