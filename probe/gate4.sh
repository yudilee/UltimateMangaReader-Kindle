#!/bin/sh
# kindlegat v4 - shape tap calibration launcher (UI stopped, 5 minutes to tap 4 shapes).
DIR=/mnt/us/extensions/kindleprobe
LOG="$DIR/gate4.log"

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
    [ -x /etc/init.d/framework ] && /etc/init.d/framework stop 2>&1
}

fw_start() {
    for job in lab126 lab126_gui framework; do
        if status $job 2>/dev/null | grep -q stop/; then
            echo "starting upstart job: $job"
            start $job 2>&1
            return
        fi
    done
    [ -x /etc/init.d/framework ] && /etc/init.d/framework start 2>&1
}

{
    echo "=== gate4 run start $(date)"
    trap 'fw_start; echo "--- trap: UI restored $(date)"' EXIT INT TERM
    fw_stop
    sleep 4
    echo "--- status after stop: $(status lab126 2>&1)"
    echo "--- running gate4: tap square, disk, X, hollow square"
    "$DIR/bin/gate4" 300
    echo "--- gate4 rc=$?"
    fw_start
    echo "=== gate4 run done $(date)"
} >> "$LOG" 2>&1

sync
exit 0
