# Ringkasan Progres Porting UltimateMangaReader: Kobo ke Kindle Paperwhite 5

*Status per 13 Desember 2026 - PT Hartono Raya Motor / riset perangkat pribadi*

## 1. Status Singkat

Aplikasi sudah berjalan di Kindle: antarmuka tampil, sentuh bekerja, jaringan dan TLS hidup, enam sumber manga (Lua/YAML) ikut terbawa dan indeks sumber berhasil diunduh dari perangkat. Belum siap dipakai harian karena dua hal: grid pustaka masih kosong sampai proses update sumber selesai, dan jalur launcher yang mematikan UI Amazon belum aman bila USBnet sedang aktif (pernah membuat perangkat wedge satu kali).

## 2. Target Dan Batasan

- Perangkat: Kindle Paperwhite 5 (2021), firmware 5.19.2, kernel 4.9.77-lab126, armv7, RAM efektif ~474 MB.
- Panel 1236x1648, framebuffer 8 bit per piksel, touch /dev/input/event1 (MT protocol B).
- Tanpa server, tanpa PC, tanpa Waydroid/Anbox (namespace dan binder tidak tersedia di kernel ini).
- Host build tanpa root: tanpa paket autoconf/automake/libtool, Qt6 distro tidak dipakai.

## 3. Yang Sudah Dibangun

- Toolchain: koxtoolchain rilis 2026.08, GCC 14.4.0 (NiLuJe), sysroot glibc 2.18.
- Qt 6.12.1 cross-build untuk Kindle (73 MB, 11 pustaka libQt6*.so.6), host memakai Qt desktop 6.12.1 yang sama.
- QPA plugin libkindle.so 1,5 MB di atas FBInk (IMAGE=1 DRAWING=1 INPUT=1), menggantikan plugin Kobo.
- Aplikasi UltimateMangaReader 2,3 MB, dibangun dari upstream commit 72690a0 (branch master).
- Bundle di /mnt/us/extensions/umr: qt/lib (SONAME berupa salinan nyata karena vfat tidak mendukung symlink), plugins/platforms, plugins/imageformats, plugins/tls, plugins/iconengines, certs/cacert.pem, fonts.
- Launcher run-umr.sh: deteksi job UI (lab126), hentikan UI, tahan frontlight, hidupkan wifid + default route, pulihkan UI lewat EXIT trap, dan bersihkan panel dengan fjclear sebelum UI kembali.
- Tiga entri KUAL: Reader (UI dimatikan), Reader (UI dibiarkan hidup), dan probe/paint test.

## 4. Yang Sudah Terbukti Di Perangkat

- Teks tampil tajam tanpa shear setelah stride gambar dipadatkan sebelum dikirim ke FBInk.
- Sentuh terkalibrasi: tap terdeteksi dari ABS_MT_TRACKING_ID = -1, bukan BTN_TOUCH.
- Jaringan: default route ada, TLS dengan CA bundle yang dikirim sendiri, uji tcp 1.1.1.1:443 = true, index.yaml sumber benar-benar terunduh dari raw.githubusercontent.com.
- Frontlight: max_brightness 2047, ditahan di 1023 selama aplikasi berjalan dan dipulihkan saat keluar.
- Baterai dibaca dari sysfs (/sys/class/power_supply/bd71827_bat/capacity) karena lipc mati bersama UI.
- Setiap jalur penutupan aplikasi (tombol Close, menu, timer, suspend) sudah diberi log tersendiri.

## 5. Masalah Yang Ditemukan Dan Perbaikannya

| Gejala | Sebab | Perbaikan |
| --- | --- | --- |
| Teks miring dan ghost panjang | QImage menambah padding bytesPerLine, FBInk menganggap stride padat | salin baris per baris ke buffer padat sebelum fbink_print_raw_data |
| Panel tampak mati | aplikasi menulis brightness 0 saat start | nilai 0 diperlakukan sebagai 'pertahankan level sistem' |
| Aplikasi tertutup sendiri sekitar 1 detik | batteryLevel() mengembalikan -1 setelah UI mati, timer close ikut jalan | baca sysfs dan laporkan nilai aman, bukan 0/-1 |
| WiFi mati setelah UI dihentikan | job wifid ikut mati, route hilang walau lease masih ada | start wifid lalu tambahkan default route sendiri |
| Dialog airplane mode berulang | properti wirelessEnable tidak bisa melawan airplane mode | pastikan wireless aktif di UI sebelum launch |
| Tombol Update membuka toko Kindle | frame aplikasi sudah mati tapi tetap tampil, tap masuk ke framework | fjclear -b (flash GC16) sebelum UI dikembalikan |
| Perangkat wedge saat aplikasi diluncurkan lewat USBnet | gadget dilepas saat lab126 dimatikan lalu dipasang lagi | jangan launch lewat jalur kabel; pakai mode UI-dibiarkan-hidup |
| SSH tanpa password ditolak terus | dropbear dipatch: path authorized_keys di-hardcode dan cek permission dimatikan | tulis kunci ke /mnt/us/usbnetlite/etc/dropbear/authorized_keys setelah MRPI selesai |

## 6. Yang Masih Terbuka

- Grid pustaka kosong: bergantung pada selesainya pembaruan indeks sumber (dialog Update).
- Jalur penutupan aplikasi belum dipastikan: perlu satu kali jalan untuk melihat log mana yang muncul.
- Mode UI-dibiarkan-hidup belum diuji; ini jalur aman yang harus dicoba lebih dulu.
- Refresh sebagian masih menumpuk pada area besar; perlu GC16 flashing untuk perubahan lebih dari separuh panel.

## 7. Keputusan Berikutnya

Rekomendasi: berhenti memelihara host Qt, pindahkan mesin sumber ke plugin KOReader. Alasannya terukur: yang mahal dan sudah teruji di KOReader adalah libmupdf (dekode CBZ/gambar), page cache kopt, widget/UIManager beserta gesture, dan launcher yang menangani lab126, radio, frontlight dan suspend. Mesin sumber UMR hanya memakai enam primitif (http.get, http.start, http.parallel, http.waitAny, html.text, json.decode) di 2.066 baris Lua, sehingga dapat dipindahkan tanpa menyentuh UI.

Rencana: plugin koreader/plugins/<nama>.koplugin yang mengambil alih layar penuh (daftar sumber - daftar seri - daftar chapter - buka halaman), halaman dikirim sebagai CBZ store-only atau langsung ke pembaca bawaan/Meguru. Pekerjaan: shim HTTP/HTML/JSON dan konversi YAML ke JSON saat build (satu malam), UI plugin (beberapa malam), penulis zip di Lua (~120 baris).

Port Qt tidak dibuang: tetap menjadi cadangan, dan seluruh pengetahuan FBInk/framebuffer tetap berguna bila kelak butuh host sendiri.

