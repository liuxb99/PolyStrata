"""Build a fixed-length in-repo prose prompt using the installed Qwen4 tokenizer."""
import argparse
import hashlib
import sys
from pathlib import Path

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("tokenizer_dir", type=Path)
    parser.add_argument("source_text", type=Path)
    parser.add_argument("output_ids", type=Path)
    args = parser.parse_args()
    sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "terminal" / "tools"))
    from strata_tokenizer import Tokenizer
    tok = Tokenizer.from_dir(args.tokenizer_dir)
    prefix = "Summarize the document below and explain the tradeoffs. Use detailed examples.\n\n"
    content = args.source_text.read_text(encoding="utf-8")
    suffix = "\n\nAnswer in prose:\n"
    pre = tok.encode(prefix, parse_special=False)
    payload = tok.encode(content, parse_special=False)
    post = tok.encode(suffix, parse_special=False)
    capacity = 1024 - len(pre) - len(post)
    if not 0 < capacity <= len(payload):
        raise ValueError("Source must supply enough tokens without padding or repetition")
    ids = pre + payload[:capacity] + post
    serialized = ",".join(map(str, ids)).encode("ascii")
    with args.output_ids.open("xb") as stream:
        stream.write(serialized)
    print(f"tokens={len(ids)} distinct={len(set(ids))} sha256={hashlib.sha256(serialized).hexdigest()}")

if __name__ == "__main__":
    main()
