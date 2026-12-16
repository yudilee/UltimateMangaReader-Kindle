# UltimateMangaReader for Kindle — Changelog

A port of [UltimateMangaReader](https://github.com/Rain92/UltimateMangaReader) to the Kindle
Paperwhite 5 (and newer, armhf, firmware 5.19.x), built for e-ink: 4-tab layout, cover grid,
Mihon-style source picker, 19 sources, offline downloads and storage management.

The device is a jailbroken Kindle and the app runs as a KUAL extension with a library tile; the
Amazon UI stays up (its status bar is only stopped while the reader has the panel).

---

## Highlights

* **Kindle Paperwhite 5 port** — Qt 6.12 cross build, own platform plugin (hwtcon e-ink refresh
  modes, touch, power key), 300 dpi typography (logical 618×824 at 2.0×).
* **Mihon-style UI** — 4 tabs (Library / Browse / Updates / More), cover grid, manga info with
  chapter list (read marks, download marks), reader HUD, progress footer, gamma and flash cadence.
* **19 sources** — 13 English, 6 Indonesian, with language tags, a source picker (All/EN/ID,
  pinned, cached counts), single-source refresh and a "Missing" update mode.
* **Works on blocked networks** — DNS over HTTPS (on by default) writes the sources' hosts into
  `/etc/hosts`; optional HTTP/SOCKS5 proxy.
* **Kindle integration** — library tile with cover, KUAL menu with icon, sleep screen with the
  cover of the manga being read, two-finger screenshot, sane sleep/suspend handling.
* **Reading** — Guided View panels (RTL/LTR), auto-split spreads, Crisp Ink auto-contrast, Continue
  Reading banner, Local `.cbz`/`.zip`/folder source, Wi-Fi saver.
* **Storage** — cache breakdown per manga, clear cache, page-image cap, free-space reserve.

---

## 1. Kindle port (patch 0001)

* Cross-toolchain build for armhf (`arm-kindlehf-linux-gnueabihf`), Qt 6.12.1.
* Qt platform plugin: framebuffer + e-ink waveforms (GC16 flashing, REAGL/GC16 partials, A2 while
  dragging), touch via `/dev/input`, power key as `Qt::Key_PowerDown`, frontlight via sysfs,
  battery/charging via `lipc`.
* Launcher modelled on KOReader's `koreader.sh`: framework stays up (network, powerd, lipc keep
  working), status bar (pillow) disabled while the reader runs, RAM-heavy jobs toggled off, USB mass
  storage stopped while reading, panel restored on exit.

## 2. UI (patches 0002, 0003, 0013)

* 4-tab navigation, library cover grid with pagination, manga info page, chapter list with read and
  downloaded marks, reader HUD.
* Typography scaled for 300 dpi (`logicaldpitarget=150` → 2.0× on the PW5).
* Browse: source picker (`Source [LANG] ▾`) with **All / EN / ID** pills, pinned sources, cached
  counts, pin stars and the **All** (search every downloaded catalogue) and **↻** (update only the
  current source) buttons.
* Updates: quick-select pills (None / Missing / EN / ID / All), per-source language tag and count,
  grouped source lists; the dialog scrolls and never pushes its buttons off screen.
* Settings: sources grouped by language, gamma slider, reader footer, proxy, DoH.

## 3. Reader (patches 0004, 0005, 0008)

* Back button, frontlight scale fix, virtual keyboard, updater dialog, cover box.
* WebP decoding, full-screen refresh, page gamma LUT, progress/footer, refresh button.
* Sleep: `standbyWhenIdle` optional; power key handled by the app.

## 4. Covers (patch 0007, later refinements)

* Invalid covers (HTML error pages, interrupted transfers) are detected and removed; downloads are
  atomic (`cover.jpg.new` → `cover.jpg`), a failing refresh never replaces a working cover.
* Plain-HTTP cover hosts are retried over HTTPS.
* Signed cover URLs (MangaDex `?token=…`) refresh the manga info once.
* Sites that serve a resized cover (`-350x500`) get the **original** tried too when the cover is
  under 600 px, and such covers are retried after a day instead of a week. The library grid, info
  page and screensaver all use the same cover file.

## 5. Sources

Bundled sources (`umr/sources/`, installed to `bin/cache/sources/`):

