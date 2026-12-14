"""Installs the bundled sources the app's installed index is missing (or has older) into
bin/cache/sources, which is what the app actually runs."""
import os, shutil, sys

dest = sys.argv[1]
bundled = os.path.join(dest, "bin", "sources")
installed = os.path.join(dest, "bin", "cache", "sources")
bindex, iindex = os.path.join(bundled, "index.yaml"), os.path.join(installed, "index.yaml")
if not os.path.exists(bindex) or not os.path.exists(iindex):
    sys.exit(0)


def entries(path):
    """[(id, version, lines)] plus the lines before the first entry."""
    head, found, current = [], [], None
    for line in open(path, encoding="utf-8").read().split("\n"):
        if line.startswith("  - id:"):
            if current:
                found.append(current)
            current = [line]
        elif current is not None:
            current.append(line)
        else:
            head.append(line)
    if current:
        found.append(current)

    result = []
    for lines in found:
        name = lines[0].split(":", 1)[1].strip()
        version = None
        for line in lines:
            if line.strip().startswith("version:"):
                try:
                    version = float(line.split(":", 1)[1].strip())
                except ValueError:
                    pass
        result.append((name, version, [line for line in lines if line.strip()]))
    return head, result


def copy_files(lines, entry_id=""):
    # a library (common) has no files: list - the app defaults it to <id>.lua, so do the same here
    if not any("files:" in line for line in lines) and entry_id:
        lines = lines + ["    files: [%s.lua]" % entry_id]
    for line in lines:
        if "files:" in line:
            for name in (n.strip() for n in line.split(":", 1)[1].strip().strip("[]").split(",")):
                path = os.path.join(bundled, name)
                if name and os.path.exists(path):
                    shutil.copy2(path, os.path.join(installed, name))


head, bundled_entries = entries(bindex)
_, installed_entries = entries(iindex)
installed_by_id = {name: (version, lines) for name, version, lines in installed_entries}

merged, changed = [], []
for name, version, lines in installed_entries:
    newest = dict((n, v) for n, v, _ in bundled_entries).get(name)
    if newest is not None and version is not None and newest > version:
        continue  # replaced below, in the bundled order
    merged.append((name, lines))

for name, version, lines in bundled_entries:
    current = installed_by_id.get(name)
    if current is None:
        copy_files(lines, name)
        merged.append((name, lines))
        changed.append(name + " new")
    elif version is not None and current[0] is not None and version > current[0]:
        copy_files(lines, name)
        merged.append((name, lines))
        changed.append("%s %.1f" % (name, version))

if changed:
    out = list(head)
    for name, lines in merged:
        out.extend(lines)
    open(iindex, "w", encoding="utf-8").write("\n".join(out).rstrip("\n") + "\n")
    print("sources: %s" % ", ".join(changed))
