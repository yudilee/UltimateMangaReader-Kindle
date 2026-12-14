#!/bin/sh
# UltimateMangaReader launcher for the Kindle (PW5, FW 5.19.x)
#
# Usage: run-umr.sh [reader|painttest]
#
# Two hard facts measured on the device:
#   * KUAL's action is a child of the upstart job lab126, so anything that stops the UI has to
#     re-exec itself through setsid first, or it dies with KUAL.
#   * stopping lab126 also takes wifid down: right after the stop, `ps` shows no wifid, wlan0
#     disappears, the default route is gone and lipc no longer knows com.lab126.wifid. The
#     reader then finds no network, shows its offline path and quits. So the radio is brought
#     back up explicitly after the stop.
BASE=/mnt/us/extensions/umr
LOG=/mnt/us/extensions/umr/umr.log
APP=${1:-reader}
# "reader-keepui" runs the app with the Amazon UI still alive: no radio teardown, no DHCP loss,
# nothing to revive. The framework may overpaint the panel, but it isolates the app from the
# network problem while that is still being sorted out.
STOP_UI=1
case "$APP" in
    *-keepui) STOP_UI=0; APP=${APP%-keepui} ;;
esac

if [ "$APP" != "run" ] && [ "$2" != "run" ]; then
    # One run per log: the old one is kept next to it (the app and the launcher write to the same file).
    [ -f "$LOG" ] && mv -f "$LOG" "$LOG.1"
    if command -v setsid > /dev/null 2>&1; then
        setsid sh "$0" "$APP" run >> "$LOG" 2>&1 < /dev/null &
    else
        nohup sh "$0" "$APP" run >> "$LOG" 2>&1 < /dev/null &
    fi
    exit 0
fi

