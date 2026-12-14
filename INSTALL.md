# Installing UltimateMangaReader on a Kindle Paperwhite (5th gen and newer)

What it needs: a jailbroken Kindle (any recent jailbreak) and **KUAL**. UMR runs as a KUAL
extension, so it shows up in KUAL's own entry in the Kindle library.

1. Connect the Kindle over USB and copy the folder `extensions/umr/` from the release zip into the
   `extensions/` folder of the Kindle's user storage (so you end up with `extensions/umr/bin/...`).
2. Eject, open **KUAL** from the library and pick **1. UltimateMangaReader**.
3. The first start takes a few seconds longer: the app installs its sources. Then Browse has the
   sources and **Updates -> Update Manga Lists** downloads the catalogues.

Notes:

* The game/framework stays up (the app takes the panel over and hands it back on exit), so the
  Amazon UI is never stopped from the launcher side.
* Wi-Fi is used as the Kindle has it; no proxy is required. In networks that block some sources
  (indonesian ISPs block MangaDex/Comick/Mangakakalot), turn on **Settings -> Resolve blocked sites
  (DNS over HTTPS)** or set **Proxy**.
* The cache lives in `extensions/umr/bin/cache` (lists, covers, pages, settings). **Menu -> Storage**
  shows what it takes and frees it; page images are capped so the user storage doesn't fill up.
* To uninstall, delete `extensions/umr`.
