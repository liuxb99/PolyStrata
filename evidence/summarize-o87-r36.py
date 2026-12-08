"""Audit O87 R36 raw measurements and emit a host-independent summary."""
import argparse
import hashlib
import json
import re
import statistics
from pathlib import Path

EXPECTED = {
    "r34": "1d9ffde4c113e2ec30b541d41c30010774c3f49d3ddd47b3327404aec84a40a7",
    "r35": "879b9ff7ffc580c88966c46ec60ecad4d9866111e40e081f41cada082269f38f",
}

def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def receipt(root, arm, iteration):
    base = f"{arm}-{iteration}"
    info = json.loads((root / f"{base}.json").read_text(encoding="ascii"))
    stdout = root / f"{base}.stdout.txt"
    text = stdout.read_text(encoding="ascii")
    token_lines = re.findall(r"^\d+(?:,\d+)+$", text, re.M)
    if len(token_lines) != 1 or len(token_lines[0].split(",")) != 256:
        raise ValueError(f"{base}: invalid stdout IDs")
    stderr = (root / f"{base}.stderr.txt").read_text(encoding="ascii")
    record = re.search(
        r"prompt 1024 tokens ([.0-9]+) tok/s, generated 256 tokens ([.0-9]+) tok/s \(length\)"
        r"; experts from VRAM ([.0-9]+)%, CPU experts ([.0-9]+) ms/token, router wait ([.0-9]+) ms/token"
        r"[^\n]*?(\d+) of (\d+) guessed tokens right", stderr,
    )
    if (not record or "host=q4_0" not in stderr or "4096 MiB of RAM for" not in stderr
            or info["binary_sha256"] != EXPECTED[arm] or info["stdout_sha256"] != digest(stdout)
            or info["resident"] != 256 or info["context"] != 4352 or info["generated"] != 256
            or info["prefill_tps"] != float(record[1]) or info["decode_tps"] != float(record[2])
            or info["draft_accept"] != int(record[6]) or info["draft_attempt"] != int(record[7])):
        raise ValueError(f"{base}: Q4, token, timing, or digest mismatch")
    return dict(info, generated_ids_sha256=hashlib.sha256(token_lines[0].encode("ascii")).hexdigest(),
                runtime_log_sha256=digest(root / f"{base}.stderr.txt"), experts_from_vram_pct=float(record[3]),
                cpu_experts_ms_token=float(record[4]), router_wait_ms_token=float(record[5]))

def main():
    cli = argparse.ArgumentParser()
    cli.add_argument("directory", type=Path)
    cli.add_argument("--r28-sha", help="Verified detached MSVC rebuild SHA-256")
    cli.add_argument("--repeats", type=int, choices=(1, 3), default=3)
    args = cli.parse_args()
    root = args.directory
    if args.r28_sha:
        if not re.fullmatch(r"[0-9a-f]{64}", args.r28_sha):
            cli.error("--r28-sha is not a SHA-256 digest")
        del EXPECTED["r34"]
        EXPECTED["r28"] = args.r28_sha
    prompt = root / "prompt-1024.ids"
    ids = prompt.read_text(encoding="ascii").split(",")
    if len(ids) != 1024:
        raise ValueError("Invalid prompt length")
    rows = [receipt(root, arm, i) for arm in EXPECTED for i in range(1, args.repeats + 1)]
    medians = {
        arm: {key: statistics.median(r[key] for r in rows if r["arm"] == arm)
              for key in ("decode_tps", "prefill_tps", "wall_s", "cpu_experts_ms_token", "router_wait_ms_token")}
        for arm in EXPECTED
    }
    def ids_for(arm, iteration):
        with (root / f"{arm}-{iteration}.stdout.txt").open(encoding="ascii") as stream:
            return next(line.strip().split(",") for line in stream
                        if re.fullmatch(r"\d+(?:,\d+)+", line.strip()))

    def prefix(x, y):
        return next((i for i,(a,b) in enumerate(zip(x,y)) if a!=b), len(x))

    arms = list(EXPECTED)
    within = {a: len({r["generated_ids_sha256"] for r in rows if r["arm"] == a}) for a in arms}
    paired_prefix = [prefix(ids_for(arms[0],i),ids_for(arms[1],i))
                     for i in range(1,args.repeats+1)]
    print(json.dumps({
        "prompt_sha256": digest(prompt), "prompt_unique_token_ids": len(set(ids)),
        "repeats_per_arm": args.repeats, "cpu_expert_budget_mib": 4096, "mtp_window": 4,
        "identical_generated_ids": len({r["generated_ids_sha256"] for r in rows}) == 1,
        "median": medians, "runs": rows, "unique_continuations_per_arm": within,
        "paired_shared_prefix_tokens": paired_prefix,
    }, indent=2, sort_keys=True))

if __name__ == "__main__":
    main()
