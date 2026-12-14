"""Installs the bundled sources the app's installed index is missing (or has older) into
bin/cache/sources, which is what the app actually runs. The index has two sections - libraries
(common.lua, the shared validation and helpers) and sources - and they must be written back as such:
an index with everything under libraries loads no source at all."""
import os, shutil, sys

dest = sys.argv[1]
bundled = os.path.join(dest, "bin", "sources")
installed = os.path.join(dest, "bin", "cache", "sources")
bindex, iindex = os.path.join(bundled, "index.yaml"), os.path.join(installed, "index.yaml")
if not os.path.exists(bindex) or not os.path.exists(iindex):
    sys.exit(0)

SECTIONS = ("libraries", "sources")


def read_index(path):
    """(head lines, {section: [(id, version, lines)]}) - entries keep their own indented lines."""
    head, sections, section = [], {name: [] for name in SECTIONS}, None
    for line in open(path, encoding="utf-8").read().split("\n"):
        stripped = line.rstrip()
        if stripped == "libraries:" or stripped == "sources:":
            section = stripped[:-1]
            continue
        if line.startswith("  - id:") and section:
            sections[section].append([line])
            continue
        if section:
            if sections[section] and line.strip():
                sections[section][-1].append(line)
            continue
        head.append(line)

    result = {}
    for name in SECTIONS:
        entries = []
        for lines in sections[name]:
            entry_id = lines[0].split(":", 1)[1].strip()
            version = None
            for line in lines:
                if line.strip().startswith("version:"):
                    try:
                        version = float(line.split(":", 1)[1].strip())
                    except ValueError:
                        pass
            entries.append((entry_id, version, lines))
        result[name] = entries
    return head, result


def copy_files(lines, entry_id):
    """Copy an entry's files. A library has no files: list - the app defaults it to <id>.lua."""
    if not any("files:" in line for line in lines):
        lines = lines + ["    files: [%s.lua]" % entry_id]
    for line in lines:
        if "files:" in line:
            for name in (n.strip() for n in line.split(":", 1)[1].strip().strip("[]").split(",")):
                path = os.path.join(bundled, name)
                if name and os.path.exists(path):
                    shutil.copy2(path, os.path.join(installed, name))


head, bundled_entries = read_index(bindex)
_, installed_entries = read_index(iindex)

merged, changed = {}, []
for section in SECTIONS:
    by_id = {entry_id: (version, lines) for entry_id, version, lines in installed_entries[section]}
    output = []
    # keep the installed ones the bundled set does not have (or has older), in their order
    for entry_id, version, lines in installed_entries[section]:
        newest = dict((i, v) for i, v, _ in bundled_entries[section]).get(entry_id)
        if newest is not None and version is not None and newest > version:
            continue
        output.append((entry_id, lines))
    # add the new ones and upgrade the old ones, in the bundled order
    for entry_id, version, lines in bundled_entries[section]:
        current = by_id.get(entry_id)
        if current is None:
            copy_files(lines, entry_id)
            output.append((entry_id, lines))
            changed.append(entry_id + " new")
        elif version is not None and current[0] is not None and version > current[0]:
            copy_files(lines, entry_id)
            output.append((entry_id, lines))
            changed.append("%s %.1f" % (entry_id, version))
    merged[section] = output

# an index whose sections were lost loads nothing: repair it from the bundled one. A library entry
# never has a name: line - one that does is a source that ended up under libraries.
def looks_like_source(entry_id, lines):
    """A library carries only <id>.lua: a name: line or any other file means a source landed there."""
    if any(line.strip().startswith("name:") for line in lines):
        return True
    files = [line.split(":", 1)[1] for line in lines if "files:" in line]
    if not files:
        return False
    for name in (n.strip().strip("[]") for n in files[0].split(",")):
        if name and not name.endswith(".lua"):
            return True
    return False


broken = (not merged["sources"]
          or not any(i == "common" for i, _ in merged["libraries"])
          or any(looks_like_source(entry_id, lines) for entry_id, lines in merged["libraries"]))
if broken:
    merged = {name: [(i, l) for i, _, l in bundled_entries[name]] for name in SECTIONS}
    changed = []
    for section in SECTIONS:
        for entry_id, _, lines in bundled_entries[section]:
            copy_files(lines, entry_id)
    changed.append("repaired")

if changed:
    out = list(head)
    for section in SECTIONS:
        out.append("%s:" % section)
        for _, lines in merged[section]:
            out.extend(lines)
    text = "\n".join(out).rstrip("\n") + "\n"
    if "sources:" not in text or "\n  - id: common" not in text:
        sys.exit("refusing to write a broken index")
    open(iindex, "w", encoding="utf-8").write(text)
    print("sources: %s" % ", ".join(changed))
