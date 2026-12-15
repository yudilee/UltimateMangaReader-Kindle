#!/bin/sh
# Packages the deployed Kindle bundle for other users: unzip it into /mnt/us (the folder that holds
# extensions/) and it is installed - the app, its Qt, the sources, the launcher and the library tile,
# without the cache of the device it was taken from.
set -eu
ROOT=$(cd "$(dirname "$0")" && pwd)
SRC=${SRC:-/media/yudi/Kindle}
OUT=${OUT:-$ROOT/dist/UltimateMangaReader-kindle.zip}

[ -d "$SRC/extensions/umr" ] || { echo "$SRC/extensions/umr not found - is the Kindle mounted?" >&2; exit 1; }
command -v zip >/dev/null 2>&1 || { echo "zip is not installed" >&2; exit 1; }

stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT

mkdir -p "$stage/extensions" "$stage/documents"
cp -a "$SRC/extensions/umr" "$stage/extensions/umr"
rm -rf "$stage/extensions/umr/bin/cache" "$stage/extensions/umr/bin/screensavers"
rm -f "$stage/extensions/umr/umr.log"* "$stage/extensions/umr/bin/dump"*
rm -f "$stage/extensions/umr/bin/sources/.git"

# FAT32 has no symlinks so deploy-umr.sh keeps both SONAME copies (libFoo.so.6) and full-version
# copies (libFoo.so.6.12.1). ld.so only loads the SONAME, so drop the unused full-version duplicates
# when the matching SONAME exists (cuts the release zip roughly in half: ~45 MB -> ~24 MB).
for dir in "$stage/extensions/umr/qt/lib" "$stage/extensions/umr/lib"; do
    [ -d "$dir" ] || continue
    for full in "$dir"/*.so.*.*; do
        [ -f "$full" ] || continue
        soname=$(echo "$full" | sed -E 's/(\.so\.[0-9]+)\..*$/\1/')
        if [ "$full" != "$soname" ] && [ -f "$soname" ]; then
            rm -f "$full"
        fi
    done
done

# the library tile: the Kindle shows these as a book that runs the app
if [ -f "$SRC/documents/umr.sh" ]; then
    cp "$SRC/documents/umr.sh" "$stage/documents/umr.sh"
    mkdir -p "$stage/documents/umr.sh.sdr"
    cp "$SRC/documents/umr.sh.sdr/icon.jpeg" "$stage/documents/umr.sh.sdr/icon.jpeg" 2>/dev/null || true
fi

cp "$ROOT/INSTALL.md" "$stage/README.md"
cp "$ROOT/CHANGELOG.md" "$stage/CHANGELOG.md"

mkdir -p "$(dirname "$OUT")"
rm -f "$OUT"
(cd "$stage" && zip -r -q "$OUT" extensions documents README.md CHANGELOG.md)
printf 'release: %s (%s, %s files)\n' "$OUT" "$(du -h "$OUT" | cut -f1)" "$(unzip -l "$OUT" | tail -1 | awk '{print $2}')"
