#!/system/bin/sh
# Runs on the box as root. Waits for a LAN address, then sends the TV's magic packet.
PKT=/data/local/tmp/wol.bin
BCAST=192.168.2.255

i=0
while [ $i -lt 240 ]; do
  ip -4 addr show 2>/dev/null | grep -q 'inet 192\.168\.2\.' && break
  sleep 0.5
  i=$((i+1))
done

# TV may still be settling or miss one: send 3 times
for n in 1 2 3; do
  nc -u -w1 "$BCAST" 9 < "$PKT"
  sleep 3
done