| Source | Language | Notes |
|---|---|---|
| Mangakakalot | en | |
| MangaTown | en | |
| MangaHere | en | |
| MangaDex | en | |
| Comick | en | |
| MangaPlus | en | |
| MangaKatana | en | pages in `var thzq = [...]` |
| Keikomik | id | sitemap-based list |
| MG Komik | id | |
| Ngomik | id | mangathemesia theme |
| Manhua Plus | en | madara theme, archive HTML |
| Aqua Manga | en | madara theme |
| Akaza Scans | en | mangathemesia theme |
| Arena Scans | en | mangathemesia theme |
| Komik Station | id | mangathemesia theme |
| Aster Scans | en | mangathemesia theme |
| BacaKomik | id | komikindo theme |
| KomikIndoID | id | komikindo theme |
| Manga District | en | madara-like, /series/ path |

* Every source carries a `language:` tag (`common.lua` schema extended), so the UI can filter and
  group them; index versions are independent per source.
* Fixed a whole class of parser bugs: the chapter parsers now read only the real chapter rows (no
  fallback to the whole page), keep only manga URLs in the list (the archives also link chapters and
  pagination — no more double/triple entries), store **relative** list/chapter URLs (the app prepends
  `baseUrl`), trim whitespace in `src`, and pick the reader div that actually holds images.
* Only sources that are `SAFE` or `MIXED` in Mihon's repo were added (no NSFW).
* Diagnostics and a raw-HTML dump helper (`bin/dump.txt`) for writing scrapers without a browser.

## 6. Network (patches 0010, 0011, 0016)

* **DNS over HTTPS**: resolves every enabled source's host and its declared CDN hosts via
  `https://cloudflare-dns.com/dns-query` and writes them into `/etc/hosts` (marked blocks; cleared
  when turned off). **On by default** — needed on ISPs that block the sources.
* HTTP/SOCKS5 **proxy** setting.
* The "update source repository" no longer removes bundled-only sources.

## 7. Storage (patch 0009)

* Storage dialog: breakdown (lists, covers, pages, other), per-manga cache list with image counts
  and sizes, delete per manga, clear categories with confirmation.
* Constants: 40 MB minimum free, 150 MB warn, 80 MB for lists, 150 MB image cache; the least
  recently read mangas lose their pages first.

## 8. Kindle integration (patches 0012, 0014, 0018, 0019, +)

* **Library tile**: `documents/umr.sh` — a scriptlet (`# Name:`, `# Icon: data:image/jpeg;base64,…`,
  `# DontUseFBInk`) that the Kindle shows as a book with the generated UMR cover and runs the reader
  when tapped; plus `umr.sh.sdr/icon.jpeg`. KUAL gets the same cover as its icon.
* **Screensaver**: cover of the manga being read → most recently read favorite → UMR's own cover →
  the user's `screensavers/` folder. Rendered at the physical resolution (1236×1648) and centred.
* **Sleep**: `preventScreenSaver 1` while reading, released on exit — the framework no longer
  sleeps the device behind the app (which used to flash the Amazon UI, then black).
* **Screenshots**: the Kindle's two-finger opposite-corners gesture is recognised by the platform
  plugin and saved to `/mnt/us/screenshots/umr-<date>-<time>.png`; the same is available from
  **More → Screenshot**.
* More/burger open the menu in the same place; Library grid is 3 columns from the first open.

## 9. Packaging

* `make-release.sh` → `dist/UltimateMangaReader-kindle.zip` (≈28 MB): `extensions/umr` without the
  device cache, `documents/umr.sh` + cover, `README.md`. Copy both folders to the Kindle's root,
  restart once, tap the tile.
* `INSTALL.md` with the install steps, reading tips, blocked-source workaround and storage notes.
* `patches/` holds the incremental patches of the port (32 so far); `PROGRESS.md` is the working log.


## 10. Reading and library upgrades (patch 0020)

* **Guided View (panels)** — automatic panel detection on the page (X-Y cut, white and dark gutters,
  wide spreads), stepped panel by panel in **RTL** or **LTR** order; the reader bottom bar has a
  `Panels: Off → RTL → LTR` toggle. A page with a single panel advances directly.
* **Auto-split spreads** — pages wider than `height × 1.2` are split into halves in reading order.
* **Crisp Ink (auto-contrast)** — 2%–98% histogram stretch into the cached gamma LUT, so it costs
  nothing per paint; optional in Settings.
* **Continue Reading** — a 1-tap banner at the top of the Library (`▶ Continue: <title> · Ch. X/Y`),
  opens the reader at the last page. The Library toolbar also has **↻ Check** (check favorites for
  new chapters).
* **Wi-Fi Saver** — optional: when a chapter is fully downloaded, turning Wi-Fi off while reading and
  reconnecting when you leave the reader.
* **Local source** — drop `.cbz` / `.zip` / image folders into `/mnt/us/manga/` and read them from
  **Browse → Local** (covers, chapters, Guided View, screensaver).
