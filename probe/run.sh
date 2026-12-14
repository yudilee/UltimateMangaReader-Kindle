#!/bin/sh
# kindleprobe - collect hardware facts into probe.log, read back over USB.
DIR=/mnt/us/extensions/kindleprobe
LOG="$DIR/probe.log"
{
    echo "=== kindleprobe $(date)"
    echo "--- id: $(id 2>&1)"
    echo "--- glibc symbols present:"
    strings /lib/libc.so.6 2>/dev/null | grep -o 'GLIBC_2\.[0-9]*' | sort -u | tail -4
    echo "--- ld-linux: $(ls /lib/ld-*.so* 2>/dev/null | head -2)"
    echo "--- full probe:"
    "$DIR/bin/probe"
    echo "=== exit=$?"
} > "$LOG" 2>&1
sync
