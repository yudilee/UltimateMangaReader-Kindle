# UltimateMangaReader for the Kindle Paperwhite 5

A port of [UltimateMangaReader](https://github.com/Rain92/UltimateMangaReader) (a Qt 6 manga
reader written for Kobo e-readers) to the Kindle Paperwhite 5 (2021, MT8110 "Bellatrix",
armv7 armhf, firmware 5.19.x, jailbroken). It adds a Kindle `Device` backend, a Qt platform
plugin over FBInk, a KUAL launcher and the scripts to build and deploy the bundle.

Status, measurements and the open items are in [PROGRESS.md](PROGRESS.md).

## Layout

| Path | What it is |
| --- | --- |
| `patches/` | The app-side port as a patch against upstream `Rain92/UltimateMangaReader` |
| `qpa-kindle/` | The Qt platform plugin (`kindle` platform, FBInk based), vendored source |
| `server-files/` | The launcher that ends up in the bundle (`run-umr.sh` and the KUAL entries) |
| `deploy-umr.sh` | Builds the bundle on the mounted userstore (`/media/yudi/Kindle/extensions/umr`) |
| `probe/` | Hardware probe and touch-calibration binaries (gate*, probe) |
| `painttest/` | Minimal paint/touch test for the platform plugin |
| `fjclear/` | Panel wipe (FBInk GC16) used by the launcher before the Amazon UI returns |
| `kindle-ssh.sh` | Shell on the device over the USB network or Wi-Fi |
| `usbnet-host-up.sh` | Host side of the Kindle USB network (192.168.15.100/24) |

`umr/` is a separate clone of the upstream app; it is not tracked here, its port lives in
`patches/` (see below).

## Building

Everything is cross compiled with the koxtoolchain `kindlehf` toolchain (GCC 14, glibc 2.18)
and the Qt 6.12.1 Kindle build, both under `~/kindle`:

```
~/kindle/x-tools/arm-kindlehf-linux-gnueabihf     # toolchain, sysroot with the image pipeline libs
~/kindle/qt-bin/qt-6.12.1-kindle                  # Qt for arm-kindlehf
~/kindle/qpa-kindle                               # the platform plugin's build tree (FBInk included)
```

### The app

`umr/` is a clone of upstream at the commit the port was made against, with the port applied:
branch `kindle-port` (or `git am patches/0001-kindle-paperwhite-5-port.patch`). The build goes
into `build/Kindle`, the same layout Qt Creator uses:

```shell
cd umr && git checkout kindle-port
mkdir -p build/Kindle && cd build/Kindle
~/kindle/qt-bin/qt-6.12.1-host/bin/qmake6 ../../UltimateMangaReader.pro \
    -qtconf ~/kindle/qt-bin/qt-6.12.1-kindle/bin/target_qt.conf CONFIG+=kindle CONFIG+=release
make -j3
```

The `.pro` picks exactly one `Device` backend: `kobo`, `kindle` or (neither) desktop. Keep the
`else:kindle` chaining — a standalone `else` after the `kindle` block would attach to it and
compile the desktop backend into a Kobo build.

### The platform plugin

```shell
cd ~/kindle/qpa-kindle
~/kindle/qt-bin/qt-6.12.1-host/bin/qmake6 kindleplatformplugin.pro \
    -qtconf ~/kindle/qt-bin/qt-6.12.1-kindle/bin/target_qt.conf CONFIG+=release
make -j3
```

It builds FBInk itself (`KINDLE=true IMAGE=1 DRAWING=1 INPUT=1`; a minimal FBInk compiles
`fbink_print_raw_data` out and nothing paints). `qpa-kindle/` here is the source snapshot of
that build tree: **change it in `~/kindle/qpa-kindle`, then copy `src/` and the build files
over**, so a build and this repository never disagree (`deploy-umr.sh` warns when they differ).

FBInk is not vendored (40 MB, own repository): clone
`https://github.com/NiLuJe/FBInk` to `~/kindle/qpa-kindle/FBInk` (the snapshot used here is
`v1.25.0-git`, taken 2026-12-12).

## Deploying and running

With the Kindle mounted (the script refuses to run without the userstore):

```shell
./deploy-umr.sh
```

