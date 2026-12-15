#!/bin/sh
# UltimateMangaReader launcher for the Kindle (PW5, FW 5.19.x)
#
#   run-umr.sh reader          the recommended mode: the Amazon UI stays up
#   run-umr.sh reader-stopui   the Amazon UI job is stopped instead
#   run-umr.sh painttest       the platform plugin's paint test
#
# The first mode is modelled on KOReader's Kindle launcher (koreader.sh, GPLv3), which is proven on
# this device. It keeps the framework running and only takes the panel away from it:
#   * com.lab126.pillow disableEnablePillow disable stops the status bar, whose clock is what
#     periodically repaints over the app (the "clock on a blank screen" after an exit),
#   * the reader/webreader services are stopped for the RAM they hold,
#   * volumd is SIGSTOPped so that plugging the cable does not switch the device into USB mass
#     storage mode while the app runs (that is what wedged it once, through the USB network),
#   * the panel is dumped before and restored after, so the home screen has something sane to
#     repaint over,
#   * on exit pillow is enabled again and the home app started, which is what brings the Amazon UI
#     back instead of leaving a blank screen.
# Keeping the framework up is what makes the network work: wifid, DHCP, powerd and the lipc
# services all live in it, and UMR needs the network. Stopping it (the second mode) kills the radio
# and the DHCP lease with it, which the launcher then has to rebuild by hand.
BASE=/mnt/us/extensions/umr
LOG=$BASE/umr.log
APP=${1:-reader}

# "reader" and "painttest" keep the framework up, "reader-stopui" does not
FRAMEWORK_UP=1
case "$APP" in
    *-stopui) FRAMEWORK_UP=0; APP=${APP%-stopui} ;;
esac

# The services KOReader stops for their RAM while the reader runs (it stops the status bar too when
# the firmware has it as a separate job).
TOGGLED_SERVICES="stored webreader kfxreader kfxview todo tmd rcm archive scanner otav3 otaupd"
[ -f /etc/upstart/statusbar.conf ] && TOGGLED_SERVICES="$TOGGLED_SERVICES statusbar"

VOLUMD_STOPPED=0
SERVICES_STOPPED=
FB_DUMP=/var/tmp/umr-fb.dump

if [ "$APP" != "run" ] && [ "$2" != "run" ]; then
    # KUAL's action is a child of the upstart job lab126, so anything that stops the UI has to
    # re-exec itself through setsid first, or it dies with KUAL. One run per log: the old one is
    # kept next to it.
    [ -f "$LOG" ] && mv -f "$LOG" "$LOG.1"
    if command -v setsid > /dev/null 2>&1; then
        setsid sh "$0" "$APP" run >> "$LOG" 2>&1 < /dev/null &
    else
        nohup sh "$0" "$APP" run >> "$LOG" 2>&1 < /dev/null &
    fi
    exit 0
fi

# While the reader runs it grabs the touch panel, so the framework sees no input at all and powerd is
# free to put the device into its screensaver or to suspend it. On exit that leaves the screen saver
# (a clock and an icon) on the panel until someone taps it. Pressing powerd's own power button is
# what the physical button does and what KOReader uses to toggle suspend (powerd.lua), so this wakes
# the device explicitly instead of hoping for a tap.
powerd_state() {
    lipc-get-prop com.lab126.powerd state 2>/dev/null
}

powerd_asleep() {
    case "$(powerd_state)" in
        screenSaver | suspended | readyToSuspend) return 0 ;;
    esac
    return 1
}

wake_ui() {
    if powerd_asleep; then
        echo "--- powerd state: $(powerd_state) - waking it"
        lipc-set-prop com.lab126.powerd powerButton 1 2>&1
        i=0
        while [ $i -lt 15 ] && powerd_asleep; do
            i=$((i + 1))
            sleep 1
        done
        echo "--- powerd state after waking: $(powerd_state)"
    else
        echo "--- powerd state: $(powerd_state)"
    fi
    # and give the framework its home screen back, which is what the user should see again
    lipc-set-prop com.lab126.appmgrd start app://com.lab126.booklet.home 2>/dev/null
}

