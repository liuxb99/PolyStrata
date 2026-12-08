"""Generate two authentic fixed-length prompts with the exact deployed tokenizer."""
import argparse
import sys
from pathlib import Path
BASE=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(BASE/'terminal/tools'))
from strata_tokenizer import Tokenizer

def main():
    p=argparse.ArgumentParser()
    p.add_argument('tokenizer',type=Path)
    p.add_argument('output',type=Path)
    a=p.parse_args()
    t=Tokenizer.from_dir(a.tokenizer)
    cases=[
        ('zh128',128,'請用繁體中文說明文件中的快取策略、限制及注意事項。務必區分正式支援和實驗功能。\n\n',
         BASE/'README.md','\n請先給出結論，再列出依據：\n'),
        ('code1024',1024,'Review the following C++ implementation. Explain ownership, error paths, and one realistic test case; avoid inventing APIs.\n\n',
         BASE/'engine/src/core/expert_cache.cpp','\nReview:\n'),
    ]
    a.output.mkdir(exist_ok=False)
    for tag,n,header,source,tail in cases:
        e=lambda s:t.encode(s,parse_special=False)
        h,b,q=e(header),e(source.read_text(encoding='utf-8')),e(tail)
        ids=h+b[:n-len(h)-len(q)]+q
        assert len(ids)==n
        (a.output/f'{tag}.ids').write_text(','.join(map(str,ids)),encoding='ascii')
if __name__=='__main__': main()