It checks what must be there, copies the app, the plugin, the trimmed Qt, the fonts, the CA
bundle and the Lua sources, rebuilds the SONAME aliases (vfat has no symlinks) and verifies the
result. `DEST`, `QT`, `PLUGIN`, `APP`, `SYSROOT` can be overridden from the environment. The
app's data in `bin/cache` (installed sources, manga lists, pages) and `bin/screensavers` is
kept: only the files the script owns are replaced.

On the device, KUAL shows three entries: *UltimateMangaReader* (the default), *Reader (framework
stopped)* and *Paint test*. The launcher logs to `/mnt/us/extensions/umr/umr.log` (rotated to
`umr.log.1` on every start).

The default mode is modelled on KOReader's Kindle launcher, because that is what is proven on this
device: the Amazon framework keeps running, and only the panel is taken away from it —

- `com.lab126.pillow disableEnablePillow disable` stops the status bar, whose clock is what
  periodically repaints over the app (and what was left as "a blank screen with the time" after an
  exit),
- the reader/archive services are stopped for their RAM, `volumd` is SIGSTOPped so plugging the
  cable does not switch to USB mass storage while the app runs (that is what wedged the device
  once), the framebuffer is dumped and restored,
- on exit pillow is enabled again and the home app started (`appmgrd start
  app://com.lab126.booklet.home`), which is what brings the Amazon UI back instead of a blank
  screen. The launcher also **wakes the device explicitly**: while the reader runs it grabs the
  touch panel, so the framework sees no input and powerd may have put the device into its screen
  saver; if `com.lab126.powerd state` says `screenSaver`/`suspended`, the launcher presses powerd's
  power button (`powerButton 1`, the same thing KOReader does) and waits for it to come back.

The framework has to stay up because **the network lives in it**: `com.lab126.cmd wirelessEnable`,
`com.lab126.wifid` and the DHCP client are all framework services (KOReader drives its Wi-Fi the
same way). The *framework stopped* entry is the old mode, kept as a fallback: it kills the radio and
the lease with the framework, so the launcher rebuilds them and the app finishes the job
(`KindleDevice::enableWifi`). Two details matter there, both learned from KOReader:

- KUAL's action is a child of the upstart job `lab126`, so it re-execs itself through `setsid`
  before stopping the UI **and masks SIGTERM while stopping it** — the stop sends SIGTERM to
  everything started from that job, so without the mask the EXIT trap fires mid-run, wipes the panel
  and brings the Amazon UI back over the app (that is exactly what happened once).
- With an active USB network gadget the launcher does not stop the UI at all (it would detach the
  gadget), unless `FORCE_STOP_UI=1`.

## Invariants that are easy to break

- **108 dpi logical metrics.** The app's sizes are millimetres at 108 dpi (`src/sizes.h`); the
  plugin is launched with `logicaldpitarget=108` so Qt's device pixel ratio is 300/108 ≈ 2.78.
  Without it the ratio is 1 and every fixed size is ~2.8x too small next to the point sized
  fonts. Verify with the *Paint test* entry, it logs `dpr:` (expect 2.78).
- **Qt keys, not evdev codes.** `Device::powerKey()`/`sleepCoverKey()` are compared with
  `QKeyEvent::key()`, so they must be the Qt keys the plugin emits (`Qt::Key_PowerDown`,
  `Qt::Key_PowerOff + 10000`), never the evdev codes.
- **The battery guard.** `MainWidget::timerTick()` closes the app below 10 % when not charging.
  A battery level that cannot be read must not be reported as low (the lipc services die with
  the framework the launcher stops).

## Debugging on the device

```shell
./kindle-ssh.sh                      # shell (USB network or Wi-Fi)
./kindle-ssh.sh -get /mnt/us/extensions/umr/umr.log -   # the launcher log
./kindle-ssh.sh -put local.bin /mnt/us/extensions/umr/bin/local.bin
```

`run-umr.sh` exports `QT_QPA_PLATFORM=kindle:debug`, so the plugin explains what it found
(device, touch protocol, screen, input devices). `UMR_PROFILE=1` adds the app's timing lines,
`UMR_DEBUG_CLOSE=1` a backtrace of every close (which is what identified the self-close).
