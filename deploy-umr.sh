#!/bin/sh
# Deploy UltimateMangaReader + the kindle QPA plugin + a trimmed Qt to the Kindle userstore.
# Run as the desktop user with the Kindle mounted at /media/yudi/Kindle.
set -eu

# The repository this script lives in; the toolchain, Qt and the platform plugin are in ~/kindle.
ROOT=$(cd "$(dirname "$0")" && pwd)
DEST=${DEST:-/media/yudi/Kindle/extensions/umr}
MNT=$(dirname "$(dirname "$DEST")")
QT=${QT:-$HOME/kindle/qt-bin/qt-6.12.1-kindle}
PLUGIN=${PLUGIN:-$HOME/kindle/qpa-kindle/build/plugins/platforms/libkindle.so}
APP=${APP:-$ROOT/umr/build/Kindle/UltimateMangaReader}
SRC=$ROOT/umr/sources
SYSROOT=${SYSROOT:-$HOME/kindle/x-tools/arm-kindlehf-linux-gnueabihf/arm-kindlehf-linux-gnueabihf/sysroot}
TCLIB=${TCLIB:-$(dirname "$SYSROOT")/lib}

die() { echo "deploy: $*" >&2; exit 1; }

# Without the userstore mounted, the copy below would fill this host's filesystem with the bundle
# (and the rm -rf would hit a local directory).
if ! mountpoint -q "$MNT" 2>/dev/null && ! grep -qsF " $MNT " /proc/mounts; then
    die "$MNT is not mounted, connect the Kindle first"
fi
for f in "$APP" "$PLUGIN" "$SRC/index.yaml"; do
    [ -e "$f" ] || die "missing $f (build it / init the sources submodule first)"
done

# The plugin sources are vendored in qpa-kindle/ (the build tree is ~/kindle/qpa-kindle). A copy that
# differs means a change was built but not committed here, which makes the repository lie.
if [ -d "$ROOT/qpa-kindle/src" ] && [ -d "$HOME/kindle/qpa-kindle/src" ]; then
    diff -rq "$ROOT/qpa-kindle/src" "$HOME/kindle/qpa-kindle/src" > /dev/null 2>&1 ||
        echo "deploy: warning: qpa-kindle/src differs from ~/kindle/qpa-kindle/src, update the copy" >&2
fi

# Only what this script owns is replaced. bin/cache (the installed sources, the manga lists, the
# downloaded pages) and bin/screensavers are the app's data: a plain rm -rf of the bundle threw them
# away on every deploy.
rm -rf "$DEST/lib" "$DEST/qt" "$DEST/plugins" "$DEST/fonts" "$DEST/certs" "$DEST/bin/sources" \
       "$DEST/sources"
rm -f "$DEST/config.xml" "$DEST/menu.json"
mkdir -p "$DEST/bin"
rm -f "$DEST/bin/UltimateMangaReader" "$DEST/bin/painttest" "$DEST/bin/fjclear" \
      "$DEST/bin/run-umr.sh" "$DEST/bin/run-reader.sh" "$DEST/bin/run-painttest.sh" \
      "$DEST/bin/run-reader-stopui.sh" "$DEST/bin/run-reader-keepui.sh"
mkdir -p "$DEST/bin" "$DEST/lib" "$DEST/plugins/platforms" "$DEST/plugins/imageformats" \
         "$DEST/plugins/tls" "$DEST/plugins/iconengines" "$DEST/bin/sources" "$DEST/fonts" \
         "$DEST/qt/lib" "$DEST/qt/lib/fonts" "$DEST/qt/plugins" "$DEST/certs"

# --- Qt: only the shared objects and the plugins this app loads
for f in "$QT"/lib/libQt6*.so*; do
    cp -a "$f" "$DEST/qt/lib/" 2>/dev/null || true