restore_ui() {
    if [ "$STOP_UI" = 0 ]; then
        lipc-set-prop com.lab126.powerd preventScreenSaver 0 2>/dev/null || true
    else
        restore_light
    fi
    # Wipe the app's last frame before Amazon's UI returns. Without this the dead app's pixels stay
    # on the panel, look like a live dialog, and swallow every tap - tapping "Update" opened the
    # Kindle store because the touch went to the framework underneath.
    [ -x "$BASE/bin/fjclear" ] && "$BASE/bin/fjclear" -b > /dev/null 2>&1
    for job in lab126 lab126_gui; do
        if status $job 2>/dev/null | grep -q 'stop/'; then
            start $job 2>/dev/null
        fi
    done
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

# Stopping lab126 kills three things at once, all measured: wifid (so no radio), the DHCP lease
# (wlan0 comes back with no address) and the frontlight (the panel goes dark). So the launcher
# restores light first, then rebuilds the network stack job by job.

FL_NODE=/sys/class/backlight/fp9966-bl0/brightness
FL_MAX_NODE=/sys/class/backlight/fp9966-bl0/max_brightness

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


has_default_route() {
    awk 'NR>1 && $2=="00000000" {found=1} END {exit !found}' /proc/net/route 2>/dev/null
}

# DHCP comes back with an address but no default route on this firmware (measured: wlan0 has
# 192.168.1.19 while /proc/net/route has no 00000000 entry), so UMR's connectivity probe fails even
# though the link is up. Derive the gateway from the /24 the lease landed in and add the route.
add_default_route() {
    line=$(ifconfig wlan0 2>/dev/null | grep 'inet addr' | head -1)
    ip=$(echo "$line" | sed -n 's/.*inet addr:\([0-9.]*\).*/\1/p')
    [ -n "$ip" ] || { echo "--- no wlan0 address yet"; return 1; }
    gw=$(echo "$ip" | cut -d. -f1-3).1
    route add default gw "$gw" wlan0 2>&1 || ip route add default via "$gw" dev wlan0 2>&1
    sleep 1
    if has_default_route; then
        echo "--- default route via $gw added"
        return 0
    fi
    echo "--- could not add a default route via $gw"
    return 1
}

# Bring the radio back after the UI job was stopped. Order matters: the upstart job first (it owns
# the process), then the lipc switch, then the address and the route.
#
# The lease arrives without a route (measured), and a DHCP client that exits after the route was
# added can take it away again - which is how this wait once ran into its 60 s timeout while the
# route was already there. So: wait for the address, add the route, then check that it survived.
# The app brings the wifi up itself if this fails, so give up after ~25 s rather than leaving the
# panel frozen for a minute.
revive_wifi() {
    diag "before revive"
    echo "--- initctl list (jobs)"
    initctl list 2>/dev/null | head -40
    for job in wifid wifim wifis network netman; do
        if initctl status $job >/dev/null 2>&1; then
            echo "--- start $job: $(start $job 2>&1)"
        fi
    done
    lipc-set-prop com.lab126.cmd wirelessEnable 1 2>&1
    lipc-set-prop com.lab126.wifid enable 1 2>&1
    # the framework owns DHCP on this device, so ask the client directly
    ifconfig wlan0 up 2>&1
    if command -v dhcpcd > /dev/null 2>&1; then
        echo "--- dhcpcd wlan0: $(dhcpcd -t 10 wlan0 2>&1 | head -2)"
    elif command -v udhcpc > /dev/null 2>&1; then
        echo "--- udhcpc: $(udhcpc -i wlan0 -q -n -t 5 2>&1 | head -2)"
    else
        echo "--- no dhcp client found (dhcpcd/udhcpc)"
    fi

    i=0
    while [ $i -lt 15 ]; do
        ifconfig wlan0 2>/dev/null | grep -q 'inet addr' && break
        i=$((i + 1))
        sleep 1
    done
    echo "--- wlan0 address after ${i}s: $(ifconfig wlan0 2>/dev/null | sed -n 's/.*inet addr:\([0-9.]*\).*/\1/p' | head -1)"

    add_default_route
    i=0
    while [ $i -lt 10 ]; do
        if has_default_route; then
            echo "--- default route is there after ${i}s"
            diag "after revive"
            return 0
        fi
        i=$((i + 1))
        sleep 1
        [ $i -eq 5 ] && add_default_route
    done
    add_default_route && has_default_route && diag "after revive" && return 0
    echo "--- no default route, starting the app anyway (it brings the wifi up itself)"
    diag "after revive (failed)"
    return 1
}

trap restore_ui EXIT INT TERM

export LD_LIBRARY_PATH="$BASE/qt/lib:$BASE/lib"
export QT_PLUGIN_PATH="$BASE/plugins"
export QT_QPA_PLATFORM_PLUGIN_PATH="$BASE/plugins/platforms"
# logicaldpitarget=108 is what the Kobo build runs with: the app's sizes (src/sizes.h) are mm at 108
# dpi and Qt multiplies them by the device pixel ratio, which the plugin derives from the screen dpi
# (300) and the target (108). Without it the ratio is 1 and every fixed size stays ~2.8x too small
# next to the point sized fonts.
export QT_QPA_PLATFORM=kindle:debug:logicaldpitarget=108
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

# Stopping lab126 detaches an active USB network gadget (the host loses the device, and one launch
# left the Kindle wedged). Fall back to the mode that leaves the Amazon UI running instead, unless
# the caller insists (FORCE_STOP_UI=1).
usb_gadget_up() {
    for iface in usb0 rndis0 usb1; do
        [ -e "/sys/class/net/$iface" ] || continue
        [ "$(cat "/sys/class/net/$iface/operstate" 2>/dev/null)" = "up" ] && return 0
    done
    return 1
}

if [ "$STOP_UI" = 1 ] && [ "${FORCE_STOP_UI:-0}" != 1 ] && usb_gadget_up; then
    echo "--- USB network is up: not stopping the UI (that would detach the gadget)"
    STOP_UI=0
fi

if [ "$STOP_UI" = 1 ]; then
    diag "before stopping the UI"
    for job in lab126 lab126_gui; do
        if status $job 2>/dev/null | grep -q 'start/running'; then
            echo "--- stopping $job"
            stop $job
            break
        fi
    done
    sleep 4
    hold_light
    diag "after stopping the UI"
    revive_wifi

    # The framework can come back while the network is revived (a run started under a restarted
    # Amazon UI and painted underneath it: nothing appeared until the next tap). Check right before
    # taking the screen over, and once more stop it instead of sharing the panel with it.
    st=$(status lab126 2>&1)
    echo "--- lab126 before the app: $st"
    if echo "$st" | grep -q 'start/running'; then
        echo "--- lab126 is back, stopping it again"
        stop lab126
        sleep 2
        echo "--- lab126 now: $(status lab126 2>&1)"
    fi
else
    echo "--- keeping the Amazon UI running (no radio teardown)"
    lipc-set-prop com.lab126.powerd preventScreenSaver 1 2>/dev/null || true
    diag "with the UI still running"
fi

echo "=== starting $APP (pid $$) $(date)"
if [ "$APP" = "painttest" ]; then
    "$BASE/bin/painttest"
else
    "$BASE/bin/UltimateMangaReader"
fi
echo "=== $APP exited $? $(date)"

restore_ui
