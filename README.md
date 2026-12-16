<p align="center">
  <img src="assets/umr-cover-600x900.png" alt="UltimateMangaReader for Kindle" width="220" />
</p>

<h1 align="center">UltimateMangaReader for Kindle</h1>

<p align="center">
  A native Qt 6 E-Ink manga reader for jailbroken Kindles — ported from
  <a href="https://github.com/Rain92/UltimateMangaReader"><strong>Rain92/UltimateMangaReader</strong></a>
  with a Mihon-inspired E-Ink UI, multi-source Lua scrapers, and native Kindle frontlight &amp; warmth controls.
</p>

---

## Credits & Upstream

This project is a Kindle port of **[UltimateMangaReader](https://github.com/Rain92/UltimateMangaReader)** by [Rain92](https://github.com/Rain92), originally created for Kobo e-readers.

> **AI-Assisted Development:** This Kindle port was created using AI (**Antigravity + DeepSeek Harness**).

- **Upstream App:** [Rain92/UltimateMangaReader](https://github.com/Rain92/UltimateMangaReader) (GPL / upstream license applies to `umr/` and `patches/`)
- **Display & Refresh Backend:** [NiLuJe/FBInk](https://github.com/NiLuJe/FBInk)
- **Toolchain:** [koreader/koxtoolchain](https://github.com/koreader/koxtoolchain) (`arm-kindlehf`)
- **Launcher & Power Management Patterns:** Inspired by [KOReader](https://github.com/koreader/koreader)
- **UI/UX Inspiration:** [Mihon](https://github.com/mihonapp/mihon) adapted for 300 DPI monochrome E-Ink

---

## Screenshots

<p align="center">
  <img src="assets/screenshots/library-grid.jpg" alt="Library 3-Column Cover Grid" width="240" />
  &nbsp;
  <img src="assets/screenshots/browse-sources.png" alt="Language-Grouped Source Picker" width="240" />
  &nbsp;
  <img src="assets/screenshots/reader-hud.jpg" alt="Reader HUD with Frontlight & Panel Controls" width="240" />
</p>

---

## Sources

The app's 19 sources (per-source definitions + Lua) live in `umr/sources` and are published to [`sources/`](sources/) with `tools/sync-sources.sh`. The app checks the `sources/` of this repository on open (default source repository), so after pushing a new source the installs update themselves. `More → Sources` shows the installed sources, their catalog dates and a Test of the base URL.

## Features

- **Mihon-Inspired E-Ink UI:** Clean 4-tab navigation (**Library**, **Browse**, **Updates**, **More**) tuned for 300 DPI grayscale displays (`2.0x` DPR scaling while manga pages render at full native resolution).
- **Library Cover Grid:** 3-column 2:3 cover grid with unread count badges, Filter (`All` / `Unread` / `Updated`), Sort (`Recent` / `Title` / `Unread`), and automatic cover downloading (including WebP support).
- **17 Bundled Sources (EN & ID):** Language-grouped **Source Picker** (`All` / `EN` / `ID`), pinned favorites (`★`), cached title counts, cross-source catalog search, and 1-tap single-source or batch catalog updates.
- **Native Kindle Reader Experience:**
  - **Frontlight & Warmth:** Kindle-style `0–24` brightness (gamma 2.2 perceptual curve) and warmth mixing across white/amber LEDs (`fp9966`, `fp9967`, `max77696`, `lm3697`).
  - **E-Ink Refresh Control:** Fast `A2` mode when dragging/panning, configurable full-refresh cadence (`2 / 4 / 8 / 16` pages), dithering toggle, and gamma/contrast adjustment.
  - **Offline Reading & Storage Manager:** Download chapters for offline reading, inspect cache usage, and free space from **More → Storage**.
- **Built-in Censorship / Block Bypass:** Optional **DNS over HTTPS (DoH)** and **HTTP/SOCKS Proxy** settings for networks/ISPs that block manga sites.
- **Kindle Home Library Tile + KUAL Menu:** Launch directly from your Kindle Library as a book tile (with custom cover) or via KUAL.

---

## Supported Devices & Requirements

| Requirement | Details |
| --- | --- |
| **Jailbreak** | Required (e.g. WinterBreak / LanguageBreak / WatchThis). |
| **Firmware / ABI** | **Kindle firmware `5.16.3` or newer (`armhf` / hard-float)**. Older soft-float (`armel`, firmware `≤ 5.16.2`) devices are **not** compatible with the prebuilt `armhf` binary. |
| **Tested On** | **Kindle Paperwhite 2021** (11th Gen / PW5, MT8110, 300 DPI, firmware `5.19.x`). **Not yet tested on other Kindle models** — other `armhf` Kindles on firmware `5.16.3+` (e.g. PW6 / 12th Gen, PW4 on 5.16.3+, Basic 11th Gen, Oasis 3, Scribe) may work, but are untested. |
| **Launcher** | **KUAL** (recommended) and/or **Scriptlet support** (for the Kindle Home Library tile). |

---

## Installation Guide (Prebuilt Release)

> **Release package:** Download `UltimateMangaReader-kindle.zip` from [Releases](https://github.com/yudilee/UltimateMangaReader-Kindle/releases) (or use `dist/UltimateMangaReader-kindle.zip`).

1. **Connect your Kindle to your computer via USB.**
2. **Extract `UltimateMangaReader-kindle.zip`** and copy **both** folders (`extensions/` and `documents/`) into the **root** of your Kindle's USB storage (`/mnt/us/` — the folder that already contains `documents/` and `extensions/`). Merge when asked.
   You should end up with:
   ```text
   Kindle/
   ├── documents/
   │   ├── umr.sh                  # Kindle Home Library tile (scriptlet)
   │   └── umr.sh.sdr/icon.jpeg    # Cover art for the Library tile
   └── extensions/
       └── umr/
           ├── bin/UltimateMangaReader
           ├── bin/run-umr.sh
           ├── bin/sources/        # 17 bundled Lua/YAML sources
           ├── certs/cacert.pem    # TLS CA bundle
           ├── fonts/
           ├── lib/
           ├── plugins/            # Qt plugins + libkindle.so (FBInk QPA)
           ├── qt/                 # Bundled Qt 6.12.1 runtime
           ├── config.xml
           ├── icon.png
           └── menu.json           # KUAL menu entries
   ```
3. **Safely eject** your Kindle and **restart it once** (`Settings → Device Options → Restart`) so the Kindle indexes the new Library tile.
4. **Launch UMR:**
   - Tap **Ultimate Manga Reader** in your Kindle Library, **or**
   - Open **KUAL → `1. UltimateMangaReader`**.

### First-Time Setup on Kindle

1. Connect to Wi-Fi.
2. Go to **Updates → Update Manga Lists** (or tap `↻` in **Browse** for a single source).
3. Use the quick-select pills (`Missing`, `EN`, `ID`, or `All`) to download catalogs for the sources you want.
4. *(Optional — for blocked networks / Indonesian ISPs)* Go to **More → Settings** and enable **Resolve blocked sites (DNS over HTTPS)**, or configure a **Proxy**.

### Updating & Uninstalling

- **Updating:** Extract the new zip over your Kindle root. Your favorites, reading progress, downloaded chapters, and settings live in `extensions/umr/bin/cache/` and are preserved.
- **Uninstalling:** Delete `extensions/umr/` and `documents/umr.sh*` from your Kindle over USB.

---

## Repository Layout

| Path | Description |
| --- | --- |
| `patches/` | All app-side port changes, Mihon E-Ink UI redesign, WebP/DoH/Proxy, and multi-source language picker as ordered patches against upstream [`Rain92/UltimateMangaReader`](https://github.com/Rain92/UltimateMangaReader) |
| `qpa-kindle/` | Custom Qt 6 platform plugin (`kindle` QPA over FBInk, touch `EVIOCGRAB`, A2/GC16 refresh hooks) |
| `server-files/` | Kindle launcher (`run-umr.sh`), KUAL `menu.json` / `config.xml`, and Library tile scriptlet |
| `assets/` | Monochrome E-Ink UMR cover/logo artwork (`832×1248` and `600×900` grayscale) |
| `deploy-umr.sh` | Deploys a fresh build directly onto a mounted Kindle (`/media/.../Kindle/extensions/umr`) |
| `make-release.sh` | Packages a clean, cache-free `dist/UltimateMangaReader-kindle.zip` from a deployed Kindle |
| `fjclear/` | Minimal FBInk GC16 panel-wipe helper used on exit |
| `painttest/` | Minimal Qt paint & touch diagnostic app for testing the QPA plugin |
| `probe/` | Hardware & touch-calibration probes |
| `PROGRESS.md` | Detailed porting log, hardware findings, and engineering notes |

> `umr/` (the upstream clone) and `qpa-kindle/FBInk/` are not tracked directly in this repo; all app modifications live in `patches/`.

---

## Building from Source

Everything is cross-compiled with the [koxtoolchain](https://github.com/koreader/koxtoolchain) `arm-kindlehf` toolchain (GCC 14, glibc 2.18) and a cross-compiled Qt 6.12.1 under `~/kindle`:

```text
~/kindle/x-tools/arm-kindlehf-linux-gnueabihf   # toolchain + sysroot (libjpeg-turbo, libpng, libwebp, OpenSSL, etc.)
~/kindle/qt-bin/qt-6.12.1-kindle                # Qt 6.12.1 target build for arm-kindlehf
~/kindle/qt-bin/qt-6.12.1-host                  # Qt 6.12.1 host tools (qmake6, moc, rcc, uic)
~/kindle/qpa-kindle                             # QPA plugin build tree (with FBInk cloned inside)
```

### 1. Build UltimateMangaReader

Clone upstream [Rain92/UltimateMangaReader](https://github.com/Rain92/UltimateMangaReader) into `umr/`, apply `patches/*.patch`, and build:

```bash
git clone --recursive https://github.com/Rain92/UltimateMangaReader.git umr
cd umr
git am ../patches/*.patch
mkdir -p build/Kindle && cd build/Kindle
~/kindle/qt-bin/qt-6.12.1-host/bin/qmake6 ../../UltimateMangaReader.pro \
    -qtconf ~/kindle/qt-bin/qt-6.12.1-kindle/bin/target_qt.conf \
    CONFIG+=kindle CONFIG+=release
make -j$(nproc)
```

### 2. Build the Qt Kindle Platform Plugin (`libkindle.so`)

Clone [NiLuJe/FBInk](https://github.com/NiLuJe/FBInk) into `~/kindle/qpa-kindle/FBInk`, copy `qpa-kindle/` there, and build:

```bash
cd ~/kindle/qpa-kindle
~/kindle/qt-bin/qt-6.12.1-host/bin/qmake6 kindleplatformplugin.pro \
    -qtconf ~/kindle/qt-bin/qt-6.12.1-kindle/bin/target_qt.conf \
    CONFIG+=release
make -j$(nproc)
```

> FBInk must be built with `KINDLE=true IMAGE=1 DRAWING=1 INPUT=1` (a minimal FBInk build omits `fbink_print_raw_data`).

### 3. Deploy & Package

```bash
# Deploy directly to a mounted Kindle
./deploy-umr.sh

# Build a clean shareable zip (strips personal cache and logs)
./make-release.sh
```

---

## Architecture Notes

- **Framework-Kept Default Mode:** Modelled on KOReader's Kindle launcher. The Amazon framework stays running so Wi-Fi, DHCP, and TLS stay intact; the launcher pauses `pillow` (the top status bar), suspends `volumd` so plugging USB doesn't kick into mass storage mid-read, grabs exclusive touch input via `EVIOCGRAB`, and cleanly restores the Kindle UI on exit.
- **Display Scaling:** Launched with `QT_QPA_PLATFORM=kindle:debug:logicaldpitarget=150`, giving an exact `2.0x` device pixel ratio on 300 DPI Kindles (`618×824` logical UI canvas) while manga pages render at native `1236×1648`.
- **Logs & Diagnostics:** Launcher logs are written to `/mnt/us/extensions/umr/umr.log` (rotated to `umr.log.1` on each launch). Set `UMR_PROFILE=1` for timing logs or run KUAL entry `3. Paint test (diagnostic)` to verify display and touch coordinates.
