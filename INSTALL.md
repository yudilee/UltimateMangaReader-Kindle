# UltimateMangaReader for the Kindle Paperwhite (5th gen and newer)

A manga reader ported to the Kindle, with 18 sources, offline downloads and a layout made for e-ink
(4 tabs, cover grid, Miho-style reader). Indonesian and English sources are both included.

## What you need

* a **jailbroken** Kindle,
* **KUAL** (Kindle Unified Application Launcher) for the menu entry - optional, the library tile
  works without it, but KUAL is the easiest way to see what is installed.

## Installing

1. Connect the Kindle over USB.
2. Copy **both** folders from this zip into the root of the Kindle's user storage
   (the folder that already contains `extensions/` and `documents/`), so you end up with:
   ```
   extensions/umr/bin/UltimateMangaReader      the app, its Qt, plugins, fonts, certs and sources
   documents/umr.sh + umr.sh.sdr/              the "Ultimate Manga Reader" book in your library
   ```
3. Eject, then **restart the Kindle once** so it indexes the new tile.
4. Tap **Ultimate Manga Reader** in your library (or KUAL -> *1. UltimateMangaReader*).

First start needs no network: the 18 sources are bundled. Go to **Updates -> Update Manga Lists**
and pick **Missing** (or a language pill) to download the catalogues - that is the only step that
uses Wi-Fi besides reading.

## Reading

* **Browse**: `Source [LANG] v` opens the picker (All / EN / ID, pinned sources, cached counts);
  `All` searches every downloaded catalogue at once; `↻` updates just the current source.
* **Library**: favourites and the download list, with a cover grid.
* **Updates**: per-source update with progress.
* **More**: settings, storage, source manager, proxy, DoH.

## Notes

* The Amazon UI keeps running (it is never stopped from the launcher side); on exit the reader hands
  the panel back.
* In networks that block some sources (some Indonesian ISPs block MangaDex/Comick/Mangakakalot),
  enable **Settings -> Resolve blocked sites (DNS over HTTPS)** or set a **Proxy**.
* Cache lives in `extensions/umr/bin/cache` (lists, covers, pages, settings). **Menu -> Storage**
  shows the breakdown, frees space, and page images are capped so storage does not fill up.
* To uninstall: delete `extensions/umr` and `documents/umr.sh*`.
