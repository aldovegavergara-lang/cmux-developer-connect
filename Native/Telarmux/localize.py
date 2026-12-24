import json,sys,re
from pathlib import Path
rows=[r.split("|") for r in Path("strings.tsv").read_text().splitlines()]
assert len(set(row[0] for row in rows))==len(rows)
assert all(len(row)==10 and all(row) for row in rows)
keys={row[0] for row in rows[1:]}
used=set(re.findall(r'\bL\("([^"]+)"\)',"\n".join(p.read_text() for p in Path(".").glob("*.swift"))))
assert used<=keys,used-keys
for i,lang in enumerate(rows[0][1:],1):
    path=Path(sys.argv[1])/(lang+".lproj")
    path.mkdir(exist_ok=True)
    (path/"Localizable.strings").write_text("".join(f'{json.dumps(r[0])} = {json.dumps(r[i],ensure_ascii=False)};\n' for r in rows[1:]))
print(len(keys),"keys ×",len(rows[0])-1,"locales")
