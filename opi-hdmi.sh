#!/usr/bin/env bash
# Force an HDMI mode on an Allwinner Android box (tested: Orange Pi 4 Pro, A733)
# by overriding the EDID at boot. Needs adb and a rootable (userdebug) image.
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOST="${OPI_HOST:-}"
PORT="${OPI_PORT:-5555}"
EDID_DIR="${EDID_DIR:-$DIR/edid}"
CONNECTOR="${CONNECTOR:-card0-HDMI-A-1}"
REMOTE_DIR=/data/local/tmp
RC_PATH=/vendor/etc/init/opi-edid.rc

die()  { echo "error: $*" >&2; exit 1; }
info() { echo "==> $*"; }
a()    { adb -s "$HOST:$PORT" "$@"; }

usage() {
  cat <<EOF
Usage: OPI_HOST=<box-ip> $0 <command> [mode]

Commands:
  capture            Save the TV's EDID to $EDID_DIR/original.edid
  build <mode>       Create an EDID preferring <mode> (720p60 | 1080p60)
  apply <mode>       Load it live now (lost on reboot)
  install <mode>     Make it load at every boot (remounts, reboots the box)
  uninstall          Remove the boot service and stored files
  status             Show the active HDMI mode and install state

Environment: OPI_HOST (required), OPI_PORT (5555), EDID_DIR, CONNECTOR
EOF
  exit 1
}

connect() {
  [[ -n $HOST ]] || die "set OPI_HOST to the box's IP address"
  adb connect "$HOST:$PORT" >/dev/null
  a root >/dev/null 2>&1 || true
  sleep 3
  adb connect "$HOST:$PORT" >/dev/null
  timeout 30 adb -s "$HOST:$PORT" wait-for-device || die "cannot reach $HOST:$PORT"
}

dtd_for() {
  case "$1" in
    720p60)  echo 011d007251d01e206e28550006442100001e ;;
    1080p60) echo 023a801871382d40582c4500c48e2100001e ;;
    *) die "unknown mode '$1' (use 720p60 or 1080p60)" ;;
  esac
}

edid_file() { echo "$EDID_DIR/tv-$1.edid"; }

cmd_capture() {
  connect
  mkdir -p "$EDID_DIR"
  info "Reading EDID from $CONNECTOR"
  a exec-out cat "/sys/class/drm/$CONNECTOR/edid" > "$EDID_DIR/original.edid"
  local size magic
  size=$(stat -c %s "$EDID_DIR/original.edid")
  magic=$(head -c 8 "$EDID_DIR/original.edid" | od -An -tx1 | tr -d ' \n')
  [[ $size -ge 128 && $magic == 00ffffffffffff00 ]] \
    || die "no valid EDID (is the TV connected and on?)"
  info "Saved $size bytes"
}

cmd_build() {
  local mode="${1:-}"; [[ -n $mode ]] || usage
  local src="$EDID_DIR/original.edid" out sum cs
  [[ -f $src ]] || die "run '$0 capture' first"
  out="$(edid_file "$mode")"
  cp "$src" "$out"

  # Replace the first detailed timing descriptor (bytes 54-71): the preferred mode.
  printf '%b' "$(dtd_for "$mode" | sed 's/../\\x&/g')" \
    | dd of="$out" bs=1 seek=54 conv=notrunc status=none

  # Fix the block-0 checksum (byte 127) so all 128 bytes sum to 0 mod 256.
  sum=$(head -c 127 "$out" | od -An -v -tu1 | awk '{for(i=1;i<=NF;i++)s+=$i} END{print s}')
  cs=$(( (256 - sum % 256) % 256 ))
  printf '%b' "\\x$(printf '%02x' "$cs")" | dd of="$out" bs=1 seek=127 conv=notrunc status=none
  info "Built $out"
}

push_files() {
  local mode="$1" f
  f="$(edid_file "$mode")"
  [[ -f $f ]] || cmd_build "$mode"
  a push "$f" "$REMOTE_DIR/edid-override.bin" >/dev/null
  a push "$DIR/device/opi-edid.sh" "$REMOTE_DIR/opi-edid.sh" >/dev/null
  a shell chmod 755 "$REMOTE_DIR/opi-edid.sh"
}

cmd_apply() {
  local mode="${1:-}"; [[ -n $mode ]] || usage
  connect
  push_files "$mode"
  info "Applying $mode now"
  a shell sh "$REMOTE_DIR/opi-edid.sh"
  sleep 2
  cmd_status
}

remount_rw() {
  local out
  out=$(a remount 2>&1) || true
  echo "$out"
  if grep -qi "reboot your device" <<<"$out"; then
    info "Overlay enabled, rebooting once and retrying"
    a reboot
    sleep 20
    connect
    a remount
  fi
}

cmd_install() {
  local mode="${1:-}"; [[ -n $mode ]] || usage
  connect
  push_files "$mode"
  remount_rw
  a push "$DIR/device/opi-edid.rc" "$RC_PATH" >/dev/null
  a shell chmod 644 "$RC_PATH"
  info "Installed. Rebooting; the box should come up in $mode."
  a reboot
}

cmd_uninstall() {
  connect
  remount_rw
  a shell rm -f "$RC_PATH" "$REMOTE_DIR/opi-edid.sh" "$REMOTE_DIR/edid-override.bin"
  info "Removed. Rebooting."
  a reboot
}

cmd_status() {
  connect
  info "Active HDMI mode"
  a shell 'grep -A2 "mode info" /sys/class/hdmi/hdmi/attr/hdmi_source' | tail -n 1
  if a shell "[ -f $RC_PATH ]"; then info "Boot service: installed"
  else info "Boot service: not installed"; fi
}

case "${1:-}" in
  capture)   cmd_capture ;;
  build)     cmd_build "${2:-}" ;;
  apply)     cmd_apply "${2:-}" ;;
  install)   cmd_install "${2:-}" ;;
  uninstall) cmd_uninstall ;;
  status)    cmd_status ;;
  *)         usage ;;
esac