* **Multi-Kindle launcher** — the launcher probes the backlight node and picks the DPI target from
  the framebuffer width (PW5 150, 145, 120), so the same bundle works on more Kindles.
* **Slimmer release zip** — drops the unused full-version `.so` duplicates and `.git`, roughly
  halving the download at the time (~45 MB → ~24 MB; ~28 MB with the later sources and features). `common.nextData(html)` for Next.js sources.


## 11. Downloads, Wi-Fi, display and reading preferences (patches 0021–0023)

* **Source updates on open (0021)** — the repository check that already ran at startup now applies
  the changes without asking (`autoUpdateSources`, default on; a checkbox in Settings); bundled
  sources are still merged into the installed set at every launch.
* **Library grid (0022)** — the 3-column grid is computed on show, so the first open matches the
  later ones.
* **Download dialog (0023)** — no clipped text: shorter labels, wrapping, a 88 %-wide auto-height
  dialog.
* **Download eviction** — the 150 MB page-image eviction that used to run during a batch download (and
  delete chapters that were being downloaded) is gone; downloads stop at a **100 MB free-space
  floor** and old pages are only evicted at startup when the device is actually low on space.
* **Offline Wi-Fi prompt** — `Off / Ask / Auto`: asking once per reading session when a fully
  downloaded chapter (or a Local `.cbz`) is opened with Wi-Fi on, with *Turn Off Wi-Fi*, *Always
  Auto* and *Keep On*; Wi-Fi comes back when leaving the reader.
* **Per-chapter cleaner** — **Clear DL** in the Manga Info page lists the downloaded chapters with
  *Clear Read*, *Delete Checked* and *Clear All*.
* **Quick Display & Light popup** — a **☀** button in the header (from Library, Browse, Updates,
  Manga Info): Brightness 0–24, Warmth 0–24, Contrast/Gamma −10..+10 and Crisp Ink, live and in sync
  with the reader.
* **Reading preferences** — a **Read** sheet in the reader bottom bar: **RTL (Manga) / LTR (Comic)**
  (also sets tap/swipe direction), **Fit Screen / Full Width (Paged) / Webtoon (Smart Paged)**,
  Guided View, auto-split spreads and Crisp Ink. The webtoon mode scales the strip to the full width
  and cuts it at the nearest clean horizontal gutter within the bottom 22 % of each screen (10 %
  overlap when there is none), so panels are stepped by tap on e-ink.
* **README** gained three screenshots (library grid, source picker, reader HUD).


## 12. Reader fixes, library search, favorite check on open (patch 0024)

* **Reader layout fixes** — the webtoon/full-width screenful is computed from the page area (the image
  widget), not the whole reader widget, so it is right while the bars are showing; the last slice of
  a long strip no longer steps back above the previous cut; the layout pills are disabled while
  Guided View is on (it decides the regions itself).
