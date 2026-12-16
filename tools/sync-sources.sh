#!/bin/sh
# Publishes the sources of the app (the submodule umr/sources) into this repository's sources/,
# from where the app updates them: the default repository is
# https://raw.githubusercontent.com/yudilee/UltimateMangaReader-Kindle/main/sources/
# Run it before a push whenever the sources changed, then commit sources/.
set -e
root=$(cd "$(dirname "$0")/.." && pwd)
src="$root/umr/sources"
dst="$root/sources"
if [ ! -d "$src" ]; then
    echo "no $src" >&2
    exit 1
fi
rm -rf "$dst"
mkdir -p "$dst"
(cd "$src" && git ls-files -z | while IFS= read -r -d '' f; do cp -- "$f" "$dst/$f"; done)
echo "published $(ls "$dst" | wc -l) files into $dst"
