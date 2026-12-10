# Sourced by opi.sh. Expects from .env: CONNECTOR, and HDMI_MODE (unless a mode is passed).
# connect, remount and reboot are handled by opi.sh, not here.

HDMI_DIR="$DIR/modules/hdmi"
EDID_DIR="$HDMI_DIR/edid"
RC_PATH="$RC_DIR/opi-edid.rc"

# Mode comes from the argument, otherwise from HDMI_MODE in .env
hdmi_mode() {
  local m="${1:-${HDMI_MODE:-}}"
  [[ -n $m ]] || die "pass a mode (720p60 | 1080p60) or set HDMI_MODE in $ENV_FILE"
  dtd_for "$m" >/dev/null || exit 1
  echo "$m"
}

dtd_for() {
  case "$1" in
    720p60)  echo 011d007251d01e206e28550006442100001e ;;
    1080p60) echo 023a801871382d40582c4500c48e2100001e ;;
    *) die "unknown mode '$1' (use 720p60 or 1080p60)" ;;
  esac
}

edid_file() { echo "$EDID_DIR/tv-$1.edid"; }

hdmi_capture() {
  require CONNECTOR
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

hdmi_build() {
  local mode src="$EDID_DIR/original.edid" out sum cs
  mode="$(hdmi_mode "${1:-}")"
  [[ -f $src ]] || die "run './opi.sh hdmi capture' first"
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

hdmi_push() {
  local mode="$1" f
  f="$(edid_file "$mode")"
  hdmi_build "$mode"
  a push "$f" "$REMOTE_DIR/edid-override.bin" >/dev/null
  a push "$HDMI_DIR/device/opi-edid.sh" "$REMOTE_DIR/opi-edid.sh" >/dev/null
  a shell chmod 755 "$REMOTE_DIR/opi-edid.sh"
}

hdmi_apply() {
  local mode; mode="$(hdmi_mode "${1:-}")"
  hdmi_push "$mode"
  info "Applying $mode now"
  a shell sh "$REMOTE_DIR/opi-edid.sh"
  sleep 2
  hdmi_status
}

hdmi_install() {
  local mode; mode="$(hdmi_mode "${1:-}")"
  hdmi_push "$mode"
  a push "$HDMI_DIR/device/opi-edid.rc" "$RC_PATH" >/dev/null
  a shell chmod 644 "$RC_PATH"
  info "hdmi: installed ($mode)"
}

hdmi_uninstall() {
  a shell rm -f "$RC_PATH" "$REMOTE_DIR/opi-edid.sh" "$REMOTE_DIR/edid-override.bin"
  info "hdmi: removed"
}

hdmi_status() {
  info "Active HDMI mode"
  a shell 'grep -A2 "mode info" /sys/class/hdmi/hdmi/attr/hdmi_source' | tail -n 1
  if a shell "[ -f $RC_PATH ]"; then info "hdmi: installed"
  else info "hdmi: not installed"; fi
}

