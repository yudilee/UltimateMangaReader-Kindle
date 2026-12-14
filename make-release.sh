#!/bin/sh
# Packages the deployed Kindle bundle for other users: unzip it into /mnt/us (the folder that holds
# extensions/) and it is installed - the app, its Qt, the sources and the launcher, without the cache
# of the device it was taken from.
set -eu
ROOT=$(cd "$(dirname "$0")" && pwd)
SRC=${SRC:-/media/yudi/Kindle}
OUT=${OUT:-$ROOT/dist/UltimateMangaReader-kindle.zip}

[ -d "$SRC/extensions/umr" ] || { echo "$SRC/extensions/umr not found - is the Kindle mounted?" >&2; exit 1; }
command -v zip >/dev/null 2>&1 || { echo "zip is not installed" >&2; exit 1; }

mkdir -p "$(dirname "$OUT")"
rm -f "$OUT"
cd "$SRC"
zip -r -q "$OUT" extensions/umr \
    -x 'extensions/umr/bin/cache/*' 'extensions/umr/bin/screensavers/*' 'extensions/umr/umr.log*' \
       'extensions/umr/bin/dump*'
printf 'release: %s (%s)\n' "$OUT" "$(du -h "$OUT" | cut -f1)"
