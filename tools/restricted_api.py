import re, sys
from pathlib import Path
out = {}
for f in sorted(Path(sys.argv[1]).glob("*.lua")):
    t = f.read_text(errors="replace")
    ns = re.search(r'^\tNamespace = "([\w.]+)"', t, re.M)
    ns = ns.group(1) if ns else None
    fx = re.search(r'^\tFunctions =\n\t\{(.*?)^\t\},', t, re.M | re.S)
    if not fx: continue
    for block in re.split(r'\n\t\t\{\n', fx.group(1)):
        m = re.search(r'^\t\t\tName = "(\w+)",\n\t\t\tType = "Function"', block, re.M)
        if not m: continue
        flags = [k for k in ("HasRestrictions", "IsProtectedFunction") if re.search(rf'^\t\t\t{k} = true', block, re.M)]
        if flags:
            name = f"{ns}.{m.group(1)}" if ns else m.group(1)
            out[name] = (flags, f.name)
for n in sorted(out):
    print(f"{n}\t{','.join(out[n][0])}\t{out[n][1]}")
