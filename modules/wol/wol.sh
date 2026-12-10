# Sourced by opi.sh. Expects from .env: TV_MAC, TV_IP.
# connect, remount and reboot are handled by opi.sh, not here.

WOL_DIR="$DIR/modules/wol"
WOL_RC="$RC_DIR/opi-wol.rc"
WOL_LOG="$REMOTE_DIR/opi-wol.log"

# Build the magic packet (6 x ff, then the MAC 16 times) and the box-side config
wol_build() {
  require TV_MAC TV_IP
  local hex="${TV_MAC//:/}" out="$WOL_DIR/wol.bin" esc
  [[ $hex =~ ^[0-9a-fA-F]{12}$ ]] || die "bad TV_MAC '$TV_MAC' (use aa:bb:cc:dd:ee:ff)"
  [[ $TV_IP =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "bad TV_IP '$TV_IP'"
  esc=$(sed 's/../\\x&/g' <<<"$hex")
  { printf '\xff\xff\xff\xff\xff\xff'
    for _ in $(seq 16); do printf '%b' "$esc"; done; } > "$out"
  [[ $(stat -c %s "$out") -eq 102 ]] || die "wol.bin wrong size"
  printf 'TV_IP=%s\nTV_MAC=%s\n' "$TV_IP" "$TV_MAC" > "$WOL_DIR/wol.conf"
}

wol_push() {
  wol_build
  a push "$WOL_DIR/wol.bin" "$REMOTE_DIR/wol.bin" >/dev/null
  a push "$WOL_DIR/wol.conf" "$REMOTE_DIR/wol.conf" >/dev/null
  a push "$WOL_DIR/device/opi-wol.sh" "$REMOTE_DIR/opi-wol.sh" >/dev/null
  a shell chmod 755 "$REMOTE_DIR/opi-wol.sh"
}

wol_apply() {
  wol_push
  info "Sending magic packet to $TV_IP ($TV_MAC), takes ~10s"
  a shell sh "$REMOTE_DIR/opi-wol.sh"
  a shell cat "$WOL_LOG"
}

wol_install() {
  wol_push
  a push "$WOL_DIR/device/opi-wol.rc" "$WOL_RC" >/dev/null
  a shell chmod 644 "$WOL_RC"
  info "wol: installed ($TV_IP, $TV_MAC)"
}

wol_uninstall() {
  a shell rm -f "$WOL_RC" "$REMOTE_DIR/opi-wol.sh" "$REMOTE_DIR/wol.bin" \
                "$REMOTE_DIR/wol.conf" "$WOL_LOG"
  info "wol: removed"
}

wol_status() {
  if a shell "[ -f $WOL_RC ]"; then info "wol: installed"; else info "wol: not installed"; fi
  if a shell "[ -f $WOL_LOG ]"; then info "Last run:"; a shell cat "$WOL_LOG"; fi
}