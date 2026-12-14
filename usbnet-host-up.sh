#!/bin/sh
# Bring the host side of the Kindle's USB network up, once per cable plug.
#
# The Kindle side is toggled on the device: KUAL -> USBNetLite -> * Toggle USBNetwork *
# (do it with the cable UNPLUGGED, then plug in). The Kindle then appears as an RNDIS gadget
# instead of a USB drive, and it expects the host to be 192.168.15.100/24.
#
# Run me with sudo:  sudo ~/dev/kindle-umr/usbnet-host-up.sh
set -e

# sudo resets HOME to /root; the key belongs to the invoking user
if [ -n "$SUDO_USER" ]; then
    REAL_HOME=$(getent passwd "$SUDO_USER" | cut -d: -f6)
else
    REAL_HOME=$HOME
fi
KEY="$REAL_HOME/.ssh/kindle_usbnet"

IFACE=$(for d in /sys/class/net/*; do
    name=$(basename "$d")
    case "$name" in lo|wlp*|br-*|docker*|veth*|tailscale*|zt*) continue ;; esac
    drv=$(basename "$(readlink -f "$d/device/driver" 2>/dev/null)" 2>/dev/null || true)
    case "$drv" in rndis_host|cdc_ether|cdc_ncm|usbnet) echo "$name" ;; esac
done | head -1)

if [ -z "$IFACE" ]; then
    echo "No USB network interface found."
    echo "Toggle USBNetwork on the Kindle first (KUAL -> USBNetLite), then plug the cable in."
    echo "Current interfaces:"
    for d in /sys/class/net/*; do
        name=$(basename "$d")
        [ "$name" = "lo" ] && continue
        printf '  %-12s driver=%s\n' "$name" "$(basename "$(readlink -f "$d/device/driver" 2>/dev/null)" 2>/dev/null || echo none)"
    done
    exit 1
fi

echo "Kindle USB interface: $IFACE ($(basename "$(readlink -f /sys/class/net/$IFACE/device/driver)") )"
if command -v nmcli > /dev/null 2>&1; then
    # NetworkManager drops a manually added address when the gadget is re-plugged
    if ! nmcli -t -f NAME con show | grep -qx kindle-usb; then
        nmcli con add type ethernet ifname "$IFACE" con-name kindle-usb \
            ipv4.method manual ipv4.addresses 192.168.15.100/24 > /dev/null
    else
        nmcli con mod kindle-usb ifname "$IFACE" > /dev/null
    fi
    nmcli con up kindle-usb > /dev/null
else
    ip addr flush dev "$IFACE" 2>/dev/null || true
    ip addr add 192.168.15.100/24 dev "$IFACE"
    ip link set "$IFACE" up
fi
sleep 1
echo "host: $(ip -4 addr show dev "$IFACE" | awk '/inet /{print $2}')"

i=0
while [ $i -lt 20 ]; do
    if ping -c1 -W1 192.168.15.244 >/dev/null 2>&1; then
        echo "Kindle answers at 192.168.15.244 after ${i}s"
        [ -f "$KEY" ] && chmod 600 "$KEY"
        if ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5 \
               -o BatchMode=yes -o LogLevel=ERROR -i "$KEY" root@192.168.15.244 'uname -s; id'; then
            echo "key login OK - ~/dev/kindle-umr/kindle-ssh.sh is usable"
        else
            echo "key login refused; dropbear runs with -H /mnt/us, so the public key must be"
            echo "appended to /mnt/us/.ssh/authorized_keys on the Kindle."
        fi
        exit 0
    fi
    i=$((i + 1))
    sleep 1
done

echo "The interface is up but the Kindle did not answer on 192.168.15.244."
echo "Check on the device: KUAL -> USBNetLite -> USBNetwork Status (should say USB Net)."
exit 1
