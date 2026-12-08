"""Summarize overlapped CUDA work strictly inside the O87 Decode NVTX interval."""
import argparse
import collections
import json
import sqlite3
from pathlib import Path

def union(xs):
    spans = []
    for a, b in sorted(xs):
        if a >= b:
            continue
        if spans and a <= spans[-1][1]:
            spans[-1] = (spans[-1][0], max(b, spans[-1][1]))
        else:
            spans.append((a, b))
    return sum(b-a for a,b in spans)

def clipped(a, b, lo, hi):
    return max(a,lo), min(b,hi)

def main():
    p=argparse.ArgumentParser()
    p.add_argument("trace",type=Path)
    p.add_argument("--markers-only",action="store_true")
    a=p.parse_args()
    if not a.trace.is_file():
        raise FileNotFoundError(a.trace)
    with sqlite3.connect(a.trace.resolve().as_uri()+"?mode=ro",uri=True) as db:
        ranges={k:[(s,e) for s,e in db.execute(
            "select start,end from NVTX_EVENTS where text=? and end>start",(k,))]
            for k in ("poly.prefill","poly.decode")}
        if any(len(x)!=1 for x in ranges.values()):
            raise ValueError("Expected a single prompt and decode range")
        out={k+"_ns":r[0][1]-r[0][0] for k,r in ranges.items()}
        if a.markers_only:
            print(json.dumps(out,indent=2))
            return
        lo,hi=ranges["poly.decode"][0]
        totals=collections.defaultdict(lambda:[0,0])
        kernels=[]
        for s,e,n in db.execute("""select k.start,k.end,coalesce(t.value,'<unknown>')
          from CUPTI_ACTIVITY_KIND_KERNEL k left join StringIds t on k.shortName=t.id
          where k.end>? and k.start<?""",(lo,hi)):
            x,y=clipped(s,e,lo,hi)
            kernels.append((x,y)); totals[n][0]+=1; totals[n][1]+=y-x
        if not kernels:
            raise ValueError("No CUDA kernels overlapped Decode")
        transfers=collections.defaultdict(list)
        sizes=collections.defaultdict(int)
        try:
            table=db.execute("select id,name from ENUM_CUDA_MEMCPY_OPER").fetchall()
        except sqlite3.OperationalError:
            table=[]
        direction=dict(table)
        for s,e,k,n in db.execute("""select start,end,copyKind,bytes
            from CUPTI_ACTIVITY_KIND_MEMCPY where end>? and start<?""",(lo,hi)):
            d=direction.get(k,f"copy_kind_{k}")
            transfers[d].append(clipped(s,e,lo,hi))
            sizes[d]+=n   # complete bytes of events that intersect Decode
        copies=[span for spans in transfers.values() for span in spans]
        kernel_ns=union(kernels)
        copy_ns=union(copies)
        gpu_ns=union(kernels+copies)
        waits=[]
        for s,e,n in db.execute("""select r.start,r.end,coalesce(t.value,'')
          from CUPTI_ACTIVITY_KIND_RUNTIME r left join StringIds t on r.nameId=t.id
          where r.end>? and r.start<?""",(lo,hi)):
            if "Synchronize" in n:
                waits.append(clipped(s,e,lo,hi))
        out.update(
            kernel_union_ns=kernel_ns,copy_union_ns=copy_ns,gpu_kernel_or_copy_union_ns=gpu_ns,
            copy_overlap_with_kernels_ns=kernel_ns+copy_ns-gpu_ns,
            copy_not_overlapped_by_kernels_ns=gpu_ns-kernel_ns,
            no_traced_kernel_or_copy_ns=(hi-lo)-gpu_ns,
            cpu_cuda_sync_call_union_ns=union(waits),
            copy_directions={k:dict(event_count=len(v),event_bytes=sizes[k],interval_union_ns=union(v))
                             for k,v in sorted(transfers.items())},
            top_kernels=[dict(name=k,calls=v[0],sum_clipped_duration_ns=v[1])
                         for k,v in sorted(totals.items(),key=lambda r:-r[1][1])[:24]],
        )
        print(json.dumps(out,indent=2))

if __name__=="__main__":
    main()