## 8. Cara Kerja Harian

- Shell tanpa password: ~/dev/kindle-umr/kindle-ssh.sh 'perintah' (kabel, fallback WiFi).
- Kirim berkas: kindle-ssh.sh -put <lokal> <tujuan> (memakai stream, karena dropbear tanpa sftp-server).
- Deploy bundle: ~/dev/kindle-umr/deploy-umr.sh saat userstore ter-mount.
- Log aplikasi: /mnt/us/extensions/umr/umr.log; log panel: extensions/umr/painttest.log.

## 9. Sesi 3 (14 Desember 2026): perbaikan dari pembacaan kode

Semua butir di bawah sudah diubah dan aplikasi sudah dibangun ulang
(`umr/build/Kindle/UltimateMangaReader`, 14 Des 09:12). Belum dijalankan di perangkat
(perangkat tidak terjangkau dari host saat itu).

| Perbaikan | Berkas | Cara memastikan |
| --- | --- | --- |
| `else` pada blok `kobo` dirantai menjadi `else:kindle`; build Kobo tidak lagi ikut mengompilasi backend desktop | `umr/UltimateMangaReader.pro` | `qmake ... CONFIG+=kobo` lalu grep SOURCES: hanya `device_kobo.cpp` |
| Launcher memakai `logicaldpitarget=108` (rasio 300/108 = 2,78, bukan 1) | `server-files/run-umr.sh` | entri *Paint test* mencatat `dpr:` = 2,78 |
| `powerKey()`/`sleepCoverKey()` mengembalikan kunci Qt (`Qt::Key_PowerDown`, `Qt::Key_PowerOff + 10000`), bukan kode evdev 116/0 | `umr/src/device_kindle.cpp` | log `[close] power key press`/`[close] source: power button timer expired` muncul saat tombol daya ditekan |
| `fjclear` ikut di-deploy; script berhenti bila userstore tidak ter-mount, membuat `qt/lib/fonts`, dan memeriksa isi bundle | `deploy-umr.sh` | jalankan tanpa Kindle: harus gagal dengan pesan "is not mounted" |
| Repository di root (`git init`, README, .gitignore) dan plugin di-vendor ke `qpa-kindle/`; perubahan aplikasi menjadi `patches/0001-kindle-paperwhite-5-port.patch` (branch `kindle-port`) | root repo | `git log`, `git status` bersih |

Tambahan untuk menjawab pertanyaan "jalur penutupan mana yang jalan": `MainWidget::closeEvent()`
mencetak backtrace bila `UMR_DEBUG_CLOSE=1`. Kalau log memuat `[exit] Close event on MainWidget`
tanpa satu pun baris `[close] source:`, penutupan datang dari Qt/plugin, bukan dari aplikasi.

Catatan yang masih terbuka: grid pustaka tetap kosong sampai pembaruan daftar manga dijalankan
(tidak ada pembaruan otomatis saat daftar kosong); penantian jaringan di launcher masih sampai
60 detik sebelum aplikasi dijalankan; cache gambar di `/mnt/us/extensions/umr/cache` belum
dibatasi.

## 10. Pemeriksaan perangkat (14 Des 2026)

Perangkat ter-mount, bundle diperiksa dan diperbarui: aplikasi 14 Des 09:12, plugin 14 Des
08:40 (build yang belum pernah jalan di perangkat), launcher dengan `logicaldpitarget=108` dan
penjaga USBnet. Cache (`bin/cache`: sumber terpasang, daftar manga, halaman) dan
`bin/screensavers` dipertahankan; `deploy-umr.sh` tidak lagi menghapus seluruh bundle. Bundle
sekarang 102 MB, sisa userstore 941 MB.

Dari `umr.log` (dua kali jalan: 09:52:50-10:32 dan 10:32:59-10:36:10):

- **Penutupan bukan spontan**: `[close] source: close button (or reader closeApp)` muncul tepat
  setelah satu tap dilepas di (987,1628) — area menu bawah pembaca. Baterai 100%
  (`bd71827_bat/capacity`), jaringan tersambung, `index.yaml` terunduh. Jadi "aplikasi tertutup
  sendiri" sudah tidak ada; yang lama (1 detik) memang penjaga baterai.
- Rasio piksel saat itu **1** (launcher lama tanpa `logicaldpitarget`), sehingga semua ukuran mm
  108 dpi tampil ~2,8x terlalu kecil. Bundle baru sudah memakai rasio 300/108 = 2,78.
- `kindle device: "Kindle" hardware: ""`: `/proc/cpuinfo` di perangkat ini tidak punya baris
  `Hardware`, jadi deteksi Bellatrix lewat cpuinfo gagal (nilai fallback kebetulan benar).
  Sebaiknya pakai id perangkat dari FBInk (`DEVICE_KINDLE_PW5`), bukan cpuinfo.
- 6 kegagalan refresh `MXCFB_SEND_UPDATE_MTK: Bad file descriptor` dalam 46 menit, selalu tepat
  setelah sentuhan, dan pulih pada refresh berikutnya. Perlu diamati di build plugin yang baru;
  kalau berulang, catat region + waveform di `doManualRefresh()` sebelum menyimpulkan apa pun.
- `bin/cache/mangalists` kosong: daftar manga belum pernah diunduh — itu sebabnya grid pustaka
  kosong. Isi lewat dialog *Update* sekali, atau seed dari host dengan harness
  (`HARNESS_LIST_SAVE=1`).
- Launcher: `lipc com.lab126.cmd wirelessEnable` gagal setelah `lab126` dihentikan (sudah
  diduga); `udhcpc` + route manual memulihkan jaringan dalam 13 detik, total dari stop UI ke
  aplikasi jalan ~30 detik.

## 11. Sesi 4 (14 Des, 09:48 berjalan): setelah dpr 2,78 aktif

Hasil jalan pertama dengan `logicaldpitarget=108` (09:48:26-09:49:35):

- **Ukuran UI benar**: region yang dicat 139x139 piksel untuk tombol 50x50 satuan logika
  (139/2,78 = 50), jadi rasio 300/108 memang aktif. Baris tombol Home/Favorites/Close ada di
  `navigationBar` di bawah; tap (1053,1579) → Close di kanan bawah, jadi penutupan itu wajar.
- **Masalah**: aplikasi baru menggambar setelah 8 tap. Sebelum itu tidak ada satu pun
  `Region:` (tidak ada refresh), dan launcher butuh 64 detik untuk revive jaringan karena
  pengecekan route menunggu sampai timeout padahal route sudah ada.
- Di tengah jalan muncul inisialisasi FBInk kedua (fjclear) **saat aplikasi masih hidup**,
  artinya `restore_ui` pernah jalan di tengah. Pemanggilnya belum pasti.
