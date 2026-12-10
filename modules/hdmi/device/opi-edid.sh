#!/system/bin/sh
# Runs on the box as root. Loads the stored EDID and simulates a replug.
D=/sys/kernel/debug/dri/0/HDMI-A-1/edid_override
H=/sys/class/hdmi/hdmi/attr/hpd_mask
EDID=/data/local/tmp/edid-override.bin

i=0
while [ $i -lt 120 ]; do
  [ -e "$D" ] && [ -e "$H" ] && break
  sleep 0.5
  i=$((i+1))
done

cat "$EDID" > "$D"
echo 0x10 > "$H"
sleep 1
echo 0x0 > "$H"