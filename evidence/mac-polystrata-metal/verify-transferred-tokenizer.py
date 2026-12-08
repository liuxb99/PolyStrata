#!/usr/bin/env python3
"""Verify the isolated Taildrop tokenizer bundle before any Metal model load."""
import hashlib
import json
import re
import sys
import tempfile
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "terminal/tools"))
from strata_tokenizer import Tokenizer

FILES = {"chat_template.jinja", "merges.txt", "tokenizer.json",
         "token_type.json", "vocab.json"}
TESTS = {"english": "Estimate the peak memory and explain the result.\n",
         "traditional_chinese": "請用繁體中文說明快取與顯示記憶體。\n",
         "cpp": "std::vector<int> xs{1, 2, 3};\n"}

def main(archive, sha_file):
    digest = Path(sha_file).read_text("ascii").strip()
    with Path(archive).open("rb") as f:
        if not re.fullmatch(r"[0-9a-f]{64}", digest) or hashlib.file_digest(f, "sha256").hexdigest() != digest:
            raise ValueError("Source tokenizer SHA mismatch")
    rows = {}
    with tempfile.TemporaryDirectory() as temp, zipfile.ZipFile(archive) as z:
        items = z.infolist()
        if len(items) != len(FILES) or {x.filename for x in items} != FILES:
            raise ValueError("Unexpected tokenizer filenames")
        if not 0 < sum(x.file_size for x in items) <= 16_000_000:
            raise ValueError("Unexpected uncompressed size")
        for name in FILES:
            (Path(temp) / name).write_bytes(z.read(name))
        tok = Tokenizer.from_dir(Path(temp))
        for case, source in TESTS.items():
            ids = tok.encode(source, parse_special=False)
            if not ids or tok.decode(ids, errors="strict") != source:
                raise ValueError(f"Tokenizer roundtrip mismatch: {case}")
            rows[case] = len(ids)
    print(json.dumps({"zip_sha256": digest, "exact_roundtrip_tokens": rows}, indent=2))

if __name__ == "__main__":
    main(*sys.argv[1:])