- `kindle device: "Kindle" hardware: ""`: `/proc/cpuinfo` dilaporkan berukuran 0, sehingga loop
  `atEnd()` tidak pernah membaca apa pun (sudah diperbaiki: `readAll()`).

Yang dipasang untuk satu kali jalan berikut (bundle 14 Des 10:06):

| Alat | Gunanya |
| --- | --- |
| `QT_MESSAGE_PATTERN` jam `hh:mm:ss.zzz` | setiap baris log punya waktu, jadi urutan tap/paint/refresh terbaca |
| `UMR_PROFILE=1` | lap waktu startup aplikasi + baris `GUI stall` bila thread GUI terblokir |
| plugin: `kobofb: initialized in pid … dpr …`, `[redraw] dirty … windows …`, `[redraw] refresh … wfm …`, `kobofb: refresh failed, region …` | membedakan "tidak ada yang dicat" dari "dicat tapi refresh gagal" |
| plugin: `kobofb: new window …` | ukuran window yang diminta vs layar |
| launcher: rotasi `umr.log` → `umr.log.1`, `--- lab126 before the app: …` | satu log per jalan; apakah UI Amazon hidup lagi sebelum aplikasi diambil alih |
| `fjclear: pid … clearing …` | memastikan siapa yang menghapus panel |
| revive jaringan dibatasi ~25 detik, cek route diulang setelah klien DHCP keluar | start tidak lagi tertahan 60 detik |

## 12. Sesi 5 (14 Des, 10:12 berjalan)

Jalan dengan instrumentasi (10:12:03-10:22:57):

- **Frame pertama sekarang langsung**: `[redraw] refresh QRect(0,0 1236x1648) … first frame true`
  pada 10:12:06,394, 2,3 detik setelah start (main widget 1,28 s + style 0,28 s + show 0,38 s).
  Tidak perlu tap. Rasio benar: window 1236x1648 native, layar 445x593 logika (dpr 2,78).
  Catatan: baris `kobofb: initialized … dpr 1` tercetak sebelum Qt menerapkan skala, jadi
  angka itu menyesatkan; dpr yang sebenarnya ada di baris `kobofb: new window … dpr`.
- **WiFi tidak pernah naik di jalan ini**: launcher berhenti di `wlan0 carrier 0`, `udhcpc`
  kena SIGTERM sebelum dapat lease, lalu aplikasi hanya bisa lewat lipc (matia bersama UI) →
  dialog "Couldn't connect to WiFi", retry dua kali gagal, lalu ditutup.
- `hist` tap sumber hanya memberi garis bawah: itu seleksi yang berhasil, tetapi daftar manga
  memang kosong (`bin/cache/mangalists` kosong) — perlu Update manga lists sekali.
- Setelah keluar, UI Amazon kembali dalam keadaan layar kosong berjam + ikon Kindle; satu tap
  membangunkan. Kemungkinan besar framework start dalam keadaan screensaver/standby.

Perbaikan yang dipasang (bundle 10:33):

| Perbaikan | Berkas |
| --- | --- |
| Radio dihidupkan oleh **aplikasi** (`enableWifi`): start job wifid/wifim/wifis, `ifconfig wlan0 up`, tunggu carrier sampai 20 s, `udhcpc` sampai 3 putaran, lalu route default dari /24. Retry di dialog sekarang benar-benar mengulang seluruh proses | `umr/src/device_kindle.cpp` |
| Launcher hanya melakukan bagian cepat: start job + interface + tunggu carrier 10 s + satu kali DHCP + route. Panel tidak lagi tertahan 60 detik sebelum aplikasi jalan | `server-files/run-umr.sh` |
| Log `dpr` dipindah ke pembuatan window (tempat Qt sudah menerapkan skala) | `qpa-kindle/src/*` |

## 13. Sesi 6 (14 Des): mengambil model launcher KOReader

KOReader (terpasang di `/mnt/us/koreader`) terbukti jalan baik di perangkat ini, dan launcher-nya
(`koreader.sh`, `libkohelper.sh`, `frontend/device/kindle/*`) memecahkan tepat masalah kita:

| Yang diambil dari KOReader | Untuk apa |
| --- | --- |
| Framework **dibiarkan hidup**; hanya panel yang diambil | WiFi (`com.lab126.cmd wirelessEnable`, `com.lab126.wifid`, DHCP), powerd dan lipc semuanya layanan framework — itu sebabnya mode "stop UI" selalu kehilangan jaringan |
| `lipc-set-prop com.lab126.pillow disableEnablePillow disable` | status bar/clock-lah yang berkala menggambar ulang di atas aplikasi; itu juga "layar kosong berjam" setelah keluar |
| `killall -STOP volumd` | kabel USB tidak boleh beralih ke mode USBMS saat aplikasi jalan (penyebab perangkat wedge lewat USBnet) |
| dump `/dev/fb0` sebelum, `cat` balik setelah | panel tidak menampilkan frame aplikasi yang sudah mati |
| `lipc-set-prop com.lab126.appmgrd start app://com.lab126.booklet.home` saat keluar | mengembalikan layar Home Amazon, bukan layar kosong |
| `trap "" TERM` sekitar `stop lab126` | **misteri fjclear di tengah jalan terjawab**: stop job framework mengirim SIGTERM ke proses yang dijalankan dari job itu (KUAL), sehingga trap EXIT kita jalan di tengah sesi |
| stop/start daftar service (stored, webreader, ... statusbar) | membebaskan RAM dan mencegah gambar ulang |

Bundle 10:39 sekarang: entri KUAL 1 = mode framework hidup (default, model KOReader), entri 2 =
mode lama "framework stopped", entri 3 = paint test. Belum diambil (kandidat berikutnya): frontlight
lewat `lipc com.lab126.powerd flIntensity` (KOReader menyinkronkan dengan powerd, kita menulis sysfs),
suspend lewat `lipc ... powerButton 1` (kita menulis `/sys/power/state` langsung), splash teks FBInk.

## 14. Sesi 7 (14 Des): bangun eksplisit saat keluar (model KOReader)

Keluar dari pembaca kadang meninggalkan layar kosong berjam + ikon Kindle: aplikasi memegang
perangkat sentuh selama berjalan, jadi framework tidak melihat input dan powerd bebas menidurkan
perangkat (screensaver/suspend). Launcher sekarang bangun secara eksplisit, memakai cara KOReader
(`frontend/device/kindle/powerd.lua`: `toggleSuspend` = `com.lab126.powerd powerButton 1`):

- `powerd_state()` membaca `lipc-get-prop com.lab126.powerd state`;
- bila keadaannya `screenSaver`/`suspended`/`readyToSuspend`, `wake_ui()` menekan tombol daya
  lewat lipc dan menunggu sampai tidak lagi tidur (maks 15 detik);
