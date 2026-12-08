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
carry={row["case"]:re.findall(r"Q4_CARRY_SAMPLE pos=(\d+) count=(\d+) bytes=(\d+) fnv64=([a-f0-9]{16})",(root/(row["case"]+".err")).read_text()) for row in receipt}
assert [len(carry[row["case"]]) for row in receipt]==[0,3,3,0]
assert all([r[0] for r in lines]==["1024","1025","1081"] for lines in carry.values() if lines)
print(json.dumps(dict(carry=carry,binary_sha256="4afdf63ea4dfb25510732c4a4a8527c23ed9fc374cfde5aa57e7409c019874da",batch=2,arms=list(order),runs=receipt,pairs=[dict(run=[i+1,j+1],arm=[order[i],order[j]],**compare(observed[i],observed[j])) for i,j in itertools.combinations(range(4),2)],scope="Host printed top 8 on forced replay. Not device greedy, not a throughput comparison against existing binary. Recurrent sample reads 1 KiB from strided positions and synchronizes the stream. It does not establish that unsampled state or KV agrees."),indent=2))
