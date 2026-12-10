#!/system/bin/sh
# Runs on the box as root. Waits for the network, then sends the TV's magic packet.
# Android's nc can't broadcast, so the TV's MAC is pinned in the ARP table
# and the packet is sent to the TV's IP directly.
D=/data/local/tmp
PKT=$D/wol.bin
LOG=$D/opi-wol.log
. $D/wol.conf                     # TV_IP, TV_MAC

# Wait up to 120s until the box has a route to the TV
i=0; R=
while [ $i -lt 240 ]; do
  R=$(ip -4 route get "$TV_IP" 2>/dev/null)
  echo "$R" | grep -q ' dev ' && break
  sleep 0.5
  i=$((i+1))
done
echo "$R" | grep -q ' dev ' || { echo "$(date) no route to $TV_IP after 120s, gave up" > "$LOG"; exit 1; }
echo "$R" | grep -q ' via ' && { echo "$(date) $TV_IP is not on the local network" > "$LOG"; exit 1; }
DEV=$(echo "$R" | sed -n 's/.* dev \([^ ]*\).*/\1/p')

# A TV in standby doesn't answer ARP, so tell the kernel its MAC directly
ip neigh replace "$TV_IP" lladdr "$TV_MAC" dev "$DEV" nud permanent >> /dev/null 2>&1

echo "$(date) sending to $TV_IP ($TV_MAC) via $DEV" > "$LOG"
ip neigh show "$TV_IP" >> "$LOG" 2>&1
for n in 1 2 3; do
  nc -u -w1 "$TV_IP" 9 < "$PKT" >> "$LOG" 2>&1
  echo "attempt $n: exit $?" >> "$LOG"
  sleep 3
done
echo "$(date) done" >> "$LOG"