restore_ui() {
    if [ "$FRAMEWORK_UP" = 1 ]; then
        # KOReader's order: give the device its services and its home screen back, after showing it
        # the frame it had before the reader took the panel.
        [ "$VOLUMD_STOPPED" = 1 ] && killall -CONT volumd 2>/dev/null
        for job in $SERVICES_STOPPED; do
            start "$job" 2>/dev/null
        done
        [ -f "$FB_DUMP" ] && cat "$FB_DUMP" > /dev/fb0 2>/dev/null
        rm -f "$FB_DUMP"
        lipc-set-prop com.lab126.pillow disableEnablePillow enable 2>/dev/null
        lipc-set-prop com.lab126.powerd preventScreenSaver 0 2>/dev/null
        wake_ui
        exit 0
    fi

    restore_light
    # Wipe the app's last frame before Amazon's UI returns. Without this the dead app's pixels stay
    # on the panel, look like a live dialog, and swallow every tap - tapping "Update" opened the
    # Kindle store because the touch went to the framework underneath.
    [ -x "$BASE/bin/fjclear" ] && "$BASE/bin/fjclear" -b > /dev/null 2>&1
    for job in lab126 lab126_gui; do
        if status $job 2>/dev/null | grep -q 'stop/'; then
            start $job 2>/dev/null
        fi
    done
    # The framework needs a moment before its lipc services answer; then wake it explicitly, because
    # it comes back in its screen saver (that was the "blank screen with a clock and a Kindle icon").
    i=0
    while [ -z "$(powerd_state)" ] && [ $i -lt 10 ]; do
        i=$((i + 1))
        sleep 1
    done
    echo "--- powerd answered after ${i}s"
    wake_ui
    exit 0
}

diag() {
    echo "--- diag $1 $(date)"
    echo "    wifid:     $(lipc-get-prop com.lab126.wifid enable 2>&1)"
    echo "    wlan0:     $(cat /sys/class/net/wlan0/operstate 2>&1) carrier $(cat /sys/class/net/wlan0/carrier 2>&1)"
    echo "    ip:        $(ifconfig wlan0 2>/dev/null | grep 'inet addr' | head -1)"
    echo "    route:     $(awk 'NR>1 && $2=="00000000" {print $1, $3}' /proc/net/route 2>/dev/null | head -2)"
    echo "    ps wifid:  $(ps | grep -c '[w]ifid')  ps wpa: $(ps | grep -c '[w]pa_supplicant')"
}

# --- the Amazon UI stopped: everything below rebuilds what dies with it -------------------------

FL_NODE=
FL_MAX_NODE=
for _bl in fp9966-bl0 fp9967-bl0 max77696-bl bl; do
    if [ -e "/sys/class/backlight/$_bl/brightness" ]; then
        FL_NODE="/sys/class/backlight/$_bl/brightness"
        FL_MAX_NODE="/sys/class/backlight/$_bl/max_brightness"
        break
    fi
done

restore_light() {
    [ -w "$FL_NODE" ] || return 0
    # the framework had already zeroed the light before we could read it, so "restore" must not
    # mean "write 0 back": leave the panel readable at half of max instead
    if [ -n "$FL_SAVED" ] && [ "$FL_SAVED" -gt 0 ] 2>/dev/null; then
        echo "$FL_SAVED" > "$FL_NODE"
    else
        max=$(cat "$FL_MAX_NODE" 2>/dev/null)
        echo $(( ${max:-2047} / 2 )) > "$FL_NODE"
    fi
}

hold_light() {
    [ -w "$FL_NODE" ] || return 0
    FL_SAVED=$(cat "$FL_NODE" 2>/dev/null)
    max=$(cat "$FL_MAX_NODE" 2>/dev/null)
    [ -n "$max" ] || max=2047
    # half of max: never 0, which is what made the panel look dead in earlier runs
    echo $((max / 2)) > "$FL_NODE"
    echo "--- frontlight held at $((max / 2)) of $max (was ${FL_SAVED:-unknown})"
}