done
cp -a "$QT"/lib/fonts/. "$DEST/qt/lib/fonts/" 2>/dev/null || true
[ -d "$QT/lib/ssl_certs" ] && cp -a "$QT/lib/ssl_certs" "$DEST/qt/lib/"
cp -a "$QT"/plugins/imageformats/*.so "$DEST/plugins/imageformats/" 2>/dev/null || true
cp -a "$QT"/plugins/tls/*.so "$DEST/plugins/tls/" 2>/dev/null || true
cp -a "$QT"/plugins/platforms/libqoffscreen.so "$DEST/plugins/platforms/" 2>/dev/null || true
mkdir -p "$DEST/plugins/iconengines"
cp -a "$QT"/plugins/iconengines/*.so "$DEST/plugins/iconengines/" 2>/dev/null || true

# --- our platform plugin
cp -a "$PLUGIN" "$DEST/plugins/platforms/libkindle.so"

# --- third party libs the app and Qt link against, taken from the toolchain sysroot
for so in libturbojpeg.so.0 libpng16.so.16 libwebp.so.7 libwebpdemux.so.2 libzstd.so.1 \
          libssl.so.3 libcrypto.so.3 libfreetype.so.6 libharfbuzz.so.0 libpcre2-8.so.0 \
          libpcre2-16.so.0 libz.so.1 libbz2.so.1.0 libbrotlidec.so.1 libbrotlicommon.so.1 \
          libharfbuzz.so; do
    find "$SYSROOT" -name "$so*" -type f 2>/dev/null | head -1 | while read -r p; do
        cp -L "$p" "$DEST/lib/" && echo "lib: $(basename "$p")"
    done
done
# the Kindle's own libstdc++ is far too old for GCC 14 objects
cp -L "$TCLIB"/libstdc++.so.6 "$DEST/lib/" 2>/dev/null || true
cp -L "$TCLIB"/libgcc_s.so.1 "$DEST/lib/" 2>/dev/null || true

# --- the app itself and its Lua sources
cp -a "$APP" "$DEST/bin/UltimateMangaReader"
chmod +x "$DEST/bin/UltimateMangaReader"
cp -a "$ROOT/painttest/build/painttest" "$DEST/bin/painttest"
chmod +x "$DEST/bin/painttest"
# run-umr.sh wipes the panel with it before handing the screen back to the Amazon UI; without the
# binary that step is skipped silently and the dead app's frame keeps swallowing taps.
[ -x "$ROOT/fjclear/fjclear" ] || die "missing $ROOT/fjclear/fjclear (build it first)"
cp -a "$ROOT/fjclear/fjclear" "$DEST/bin/fjclear"
chmod +x "$DEST/bin/fjclear"
# The app reads its bundled sources from <exe dir>/sources (CONF.sourcesDir), and installs the newer
# entries of that index into bin/cache/sources on start. They used to be copied to $DEST/sources, one
# level too high, so the app only ever ran the ones it downloaded from the repository.
mkdir -p "$DEST/bin/sources"
cp -a "$SRC"/. "$DEST/bin/sources/"

# bin/cache/sources is what the app actually runs. It installs the bundled entries itself on start,
# but an update from the sources repository replaces that index (upstream has none of the sources
# added here), which is how Keikomik vanished from the source list: merge the bundled entries the
# installed index is missing, so a deploy always leaves them installed.
if [ -f "$DEST/bin/cache/sources/index.yaml" ] && command -v python3 >/dev/null 2>&1; then
    python3 "$ROOT/tools/merge-sources.py" "$DEST"
fi

# --- CA bundle: Qt here ships no lib/ssl_certs, and UMR loads <dir>/cacert.pem itself
if [ -f /etc/ssl/certs/ca-certificates.crt ]; then
    cp /etc/ssl/certs/ca-certificates.crt "$DEST/certs/cacert.pem"
    echo "certs: $(wc -l < "$DEST/certs/cacert.pem") lines"
fi

# --- fonts: Qt needs at least one real font, the device ships none we can point at reliably
for f in /usr/share/fonts/truetype/dejavu/DejaVuSans.ttf \
         /usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf; do
    [ -f "$f" ] && cp -a "$f" "$DEST/fonts/"
done

cp "$ROOT/server-files/run-umr.sh" "$DEST/bin/run-umr.sh"
cp "$ROOT/server-files/run-reader.sh" "$DEST/bin/run-reader.sh"
cp "$ROOT/server-files/run-painttest.sh" "$DEST/bin/run-painttest.sh"
cp "$ROOT/server-files/run-reader-stopui.sh" "$DEST/bin/run-reader-stopui.sh"
chmod 755 "$DEST/bin/run-umr.sh" "$DEST/bin/run-reader.sh" "$DEST/bin/run-painttest.sh" "$DEST/bin/run-reader-stopui.sh"

# KUAL shows this next to the extension in its menu
# the generated cover, when there is one, is the icon in KUAL too
if [ -f "$ROOT/assets/umr-cover-600x900.png" ]; then
    cp "$ROOT/assets/umr-cover-600x900.png" "$DEST/icon.png"
elif [ -f "$ROOT/umr/images/icons/ultimatemangareader.png" ]; then
    cp "$ROOT/umr/images/icons/ultimatemangareader.png" "$DEST/icon.png"
fi

cat > "$DEST/menu.json" <<'EOF'
{
	"items": [
		{"name": "1. UltimateMangaReader", "priority": 1, "icon": "icon.png", "action": "bin/run-reader.sh"},
		{"name": "2. Reader (framework stopped)", "priority": 2, "icon": "icon.png", "action": "bin/run-reader-stopui.sh"},
		{"name": "3. Paint test (diagnostic)", "priority": 3, "action": "bin/run-painttest.sh"}
	]
}
EOF

cat > "$DEST/config.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<extension>
	<information>
		<name>UltimateMangaReader</name>
		<version>0.1-kindle</version>
		<author>Rain92 (port: hermes)</author>
		<id>umr</id>
	</information>
	<menus>
		<menu type="json" dynamic="true">menu.json</menu>
	</menus>
</extension>
EOF

# --- Library tile: a scriptlet in documents/ (the same kind kinamp and KindleForge use) that the
# Kindle shows as a book with our cover and runs when tapped.
DOCS=$(dirname "$(dirname "$DEST")")/documents
if [ -d "$DOCS" ] && [ -f "$ROOT/server-files/umr-tile.sh" ]; then
    cp "$ROOT/server-files/umr-tile.sh" "$DOCS/umr.sh"
    mkdir -p "$DOCS/umr.sh.sdr"
    cp "$ROOT/server-files/umr-tile.sdr/icon.jpeg" "$DOCS/umr.sh.sdr/icon.jpeg"
    cp "$ROOT/server-files/umr-tile.sdr/icon.png" "$DOCS/umr.sh.sdr/icon.png"
    chmod 755 "$DOCS/umr.sh"
    echo "tile:    $DOCS/umr.sh"
fi

# --- SONAME links: the link editor records e.g. libpng16.so.16, but the sysroot only has
# libpng16.so.16.59.0. Qt's own libs have the same problem, so rebuild every alias from the
# SONAME the library itself declares.
# <toolchain>/bin and <toolchain>/<triple>/sysroot are two levels apart
TCROOT=$(dirname "$(dirname "$SYSROOT")")
READELF=${READELF:-$TCROOT/bin/arm-kindlehf-linux-gnueabihf-readelf}
for dir in "$DEST/lib" "$DEST/qt/lib" "$DEST/plugins/platforms" "$DEST/plugins/imageformats" "$DEST/plugins/tls" "$DEST/plugins/iconengines"; do
    for f in "$dir"/*.so*; do
        [ -L "$f" ] && continue
        [ -f "$f" ] || continue
        soname=$($READELF -d "$f" 2>/dev/null | sed -n 's/.*SONAME.*\[\(.*\)\].*/\1/p' | head -1)
        # on vfat the symlink of the alias could not be copied, so e.g. libQt6Core.so.6 is missing and
        # the real file is copied in its place. Where symlinks do survive (a copy to another filesystem
        # while testing), the alias is already there.
        if [ -n "$soname" ] && [ "$soname" != "$(basename "$f")" ] && [ ! -e "$dir/$soname" ]; then
            cp -f "$f" "$dir/$soname"
        fi
    done