* **Library search** — a title search field in the Library toolbar (clear button, the app's keyboard)
  that works together with the All/Unread/Updated filter and the sort, and updates the pagination.
* **Favorites checked on open** — once per session, when the app connects (or a few seconds after the
  start when it is already online), the favorites are checked for new chapters; a checkbox in
  Settings turns it off (`checkFavoritesOnOpen`, default on).
* **Cache size on the More button** — the Storage entry shows the cache size in MB; the dialog has
  the breakdown.


## 13. Offline downloads, backup/restore and Sources overview (patches 0025–0026)

* **Downloaded chapters kept** — the downloader marks the chapters it was asked for (`<chapter>_offline`
  next to the pages); the startup eviction now skips a manga that has one, so the pages that get
  evicted are the read cache, not the chapters downloaded to be read offline. Clear DL still lists
  and deletes them by prefix.
* **Backup data / Restore data** — in Settings: `settings.dat`, `favorites.dat`, `frontlight.dat`,
  `cacheversion` and each manga's `mangainfo.dat` + `progress.dat` are copied to `/mnt/us/umr-backup`
  (visible over USB) and can be put back (with a confirmation, then restart the app).
* **Sources overview** — More → **Sources** lists the installed sources with language, on/off state,
  the list's size and date (or “no list yet”) and base URL, and **Test** sends a request to the
  selected source's base URL, reporting the HTTP status or the error.


## 14. The sources repository is this project (patch 0027)

`autoUpdateSources` now checks **`https://raw.githubusercontent.com/yudilee/UltimateMangaReader-Kindle/main/sources/`**
by default: the sources/ of this repository, which `tools/sync-sources.sh` copies out of the
`umr/sources` submodule before a push. The added sources (and any new ones) therefore arrive over the
internet on the next open — no redeploy needed. A source added to `umr/sources/index.yaml` and
published that way is installed on the next check.


## 15. Bookmarks (patch 0028)

* **★ in the reader bottom bar** marks/unmarks the page you are on (the state follows page turns); the
  bookmarks are kept per manga, next to its progress.
* **Marks on the manga info header** opens the list (chapter — page). *Open* jumps to that chapter
  and page, *Delete* removes the selected one. Titles are resolved through the chapter URL, so they
  stay correct after the chapter list changes.


## 16. Footer clock refresh, quick download ranges (patch 0029)

* The reader footer (clock, battery) now refreshes every 30 s while it is on screen, not only on a
  page turn.
* The download dialog gained **Next 5** / **Next 10** buttons: they set the end chapter to the start
  + 5/10, for a quick "download the next few unread chapters". (The app already flows into the next
  chapter at the end of one, and returns to the info page after the last.)


## 17. Per-manga overrides, read marks, center tap, download pause (patch 0030)

* **Per-manga reading direction and layout** — the Read sheet in the reader now stores the direction
  (RTL/LTR) and the page layout (Fit Screen / Full Width / Webtoon) **for that manga** (in its
  `mangainfo.dat`); the Settings dialog remains the default for manga that have none. Taps and swipes
  follow the effective direction, and older `mangainfo.dat` files still load.
* **Fix: the reader's ★ did nothing** in the 0028 build — the reader had not been told which manga it
  was showing (`currentMangaChanged`), so the bookmark button had no target. The reader now receives
  the manga, which also loads its overrides.
* **Read marks** — a **Read** button on the manga info header opens a checked list of the chapters
  (newest first): tick what has been read and Apply. The reading state is a single run, so the last
  ticked chapter becomes the reading position (chapter 1 is the lowest).
* **Tap center** — Settings → *Tap center*: *Open menu* (default), *Next page*, *Previous page*. The
  side zones still turn pages, the top/bottom bands still open the menu.
* **Pause/Resume downloads** — a Pause button in the Download Status dialog: running image downloads
  finish, the rest wait; Resume continues from where it stopped. Retry failed as before.


## 18. Release v0.4.0-kindle (patch 0032)

* **Backup/Restore includes `bookmarks.dat`** (the bookmarks were added after the backup feature, so
  they were missing from the backup/restore lists).
* CHANGELOG: current zip size (~28 MB), the number of patches, and one list of the removed sources
  (no more duplicates). Released as **v0.4.0-kindle** on GitHub with
  `dist/UltimateMangaReader-kindle.zip`.


## 19. Chapter list sort & filter (patch 0033)

* The manga page's chapter header has a **Sort & Filter** button opening a sheet:
  **Sort** = *Newest first* (default) / *Oldest first*; **Show** = *All* / *Downloaded* / *Unread*.
  The list rebuilds on every tap; the header shows the active state (`12 of 120 Chapters · Newest
  first · Downloaded`), the pagination counts the shown rows, and an empty filter shows a hint row.
* The chapter rows now carry their chapter index, so opening a chapter is right under any sort or
  filter.
* The chapter actions (Marks, Read, Sort & Filter) are pill buttons with the same popup-sheet style
  as the reader's Read sheet.


## 20. Side drawer menu & 1-tap chapter controls (patch 0034)

* **Burger menu (`☰`) redesigned as a full-height E-Ink side drawer** (`68%` width, crisp 2 px
  border, `Menu` header + `✕` close, grouped left-aligned rows with **Display & Light** at the top,
  and a distinct bottom **Exit UMR** button).
* **1-tap Chapter Sort & Filter pills** right on the manga page's chapter header: **`↓ Newest` /
  `↑ Oldest`** flips descending/ascending in one tap, and **`All` / `Downloaded` / `Unread`**
  cycles the filter (highlighted black when active).
* **Fixes:** empty filter results now show `0 / N Chapters` instead of `1`, chapter filter resets
  to `All` when switching to another manga, and `Downloaded` also matches `<hash>_offline` markers.

---

## Known limitations

* **Removed** because they don't work here: **MangaRead.org** (503 from Cloudflare), **Komik AV**
  (chapter list is a JS payload; it is a Qwik app), **Sekte Komik** (Cloudflare challenge).
  **Komiknesia / Komiku / MangaFire** were evaluated and skipped too: AJAX/scripted readers or a
  Nuxt app.
* Amazon removed Kindlets (`.azw2`) in 5.16.2, so a third-party app cannot be a library tile of
  its own — the scriptlet tile is the route that works.