- lalu `appmgrd start app://com.lab126.booklet.home` mengembalikan layar Home.
- pada mode "framework stopped" launcher menunggu powerd menjawab (maks 10 detik) sebelum memutuskan,
  karena layanan lipc baru hidup setelah job UI di-start.

Log akan menunjukkan `--- powerd state: … - waking it` dan `--- powerd state after waking: …`.
Kandidat berikutnya (belum diubah): frontlight lewat `lipc … flIntensity`, dan `suspend()` lewat
`powerButton 1` alih-alih menulis `/sys/power/state` — dua-duanya agar powerd tetap sinkron.

## 15. Sesi 8 (14 Des): ghosting halaman + petunjuk kosong

Log 10:52-11:04 membuktikan mode framework-hidup berjalan: service (termasuk `statusbar`) dihentikan,
WiFi tidak disentuh (`wifid: 1`, `wlan0 up carrier 1`, route ada), keluar bersih, dan `powerd state:
active` saat `wake_ui` (jadi tidak perlu menekan tombol daya).

Daftar manga sudah ada untuk **MangaHere (5,1 MB), MangaTown (2,7 MB), MangaPlus (115 KB)**;
Mangakakalot/Comick belum, dan **MangaDex gagal**: `Couldn't parse manga list` berulang dengan
backoff (10:53:45-10:55:45) — kemungkinan API membalas error/rate limit, bukan masalah port.
Grid kosong untuk sumber tanpa daftar itulah yang membuat "klik sumber tidak terjadi apa-apa".

Perubahan:

- **Ghosting (plugin)**: update seukuran halaman dulu memakai REAGL (untuk teks) → residu abu di
  bawah gambar. Sekarang: area > 1/8 layar memakai GC16 (grayscale penuh) tanpa flash, dan setiap
  update ke-4 dari jenis itu memakai GC16 flashing (konvensi e-reader) sehingga bayangan lama
  dibersihkan berkala. Setelah drag (A2/DU) satu kali flash layar penuh membersihkan sisanya.