done

# --- everything the launcher needs: a missing one of these only shows up as a cryptic failure on
# the device (an app that cannot start, or a launcher step that silently does nothing)
for f in bin/UltimateMangaReader bin/fjclear bin/painttest bin/run-umr.sh bin/run-reader.sh \
         plugins/platforms/libkindle.so qt/lib/libQt6Core.so.6 qt/lib/libQt6Widgets.so.6 \
         certs/cacert.pem bin/sources/index.yaml menu.json config.xml; do
    [ -e "$DEST/$f" ] || die "$f did not end up in the bundle"
done
[ -n "$(ls -A "$DEST/fonts" 2>/dev/null)" ] || die "no font in $DEST/fonts, the UI would be empty"
# The executability of a file on vfat follows the mount's showexec/fmask options, so it cannot be
# checked from here (the host mount shows 0644, the device's mount runs it).
[ -s "$DEST/bin/UltimateMangaReader" ] || die "the app is empty"

sync
echo "app:    $($READELF -h "$DEST/bin/UltimateMangaReader" | sed -n 's/.*Machine: *//p')"
echo "plugin: $($READELF -h "$DEST/plugins/platforms/libkindle.so" 2>/dev/null | sed -n 's/.*Machine: *//p')"
echo "libs:   $(ls "$DEST/lib" "$DEST/qt/lib" | grep -c '\.so') shared objects"
du -sh "$DEST"
