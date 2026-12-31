# shellcheck shell=bash
# Sourced by the scripts that run in the SDK's container: gives it multicast, and the Avahi daemon the SDK relies on.
ip link set eth0 multicast on
mkdir -p /run/dbus
dbus-daemon --system --fork
avahi-daemon --daemonize --no-drop-root --no-chroot >/dev/null 2>&1
# Until the IPv6 address is usable.
while ip -6 addr show eth0 | grep -q tentative; do sleep 0.2; done
sleep 1