- **UI**: grid kosong menampilkan "No mangas yet - use the menu: Update Manga Lists" (dan "No manga
  matches the filter" saat filter tidak ketemu), dan kolom pencarian punya placeholder "Search
  mangas".

## 16. Sesi 9 (14 Des): UI gaya Mihon (dari agen lain) — direview dan dideploy

Perubahan UI (15 berkas, +1112/−422, dari agen "antigravity") sudah direview lalu dibangun dan
dideploy (bundle 12:00, aplikasi md5 sama dengan build).

Yang berubah: navigasi bawah 4 tab (Library/Browse/Updates/More) dengan pil aktif terbalik, judul
header dinamis, keluar hanya lewat menu (tidak ada tombol Close di bilah navigasi lagi); Browse
dengan strip sumber satu baris + tile terpilih terbalik + tombol "Update Manga Lists" di keadaan
kosong + paginator Prev/Page/Next; Library berupa grid 3 kolom dengan `LibraryCardDelegate` (cover
2:3, bingkai hitam, badge unread, judul 2 baris, progress + sumber) + keadaan kosong dengan tombol
Browse Sources; Manga Info dengan sinopsis bisa dilipat, First/Continue/Latest, jumlah chapter dan
paginator; HUD pembaca Library/Browse/Back; `eink.qss` dengan border 2px, search rounded, gaya
navtab/primary/pager.

Hasil review statis (yang dicek): selector QSS cocok dengan properti (`navtab`, `navActive`,
`primary`, `pager`); `listViewLibrary` memang `IconMode` + `uniformItemSizes`; matematika paginator
benar (`ceil(max/pageStep)+1`, minimum 1 halaman, tombol disable di ujung); delegate memakai
`CoverRole`/`UnreadRole`/`UpdatedRole` yang diisi `updateCard`; slot klik memakai `qBound`/guard;
diagnostik `[close]`/`closeEvent` + backtrace masih utuh; tidak ada pembagian nol (pageStep dan
pageStep dijaga `qMax(1, …)`).

Yang perlu dicek di perangkat (belum bisa dijalankan dari host): cropping cover 2:3 di 3 kolom,
ruang caption 64 px logika (judul 2 baris + subjudul), tile sumber terbalik dengan ikon berlatang
putih, tombol "Updates" membuka dialog modal, dan exit hanya lewat More → Exit.

## 17. Sesi 10 (14 Des): skala tipografi 300 dpi, cover, dialog Settings

Dari agen UI: teks diperkecil (dasar 10→8pt, daftar/chapter/search 12→9,5pt, nav & pager 11→8,5–9pt,
judul 16→12pt, label sumber 8→7pt), padding baris dirapatkan, teks paginator dipersingkat menjadi
`1 / 3766 (24069)`, scrollbar 25→12px. Dialog Settings: judul di atas dan tombol Done di footer
(di luar area scroll), ukuran 92%×88% layar.

Perbaikan nyata yang ikut masuk: `MangaInfoWidget::updateCover()` dulu membagi dengan tinggi/lebar
gambar tanpa memeriksa hasil decode → pembagian nol bila cover tidak ada/tak terbaca. Sekarang ada
fallback `QImage()`, teks "No Cover", dan kotak 2:3 berbingkai.

Catatan: **ikon belum ikut diperkecil** (ukuran mm ada di `src/sizes.h`, tidak berubah). Bila masih
terasa besar, satu knob: turunkan `screenDPI` (108 → ~92) yang mengecilkan semua ikon/jarak
sekaligus, atau kecilkan `mangasourceIconSize`/`menuIconSize`/`wifiIconSize`. Label sumber 7pt juga
mungkin sekarang terlalu kecil — ubah di `eink.qss` (`QFrame#listViewSources`).

## 18. Sesi 11 (14 Des): tombol Back, frontlight 0..24, keyboard, dialog update, cover

Diperbaiki (patch 0004) dan sudah dibangun (`build/Kindle/UltimateMangaReader`, 13:09):

- **Tombol `‹ Back` putih di atas putih**: `MangaReaderWidget` membawa stylesheet inline
  `background-color:white` tanpa selector, sehingga Qt menerapkannya ke *semua* anak (termasuk pil
  hitam tombol). Kedua stylesheet inline dihapus.
- **Frontlight**: backend kini memakai skala Amazon 0..24 (bukan node 0..2047), jadi tombol +/− punya
  25 langkah yang terasa; nilai putih diskalakan ke `max_brightness` dan node amber ditulis terbalik
  (`24 - naturalLight`). Nilai 0 tetap "pertahankan level sistem" pada startup, tapi setelah pengguna
  menyentuh slider, 0 diizinkan (layar bisa benar-benar gelap).
- **Setting lama**: nilai frontlight dari build lama (0..2047) akan mentok ke 24 = terang maksimum;
  `setupFrontLight()` sekarang memperlakukannya sebagai "belum diset" (0) dan menjepit ke rentang
  perangkat.
- **Keyboard virtual**: lebih pendek, keycap membulat, `Go`/`⇧` hitam, `Hide`/`⌫`/`‹`/`›`.
- **Dialog Update Manga Lists**: header bergaris, layout 86% di tengah, `Cancel` outline + `Update`/
  `Done` pil hitam.
- **Cover**: `downloadCover()` sekarang `serialize()` setelah berhasil (sebelumnya path cover hanya di
  memori → hilang saat restart dan cover tidak pernah diunduh), dan `loadInfo()` mengulang unduhan
  bila file cover hilang; kegagalan dicatat.

**Skala UI**: launcher sekarang memakai `logicaldpitarget=150` (dpr 2.0) alih-alih 108 (dpr 2.78).
Catatan teknis: 2.78 tidak "membesarkan" tombol — dpr menentukan ukuran *device pixel*: 30 satuan
logika = 83 px pada 2.78 dan 60 px pada 2.0, jadi widget mengecil ~28% dan viewport logika membesar
dari 444×593 ke 618×824. Teks (pt) tetap seukuran fisik, karena itu ukuran font juga diturunkan
(7pt dasar). 2.0 juga bilangan bulat, jadi tidak ada pembulatan fraksional.

**Belum di-deploy**: Kindle ter-unmount saat `deploy-umr.sh` dijalankan
("`/media/yudi/Kindle` is not mounted"). Jalankan lagi setelah terpasang.

## 19. Sesi 12 (14 Des): cover WebP, frontlight, slider (patch 0005)

Terverifikasi:

- **Klaim WebP benar**: prefix Qt Kindle dan bundle hanya punya `plugins/imageformats/{gif,ico,jpeg,svg}`
  — tidak ada `libqwebp.so`, jadi `QImage(path)` untuk cover WebP selalu null. `decodeToQImage()`
  sekarang menangani WebP lewat `GreyscaleImage::loadFromWebp()` + fallback `WebPDecodeRGBAInto`.
  libwebp ternyata **tertaut statis** (`T WebPDecode…` di binari, 30 simbol), jadi tidak ada
  dependensi baru di bundle.
- `queueThumbnail()` sekarang memicu unduhan cover yang file-nya hilang. Task di UMR adalah
  coroutine "hot" dengan state `shared_ptr`, jadi menelantarkan handle-nya aman (pola yang sama
  dipakai `loadInfo()` untuk `updateInfo()`).
- Frontlight: 0 = kedua LED mati, kurva gamma 2.2, dan **inversi warmth dihapus** — tombol moon/sun
  juga ternyata tertukar (`Less` menambah nilai), sekarang benar: sun = lebih hangat.
- Slider pembaca: tap/drag langsung ke posisi (bukan melompat sebesar pageStep).

**Risiko yang perlu diketahui** (belum diubah, menunggu keputusan):

1. **Brightness 0 = layar gelap total.** Slider ada di bar atas pembaca; di ruangan gelap pengguna
   tidak bisa melihatnya lagi, dan setelah restart `setupFrontLight` menganggap nilai 0 sebagai
   "pertahankan level sistem" yang juga 0 → tetap gelap. Saran: batas minimum 1, atau pulihkan
   level terakhir yang bukan 0 saat start.
2. Kurva gamma 2.2 membuat level tengah jauh lebih redup daripada kurva bawaan Kindle (level 12 =
   ~22% PWM). Kalau terasa terlalu gelap, turunkan eksponennya (~1.6) atau pakai linier.
3. Cover yang hilang memicu satu unduhan per item saat Library tampil; biasanya hanya beberapa
   favorit, tapi setelah impor besar bisa banyak sekaligus.

## 20. Sesi 13 (14 Des): permintaan "fix all" (patch 0006)

Dikerjakan dan sudah di-deploy (app md5 `fea0df14`, plugin 13:43, keduanya terverifikasi di kartu):

1. **Layar tidak pernah tertinggal gelap.** Level 0 mematikan kedua LED; dulu nilai 0 tersimpan dan
   saat start "pertahankan level sistem" = 0 → panel hitam, slider tak terlihat. Sekarang level
   terakhir yang menyala disimpan di `cache/frontlight.dat` dan dipulihkan bila panel mati saat
   start. 0 tetap boleh dalam satu sesi.
2. **Library: filter + sort.** `QSortFilterProxyModel` antara model dan grid: filter All/Unread/
   Updated, sort Recent/Title/Unread; dua tombol ringkas di toolbar atas grid (mengganti teksnya
   sendiri), dan grid kosong karena filter menampilkan pesan (bukan tombol Browse Sources).
3. **Cadence flashing bisa diatur.** Setting baru (2/4/8/16) di dialog Settings → `Device::
   setFlashCadence()` → `doManualRefresh()` di plugin.
4. **Hook platform yang mati dibetulkan.** `device_kindle.cpp` memanggil `kindleSetFastRefresh` dan
   `kindleSetDithering` lewat `QGuiApplication::platformFunction`, tapi plugin tidak pernah
   mengimplementasikannya — jadi `setFastRefresh()`/`setDithering()` selama ini no-op (A2 saat drag
   tidak pernah aktif). Plugin kini menjawab `kindleSetFastRefresh`, `kindleSetDithering`, dan
   `kindleSetFlashCadence`.
5. **Mulai di tab Library** bila ada favorit (konvensi Mihon), selain itu Browse.

**Sengaja ditunda** (bukan lupa):

- **Kontras/gamma slider**: butuh jalur invalidasi cache gambar yang benar (LUT diterapkan sekali per
  halaman); lebih baik dikerjakan sambil ada perangkat untuk menilai hasilnya, karena nilai yang
  salah justru membuat halaman lebih buruk.
- **Pencarian lintas sumber**: diblokir di submodule sumber (hanya comick/common punya `search`).
- **Blit langsung ke framebuffer**: ditolak — fb PW5 double-buffered, penulisan langsung pernah
  menghasilkan layar hitam (tercatat di `kobofbscreen.cpp`), dan refresh panel (~300 ms) mendominasi.

## 21. Sesi 14 (14 Des): regresi "app tidak bisa dibuka" (SIGSEGV) dan perbaikannya

Gejala: aplikasi langsung mati. Log perangkat: `Received signal 11` lalu `=== reader exited 139`.

Penyebab (dari sesi 13, patch 0006): pemanggilan start-di-tab-Library saya taruh di `adjustUI()`,
padahal `adjustUI()` dipanggil paling awal di konstruktor `MainWidget` — sebelum
`ui->favoritesWidget->setFavoritesManager()` (baris 218) dan sebelum dialog dibuat. `setWidgetTab
(FavoritesTab)` → `showFavoritesList()` → `favoritesManager->loadInfos()` dengan `favoritesManager`
masih null → segfault. `core` sendiri tidak null (dibuat di init list), jadi kesalahannya urutan
pemanggilan, bukan pointer `core`.

Perbaikan:

- Kedua baris (cadence + start-di-Library) dipindah ke **akhir konstruktor**, setelah
  `setFavoritesManager()` dan semua dialog terpasang.
- `FavoritesWidget::showFavoritesList()` sekarang menolak jalan bila manager belum dipasang
  (`if (!favoritesManager) return;`) sehingga kesalahan urutan seperti ini tidak lagi mematikan app.
- `adjustUI()` kembali tidak menyentuh `core` sama sekali.

Terverifikasi: build 13:54:32, di-deploy (md5 `f693299b`), log perangkat sebelumnya jadi bukti.
Pelajaran: apa pun yang membaca `core->*` atau manager milik widget harus di akhir konstruktor,
bukan di `adjustUI()`.

## 22. Sesi 15 (14 Des): cover "No Cover" — validasi + unduhan atomik (patch 0007)

Analisis agen sebelumnya terverifikasi: `DownloadFileJob::startAttempt()` memang berhenti bila file
tujuan sudah ada (baris 23) dan menulis ke `<path>.part` lalu rename ke `<path>` (baris 45/104), jadi
`cover.jpg` 0 byte / halaman error HTML dari sesi lama **memblokir** unduhan ulang selamanya. Log
HTTP (`job->error.httpStatus`, `.message`) juga benar (`struct Error` punya `code`, `message`,
`httpStatus`).

Tambahan saya: unduhan sekarang ke `cover.jpg.new` dan baru `rename` ke `cover.jpg` setelah
`loadQImageFast()` menerima hasilnya. Sebelumnya cover lama dihapus lebih dulu, jadi refresh yang
gagal (ttl kedaluwarsa, 404) meninggalkan manga tanpa cover padahal sebelumnya ada. Dengan cara ini
cover yang sudah bekerja tidak pernah hilang karena percobaan refresh.

**Belum di-deploy**: Kindle ter-unmount saat giliran deploy; build 14:15:51 siap di kartu begitu
dipasang.

## 23. Sesi 16 (14 Des): gamma, "All" search, tanda baca/download, tombol refresh, footer (patch 0008)

Build 14:29:24, md5 siap; deploy tertunda karena Kindle ter-unmount.

- **Gamma halaman** (-10..10, `2^(v/10)`) di dialog Settings, diterapkan sebagai LUT di
  `MangaImageWidget::paintEvent`. Hasil render di-cache per (gambar, nilai) supaya drag halaman tidak
  menghitung ulang tiap paint; menggeser slider langsung menggambar ulang halaman aktif.
- **Pencarian semua sumber**: entri "All" di awal strip sumber; filter lalu berjalan di atas semua
  katalog yang sudah diunduh dan menampilkan `Judul · Sumber`. Hasil diklik → pindah ke sumbernya
  lalu buka manganya. Paginator sekarang menghitung baris model (juga benar untuk daftar gabungan).
- **Daftar chapter**: chapter yang sudah dibaca abu-abu, yang belum tebal; chapter yang semua
  halamannya ada di disk diberi tanda ✓ (satu listing direktori images + jumlah halaman yang sudah
  dimuat). Status "sudah dibaca" hanya dipakai bila file progress memang ada.
- **Tombol refresh** (↻) di header manga info: memperbarui chapter + cover.
- **Footer status** opsional di pembaca (`Ch. x/y · hal x/y · jam · baterai`), menimpa bagian bawah
  halaman dan hanya tampil saat bar tersembunyi; default mati (checkbox di Settings).

## 24. Sesi 17 (14 Des): manajemen penyimpanan (patch 0009)

Build 14:35:13, deploy tertunda (Kindle ter-unmount).

- Menu → **Storage** (dulu "Clear Downloads") sekarang menampilkan: ruang bebas, total cache, dan
  rinciannya (daftar manga / gambar halaman / cover & info). Dihitung dari satu penelusuran
  `cache/<sumber>/<hash>/` dan ditampilkan setelah dialog tergambar ("Calculating…").
- **Daftar per manga**: "Judul · Sumber — N MB · K chapter" (terbesar dulu) dari file yang benar-benar
  ada; chapter dihitung dari hash nama file halaman, judul dibaca dari `mangainfo.dat` di direktori
  itu. Satu baris bisa dipilih lalu dihapus halamannya saja. Dialog membuka pada 90%×82% layar agar
  daftarnya muat.
- **Batas cache gambar halaman** (`CacheImagesLimitMb` = 150 MB): satu JPEG abu-abu 1236x1648 q85
  kira-kira 0,3–0,5 MB, jadi satu chapter 20 halaman = 6–10 MB dan seri panjang akan menelan seluruh
  userstore. Manga yang paling lama tidak dibaca kehilangan halaman-halamannya (halaman diunduh lagi
  bila diperlukan); daftar, cover, info, dan progress **tidak** disentuh. Evakuasi berjalan saat
  start dan setiap 200 unduhan.
- **Cadangan ruang**: unduhan berhenti bersih di bawah 40 MB (`DownloadFileJob` gagal dengan
  `Error::Storage`, bukan memenuhi userstore sampai setelan/progress tidak bisa ditulis lagi).
  Update daftar menolak mulai bila ruang < 80 MB (update menulis ulang semua daftar).
- Saat start, bila ruang < 150 MB aplikasi memberi tahu sekali, dengan petunjuk ke Menu → Storage.
- Tombol di dialog tetap: bersihkan gambar / info / semua / favorit tak valid.

## 25. Sesi 18 (14 Des): MangaDex & Comick gagal update daftar — diagnosis

Terverifikasi dari host: API MangaDex menjawab normal (`result:"ok"`, 54.963 judul) dan API Comick
(`/api/search`) juga mengembalikan data. Jadi kode sumbernya memang mengharapkan bentuk yang benar;
kegagalan terjadi di jaringan perangkat.

Dugaan utama: **diblokir jaringan**. MangaDex diblokir ISP Indonesia (Kominfo) dan Comick sering di
belakang Cloudflare; jawaban blokir berupa halaman HTML, sehingga `common.json()` gagal dan pesannya
"Coudn't parse manga list" — persis yang muncul di log perangkat, berulang tanpa pernah berhasil.

Yang dikirim (sumber 3.2, otomatis terpasang saat aplikasi berikutnya dijalankan):

- Saat parse gagal, sumber mencatat status HTTP, panjang body, dan 160 karakter pertama di `umr.log`.
- Bila jawabannya HTML, pesan errornya menjadi "… answered with a web page, not data: its api looks
  blocked from this network." — jauh lebih jelas daripada "couldn't parse".

Langkah konfirmasi: jalankan Update Manga Lists dengan hanya MangaDex dicentang, lalu lihat pesan /
`grep -i "list failed\|answered with a web page" umr.log`. Bila memang blokir ISP, tidak ada
perubahan kode yang bisa menembusnya (butuh VPN/proxy); sumber alternatif lebih masuk akal.

Repository sumber upstream (`Rain92/UMR-MangaSources`) hanya berisi keenam sumber yang sama — tidak
ada Lunar Manga maupun AllManga — jadi keduanya harus ditulis baru.

## 26. Sesi 18b (14 Des): tiga sumber gagal = tiga yang di belakang Cloudflare

Pola yang terlihat setelah Mangakakalot diikutkan: **MangaDex, Comick, Mangakakalot gagal; MangaHere,
MangaTown, MangaPlus berhasil**. Ketiganya yang gagal berada di belakang **Cloudflare**, ketiga yang
berhasil tidak.

Dari host (jaringan normal) semuanya sehat: sitemap Mangakakalot 200 (11 sitemap), API MangaDex
`result: ok`, API Comick berisi data, API bab MangaBats sesuai bentuk yang dipakai sumber kita. Jadi
kode sumbernya tidak basi — permintaan **dari perangkat** yang ditolak.

Dikirim (sumber 3.3/3.3/3.2, terpasang otomatis saat start berikutnya):

- Header yang dikirim ke ketiga host Cloudflare dilengkapi: `Accept` untuk API MangaDex/Comick,
  `Referer` untuk Comick, dan User-Agent browser + Accept untuk Mangakakalove. Permintaan tanpa
  `Accept` dengan UA bawaan Qt adalah persis yang ditantang bot management Cloudflare — bisa jadi
  ini sudah menyelesaikannya.
- Bila tetap gagal, log sekarang menyebut sebabnya: `mangadex list failed`, `comick search failed`,
  `mangakakalot sitemap: status … bytes … found …`, dan pesan errornya berbunyi "answered with a web
  page … looks blocked from this network" bila jawabannya HTML.

Cara cek: Update Manga Lists dengan hanya ketiga sumber itu dicentang, lalu
`grep -i "sitemap:\|list failed\|search failed\|answered with a web page" umr.log`.

## 27. Sesi 18c (14 Des): deploy selama ini mengirim sumber ke direktori yang salah

Ditemukan saat memverifikasi hasil deploy: aplikasi membaca sumber bawaan dari
`<direktori exe>/sources/` (`CONF.sourcesDir = applicationDirPath() + "/sources/"`, yaitu
`bin/sources/`), sedangkan `deploy-umr.sh` menyalinnya ke `$DEST/sources/` — **satu tingkat terlalu
tinggi**. Akibatnya `installBundled()` tidak pernah menemukan `index.yaml` bawaan dan aplikasi
selalu memakai salinan yang dulu diunduh dari repository (`bin/cache/sources`). Semua perubahan
sumber yang pernah saya buat (diagnostik, header) **tidak pernah sampai ke perangkat**.

Perbaikan: deploy kini menghapus/menulis `$DEST/bin/sources` (dan membersihkan `$DEST/sources`
lama), serta memverifikasi `bin/sources/index.yaml`. Karena versi di index bawaan naik
(mangadex 3.3, comick 3.3, mangakakalot 3.2), `installBundled()` akan memasang entry yang lebih baru
ke `bin/cache/sources` pada start berikutnya — tanpa perlu menghapus cache.

Deploy ulang 15:13 terverifikasi: `bin/sources/index.yaml` berisi versi baru, header Accept/Referer/UA
ada di yaml, dan `mangakakalot.lua` memuat logging sitemap.

## 28. Sesi 19 (14 Des): dukungan proxy (patch 0010)

Konfirmasi dari perangkat: sumber Mangakakalot menjawab **"answered with a web page, not a sitemap"**,
yaitu HTML, bukan sitemap. Dari jaringan yang tidak diblokir URL yang sama mengembalikan XML sitemap
(11 berkas). Jadi tidak ada yang bisa diperbaiki di sisi sumber: **jaringan memblokir** ketiga sumber
itu (ketiganya di belakang Cloudflare) dan mengembalikan halaman tantangan/blokir.

Fitur baru: **Settings → Proxy (host:port)** menerima `host:port`, `http://host:port`, dan
`socks5://host:port`. `NetworkManager::applyProxy()` memasang application proxy (dan menghapusnya
bila kosong, dengan log apa yang diurai), berlaku untuk semua lalu lintas aplikasi: daftar, bab,
cover. Dipasang saat start dan langsung saat kolom diubah.

Dengan proxy apa pun (VPS sendiri, aplikasi proxy di PC/HP, atau hotspot yang sudah pakai VPN),
MangaDex/Comick/Mangakakalot bisa diakses dari Kindle. Tanpa proxy, tiga sumber yang jalan
(MangaHere, MangaTown, MangaPlus) tetap jadi andalan; MangaBats juga di belakang Cloudflare sehingga
kemungkinan kena blokir yang sama.

## 29. Sesi 20 (14 Des): DNS-over-HTTPS (patch 0011)

Blokir yang membuat MangaDex/Comick/Mangakakalot gagal dijawab **di DNS** (halaman blokir, bukan
alamat), jadi proxy tidak wajib: kalau namanya diresolusi di tempat lain, permintaan bisa lewat.

Implementasi (`src/dohresolver.{h,cpp}`): kueri **DoH format dns-json** (`Accept: application/dns-json`)
untuk host sumber, lalu menulis hasilnya ke `/etc/hosts` di antara penanda `# UMR DoH start/end`.
Host yang diresolusi: host dari `baseUrl` tiap sumber yang aktif + domain aturan header-nya (cdn
gambar/api) lewat `HeaderRules::domains()`/`MangaSourceBase::hostDomains()`. Kalau `/` read-only,
dicoba `mount -o remount,rw /` lebih dulu. Menulis ke IP langsung tidak dipakai karena TLS akan
mengirim SNI berupa IP dan sertifikat CDN tidak cocok — karena itu lewat `/etc/hosts`.

Setting baru: **"Resolve blocked sites (DNS over HTTPS)"** + kolom server (default
`https://cloudflare-dns.com/dns-query`, `https://dns.google/resolve` juga bisa). Dijalankan saat start
dan saat kolom berubah; mematikannya menghapus blok dari `/etc/hosts`. Hanya aktif di Kindle
(di desktop tidak menyentuh mesin yang menjalankan aplikasi).

Log: `DoH: resolving N hosts …` lalu `DoH: resolved X of N hosts into /etc/hosts`.
Batasan: ini menembus blokir **DNS**; kalau ISP memblokir berdasarkan SNI, proxy (patch 0010) yang
dipakai.

## 30. Rencana: mode webtoon (potong halaman tinggi) — belum dikerjakan

Yang sudah ada: **Manhwa mode** (halaman tinggi dipaskan ke lebar lalu digeser vertikal lewat
`calcRescaleSize`/`finishPage` + offset di `MangaImageWidget`). Yang diminta (gaya Mihon): potong
strip menjadi halaman setinggi layar supaya **ganti halaman** bekerja, bukan menggeser.

Rencana (satu pass, ~3 berkas + setelan):

1. `Settings`: `bool splitTallPages` (default mati), serialisasi di akhir operator (pola `if (!str.atEnd())`).
2. Pipeline (`imageprocessingnative.cpp`, di `finishPage`): bila tinggi hasil > ~1,2× layar dan setelan
   hidup, potong menjadi N potongan setinggi layar (potongan terakhir boleh lebih pendek). Simpan
   sebagai beberapa QImage per halaman.
3. Pembaca: peta `page -> slices`. `updateCurrentIndex` tetap memakai indeks halaman asli (progress,
   bookmark tidak melompat); penanda halaman menampilkan `(slice/total)`, dan `advancPageClicked`
   memajukan slice dulu sebelum pindah halaman. `Goto` tetap per halaman.
4. Dialog Settings: baris "Split tall pages (webtoon)".
5. Uji di perangkat: chapter webtoon Keikomik (halaman 1 strip panjang) — ganti halaman harus memotong,
   bukan menggulir; manga biasa tidak berubah (tidak ada halaman lebih tinggi dari layar).

## 31. Antrean: sumber berikutnya (belum dikerjakan)

Sudah terverifikasi dari host:

- **komiknesia.web.id** (200): WordPress tema `mangastream1.3`; info `/manga/<slug>/`, chapter
  `/<slug>-chapter-<n>/`, daftar `/manga/?order=update&page=N`, cover di `i0.wp.com` (Jetpack).
  Langkah: cek apakah ada sitemap (`/sitemap_index.xml`) untuk daftar; kalau tidak, pakai halaman
  `/manga/` berpaginasi.
- **mangakatana.com** (200, robots membolehkan): tema sendiri; `/manga/<slug>`, chapter
  `/manga/<slug>/c<num>`; gambar kemungkinan di `var thzq`/`<img>` pada halaman chapter.
- **mangafire.to** (200, robots membolehkan): aplikasi Nuxt/JS, halaman lewat `/api/read/...` —
  paling rapuh, fallback terakhir.
- **komiku.org**: sitemap series/chapter ada, tetapi gambar chapter dimuat oleh skrip (bukan `<img>`),
  jadi butuh endpoint gambarnya dulu.
- **mangahub.io**: 403 Cloudflare challenge — tidak layak.

Pola kerja per sumber: ambil html mentah (manga + chapter) → `mangasources/<id>.yaml` (info) +
`<id>.lua` (list/chapters/pages) → naikkan versi di `sources/index.yaml` → deploy (tools/merge-sources.py
memasang/memperbarui `bin/cache/sources`) → uji di perangkat, log per langkah.

Antrean: **komiknesia → mangakatana → (mangafire bila perlu)**, lalu fitur webtoon (§30).

## 32. Sesi 21: hasil recon komiknesia / mangafire / mangakatana

- **komiknesia.web.id**: WordPress `mangastream1.3`. Sitemap `<manga-sitemap.xml>` ada (daftar + cover) ✔.
  Tapi halaman chapter **tidak memuat gambar**: hanya placeholder (`readerarea.svg`) dan penanda
  `?/?` — gambar diambil lewat AJAX (`admin-ajax.php` / REST) dengan id chapter yang ada di HTML mentah.
  Sama seperti komiku.org. Jadi perlu endpoint AJAX-nya dulu.
- **mangafire.to**: Nuxt/JS, reader lewat `/api/read/...` — paling rapuh.
- **mangakatana.com**: daftar di `/manga` (filter+berpaginasi), info `/manga/<slug>.<id>`, chapter
  `/manga/<slug>.<id>/c<num>`, judul chapter ada di HTML ✔. Gambar chapter **tidak** ada di teks
  halaman (kemungkinan di `<script>var thzq = [...]`), jadi harus dibaca dari HTML mentah — yang
  memang diterima aplikasi, hanya tidak terlihat oleh alat fetching kita.

Kendala alat: `web_fetch` mengembalikan teks hasil ekstraksi, bukan HTML mentah, sehingga selektor
untuk situs yang JS-heavy tidak bisa diverifikasi dari sini.

Usulan: tambahkan **"dump url"** kecil di aplikasi (simpan HTML mentah satu URL ke userstore) supaya
selektor bisa ditulis tepat untuk komiknesia/komiku/mangafire; sementara itu mangakatana bisa
dikerjakan dengan fallback logging seperti keikomik.

## 33. Sesi 22: tambahan sumber dari repo keiyoushi

Metode: `src/<lang>/<id>/build.gradle.kts` memberi `baseUrl`, `contentWarning` (SAFE/MIXED/NSFW) dan
`theme` (template bersama). `theme = "colorlibanime"`/`"madara"` berarti selektornya bersama = kerja
paling ringan; tanpa theme berarti kustom.

Ditambahkan (semua SAFE, HTML polos, sudah di-deploy):

- **Komik AV** (`komikav.net`): `/comic-list/?page=N`, chapter `/chapter-…`, halaman `img.imgku`.
- **Sekte Komik** (`01.sektekomik.id`): tema colorlibanime (kartu `.product__item`, chapter
  `.anime__details__episodes`, halaman `.read-img img`).
- **MG Komik** (`web1.mgkomik.cc`): `/komik/?filter=&order_by=trending&page=N`, kartu `.manga-card`,
  chapter `#chapterList .chapter-list-item a.chapter-link`, halaman `.reading-content img`.

Ditolak/ditunda setelah diperiksa: **Softkomik** (props Next.js terenkripsi CryptoJS + sesi
X-Token/X-Sign + fallback WebView), **MangaK** (`mangak.io`, tema tapi MIXED), **Flame Comics**
(Next.js `_next/data/<buildId>` dengan build id yang berganti tiap deploy), **MangaRead.org**
(Madara tapi MIXED).

Catatan teknis penting: template Madara memuat daftar lewat **POST** ke `admin-ajax.php`
(`action=madara_load_more`), sedangkan HTTP di Lua hanya GET. Daftar Madara tetap bisa diambil dari
HTML arsip (`/<mangaSubString>/?page=N&m_orderby=views`), jadi **Manhua Plus** (SAFE, tema madara)
bisa dibuat dengan jalur itu.
