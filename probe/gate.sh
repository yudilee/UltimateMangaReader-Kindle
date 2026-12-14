#!/bin/sh
# kindlegat - display + touch gate launcher.
#
# Facts learned on this device (PW5, FW 5.19.2):
#   * /etc/init.d/framework does NOT exist here; the UI is the upstart job `lab126`
#     (`status lab126` -> "lab126 start/running").
#   * KUAL's action runs as a child of that job, so stopping it kills KUAL; the worker
#     therefore re-execs itself with setsid before touching anything.
DIR=/mnt/us/extensions/kindleprobe
LOG="$DIR/gate.log"

if [ "$1" != "run" ]; then
    echo "=== launcher $(date)" >> "$LOG"
    if command -v setsid > /dev/null 2>&1; then
        setsid sh "$0" run >> "$LOG" 2>&1 < /dev/null &
    else
        nohup sh "$0" run >> "$LOG" 2>&1 < /dev/null &
    fi
    echo "=== detached (pid $!) ===" >> "$LOG"
    exit 0
fi

fw_stop() {
    for job in lab126 lab126_gui framework; do
        if status $job 2>/dev/null | grep -q start/running; then
            echo "stopping upstart job: $job"
            stop $job 2>&1
            return
        fi
    done
    if [ -x /etc/init.d/framework ]; then
        /etc/init.d/framework stop 2>&1
    else
        echo "no known way to stop the UI"
    fi
}

fw_start() {
    for job in lab126 lab126_gui framework; do
        if status $job 2>/dev/null | grep -q stop/; then
            echo "starting upstart job: $job"
            start $job 2>&1
            return
        fi
    done
    if [ -x /etc/init.d/framework ]; then
        /etc/init.d/framework start 2>&1
    fi
}

{
    echo "=== gate run start $(date)"
    echo "--- id: $(id)"
    trap 'fw_start; lipc-set-prop com.lab126.powerd preventScreenSaver 0 2>&1; echo "--- trap: UI restored $(date)"' EXIT INT TERM

    lipc-set-prop com.lab126.powerd preventScreenSaver 1 2>&1
    echo "--- stopping UI $(date)"
    fw_stop
    sleep 4
    echo "--- status after stop: $(status lab126 2>&1)"
    echo "--- running gate, 90 s to tap the circle"
    "$DIR/bin/gate" 90
    echo "--- gate rc=$?"
    echo "--- restarting UI $(date)"
    fw_start
    lipc-set-prop com.lab126.powerd preventScreenSaver 0 2>&1
    echo "=== gate run done $(date)"
} >> "$LOG" 2>&1

sync
exit 0
