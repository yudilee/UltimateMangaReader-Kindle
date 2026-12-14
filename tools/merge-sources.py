import os, shutil, sys

dest = sys.argv[1]
bundled = os.path.join(dest, "bin", "sources")
installed = os.path.join(dest, "bin", "cache", "sources")
bindex, iindex = os.path.join(bundled, "index.yaml"), os.path.join(installed, "index.yaml")
if not os.path.exists(bindex) or not os.path.exists(iindex):
    sys.exit(0)

def blocks(path):
    """{id: block}, a block being the lines of one '  - id:' entry."""
    lines = open(path, encoding="utf-8").read().split("\n")
    out, current, name = {}, [], None
    for line in lines:
        if line.startswith("  - id:"):
            if name:
                out[name] = current
            name = line.split(":", 1)[1].strip()
            current = [line]
        elif name is not None:
            current.append(line)
    if name:
        out[name] = current
    return out

binstalled = blocks(iindex)
added = []
for sid, block in blocks(bindex).items():
    if sid in binstalled:
        continue
    # the files of the entry, then its block, so the app finds both
    for line in block:
        if "files:" in line:
            names = line.split(":", 1)[1].strip().strip("[]").split(",")
            for name in (n.strip() for n in names if n.strip()):
                source = os.path.join(bundled, name)
                if os.path.exists(source):
                    shutil.copy2(source, os.path.join(installed, name))
    with open(iindex, "a", encoding="utf-8") as f:
        f.write("\n" + "\n".join(block).rstrip("\n") + "\n")
    added.append(sid)

if added:
    print("sources: installed %s" % ", ".join(added))