# DHPC comes back with an address but no default route on this firmware, so UMR's connectivity probe
# fails even though the link is up. Derive the gateway from the /24 the lease landed in.
add_default_route() {
    ip=$(ifconfig wlan0 2>/dev/null | sed -n 's/.*inet addr:\([0-9.]*\).*/\1/p' | head -1)
    [ -n "$ip" ] || { echo "--- no wlan0 address"; return 1; }
    gw=$(echo "$ip" | cut -d. -f1-3).1
    route add default gw "$gw" wlan0 2>&1 || ip route add default via "$gw" dev wlan0 2>/dev/null
    sleep 1
    if awk 'NR>1 && $2=="00000000" {found=1} END {exit !found}' /proc/net/route 2>/dev/null; then
        echo "--- default route via $gw added"
        return 0
    fi
    echo "--- could not add a default route via $gw"
    return 1
}

# Quick part only: the app finishes the job itself (KindleDevice::enableWifi waits for the carrier
# and runs the DHCP client on its wifi thread), so the panel is not held for a minute.
revive_wifi() {
    diag "before revive"
    for job in wifid wifim wifis; do
        if initctl status $job >/dev/null 2>&1; then
            echo "--- start $job: $(start $job 2>&1)"
        fi
    done
    lipc-set-prop com.lab126.cmd wirelessEnable 1 2>&1
    lipc-set-prop com.lab126.wifid enable 1 2>&1
    ifconfig wlan0 up 2>&1

    i=0
    while [ $i -lt 10 ]; do
        [ "$(cat /sys/class/net/wlan0/carrier 2>/dev/null)" = "1" ] && break
        i=$((i + 1))
        sleep 1
    done
    echo "--- wlan0 carrier after ${i}s: $(cat /sys/class/net/wlan0/carrier 2>/dev/null)"

    if [ -z "$(ifconfig wlan0 2>/dev/null | sed -n 's/.*inet addr:\([0-9.]*\).*/\1/p' | head -1)" ]; then
        if command -v udhcpc > /dev/null 2>&1; then
            echo "--- udhcpc: $(udhcpc -i wlan0 -q -n -t 4 -T 2 2>&1 | head -2)"
        elif command -v dhcpcd > /dev/null 2>&1; then
            echo "--- dhcpcd: $(dhcpcd -t 6 wlan0 2>&1 | head -2)"
        fi
    fi
    add_default_route || true
    diag "after revive"
    return 0
}

# Stopping the UI job sends SIGTERM to everything that was started from it, KUAL included (measured
# by KOReader: "The framework job sends a SIGTERM on stop, trap it so we don't get killed if we were
# launched by KUAL"). Without masking it here the EXIT trap fires in the middle of the run, wipes the
# panel and brings the Amazon UI back over the app.
stop_ui_job() {
    trap "" TERM
    for job in lab126_gui lab126; do
        if status $job 2>/dev/null | grep -q 'start/running'; then
            echo "--- stopping $job"
            stop $job
            break
        fi
    done
    sleep 4
    trap restore_ui EXIT INT TERM
}

usb_gadget_up() {
    for iface in usb0 rndis0 usb1; do
        [ -e "/sys/class/net/$iface" ] || continue
        [ "$(cat "/sys/class/net/$iface/operstate" 2>/dev/null)" = "up" ] && return 0
    done
    return 1
}

trap restore_ui EXIT INT TERM

