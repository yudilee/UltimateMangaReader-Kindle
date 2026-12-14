#!/bin/sh
# Talk to the Kindle without unplugging it.
#
#   ./kindle-ssh.sh                 -> interactive shell
#   ./kindle-ssh.sh 'command'       -> run a command
#   ./kindle-ssh.sh -put LOCAL DEST -> copy a file to the Kindle
#   ./kindle-ssh.sh -get SRC LOCAL  -> copy a file from the Kindle
#
# Two transports, tried in order unless KINDLE_IP is set:
#   cable  192.168.15.244  (usbnetlite gadget; works even with the framework stopped)
#   wifi   192.168.1.19    (lease seen on this network; needs the radio up)
KEY=${KEY:-$HOME/.ssh/kindle_usbnet}
OPTS="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=4 -o LogLevel=ERROR"

if [ -n "$KINDLE_IP" ]; then
    IP=$KINDLE_IP
else
    IP=
    for candidate in 192.168.15.244 192.168.1.19; do
        if ssh -o BatchMode=yes $OPTS -i "$KEY" "root@$candidate" true 2>/dev/null; then
            IP=$candidate
            break
        fi
    done
    if [ -z "$IP" ]; then
        echo "No Kindle reachable by key. Check the cable/USBNet toggle or the Wi-Fi lease," >&2
        echo "or pass KINDLE_IP=... . Key expected: $KEY" >&2
        exit 1
    fi
fi

case "$1" in
    # the shipped dropbear has no sftp-server, so OpenSSH's scp (SFTP by default) fails with
    # "scp: not found". Stream the bytes through the shell instead - it always works.
    -put)  shift; ssh $OPTS -i "$KEY" "root@$IP" "cat > '$2'" < "$1" ;;
    -get)  shift; ssh $OPTS -i "$KEY" "root@$IP" "cat '$1'" > "$2" ;;
    "")    exec ssh -t $OPTS -i "$KEY" "root@$IP" ;;
    *)     exec ssh $OPTS -i "$KEY" "root@$IP" "$*" ;;
esac
