"""Check the eight completed O87 R41 native-Q4 runs without claiming forced parity."""
import json, math, re, statistics, sys
from pathlib import Path

def summarize(rows):
    cases = {r["case"]: r for r in rows}
    expected = {f"{kind}-{mode}-{i}" for kind in ("natural", "fixed")
                for mode in ("on", "off") for i in (1, 2)}
    if len(rows) != 8 or set(cases) != expected:
        raise ValueError("Expected exactly eight unique completed cases")
    for tag,r in cases.items():
        if not re.fullmatch(r"[a-f0-9]{64}", r["generated_hash"]):
            raise ValueError("Missing generated token SHA-256")
        if not all(math.isfinite(r[x]) and r[x] > 0 for x in ("decode_tps","prefill_tps","elapsed_s")):
            raise ValueError("Invalid measurements")
        if not 0 <= r["draft_accept"] <= r["draft_attempt"]:
            raise ValueError("Invalid draft counters")
        if "-off-" in tag and (r["draft_attempt"] or r["draft_accept"]):
            raise ValueError("Disabled MTP still reported draft activity")
    fixed = [r for k,r in cases.items() if k.startswith("fixed-")]
    natural = {m:[cases[f"natural-{m}-{i}"] for i in (1,2)] for m in ("on","off")}
    natural_hashes = {m:sorted({x["generated_hash"] for x in v}) for m,v in natural.items()}
    medians = {kind: {m:statistics.median(cases[f"{kind}-{m}-{i}"]["decode_tps"] for i in (1,2))
                      for m in ("on","off")} for kind in ("natural","fixed")}
    return {"median_decode_tok_s":medians,
            "fixed_replay_ids_match":all(r["fixed_ids_match"] for r in fixed) and
                                      len({r["generated_hash"] for r in fixed})==1,
            "natural_repeatable":{m:len(v)==1 for m,v in natural_hashes.items()},
            "natural_mtp_on_off_ids_match":len(set(natural_hashes["on"]+natural_hashes["off"]))==1,
            "logit_parity":"NOT_TESTED",
            "warning":"Forced IDs check replay only; never use those hashes to claim logit parity."}

if __name__=="__main__":
    print(json.dumps(summarize(json.loads(Path(sys.argv[1]).read_text(encoding="utf-8-sig"))),indent=2))