export LD_LIBRARY_PATH="$BASE/qt/lib:$BASE/lib"
export QT_PLUGIN_PATH="$BASE/plugins"
export QT_QPA_PLATFORM_PLUGIN_PATH="$BASE/plugins/platforms"
# Auto-select logicaldpitarget for different Kindle screen sizes/DPIs:
#   PW5/PW6/Scribe (300 DPI, >= 1200 px wide) -> 150 (exact 2.0x DPR, 618x824 logical on PW5)
#   Basic/PW4 (300 DPI, ~1072 px wide)        -> 145
#   Lower-res models (<= 800 px wide)         -> 120
# Manga pages always render at full physical framebuffer resolution.
_fb_w=$(cut -d, -f1 /sys/class/graphics/fb0/virtual_size 2>/dev/null)
if [ -n "$_fb_w" ] && [ "$_fb_w" -le 800 ] 2>/dev/null; then
    _dpi_target=120
elif [ -n "$_fb_w" ] && [ "$_fb_w" -lt 1200 ] 2>/dev/null; then
    _dpi_target=145
else
    _dpi_target=150
fi
export QT_QPA_PLATFORM="kindle:debug:logicaldpitarget=${UMR_DPI_TARGET:-$_dpi_target}"
export QT_QPA_FONTDIR="$BASE/fonts"
export SSL_CERT_FILE="$BASE/certs/cacert.pem"
# Timestamps in every line of umr.log: the interesting part of a run is always the order and the
# time between the launcher, the plugin and the app.
export QT_MESSAGE_PATTERN="%{time hh:mm:ss.zzz} %{message}"
# UMR_PROFILE adds the app's startup laps and "GUI stall" lines (a blocked gui thread is why the
# first frame can be late); drop it once the start is sorted out.
export UMR_PROFILE=1
export HOME=/mnt/us
cd "$BASE" || exit 1

if [ "$FRAMEWORK_UP" = 1 ]; then
    echo "--- framework up: taking the panel away from the Amazon UI $(date)"
    # the frame to show again on exit, like KOReader does
    cat /dev/fb0 > "$FB_DUMP" 2>/dev/null
    # the status bar is the clock that repaints over the app (and the only thing that does)
    lipc-set-prop com.lab126.pillow disableEnablePillow disable 2>&1
    # powerd must not sleep the device on its idle timer while the reader runs: the reader takes the
    # touch panel, so powerd sees no activity and its own screensaver would grab the panel mid-book
    # (the Amazon UI flashing over the app, then a black screen). Sleeping is the app's business -
    # the power button it handles and the standbyWhenIdle setting.
    lipc-set-prop com.lab126.powerd preventScreenSaver 1 2>&1
    # the services that hold RAM and would draw
    for job in $TOGGLED_SERVICES; do
        if initctl status $job >/dev/null 2>&1; then
            stop "$job" 2>/dev/null && SERVICES_STOPPED="$SERVICES_STOPPED $job"
        fi
    done
    # USB mass storage must not grab the volume while the app runs
    if pidof volumd >/dev/null 2>&1; then
        killall -STOP volumd 2>/dev/null && VOLUMD_STOPPED=1
    fi
    diag "with the framework up"
else
    if [ "${FORCE_STOP_UI:-0}" != 1 ] && usb_gadget_up; then
        echo "--- USB network is up: stopping the UI would detach the gadget, not doing it"
        lipc-set-prop com.lab126.pillow disableEnablePillow disable 2>&1
    else
        diag "before stopping the UI"
        stop_ui_job
        hold_light
        diag "after stopping the UI"
        revive_wifi
        # The framework can come back while the network is revived; check right before taking the
        # screen over.
        st=$(status lab126 2>&1)
        echo "--- lab126 before the app: $st"
        if echo "$st" | grep -q 'start/running'; then
            echo "--- lab126 is back, stopping it again"
            stop lab126
            sleep 2
            echo "--- lab126 now: $(status lab126 2>&1)"
        fi
    fi
fi

echo "=== starting $APP (pid $$) $(date)"
if [ "$APP" = "painttest" ]; then
    "$BASE/bin/painttest"
else
    "$BASE/bin/UltimateMangaReader"
fi
echo "=== $APP exited $? $(date)"

restore_ui
