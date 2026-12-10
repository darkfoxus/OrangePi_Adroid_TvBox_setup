WOL_RC="$RC_DIR/opi-wol.rc"
WOL_DIR="$DIR/modules/wol"

wol_build() {
  local hex="${TV_MAC//:/}" out="$WOL_DIR/wol.bin" esc
  [[ $hex =~ ^[0-9a-fA-F]{12}$ ]] || die "bad TV_MAC '$TV_MAC'"
  esc=$(sed 's/../\\x&/g' <<<"$hex")
  { printf '\xff\xff\xff\xff\xff\xff'
    for _ in $(seq 16); do printf '%b' "$esc"; done; } > "$out"
  [[ $(stat -c %s "$out") -eq 102 ]] || die "wol.bin wrong size"
}

wol_push() {
  wol_build
  a push "$WOL_DIR/wol.bin" "$REMOTE_DIR/wol.bin" >/dev/null
  a push "$WOL_DIR/device/opi-wol.sh" "$REMOTE_DIR/opi-wol.sh" >/dev/null
  a shell chmod 755 "$REMOTE_DIR/opi-wol.sh"
}

wol_apply()     { wol_push; info "Sending magic packet"; a shell sh "$REMOTE_DIR/opi-wol.sh"; }
wol_install()   { wol_push
                  a push "$WOL_DIR/device/opi-wol.rc" "$WOL_RC" >/dev/null
                  a shell chmod 644 "$WOL_RC"; info "wol: installed"; }
wol_uninstall() { a shell rm -f "$WOL_RC" "$REMOTE_DIR/opi-wol.sh" "$REMOTE_DIR/wol.bin"; info "wol: removed"; }
wol_status()    { if a shell "[ -f $WOL_RC ]"; then info "wol: installed"; else info "wol: not installed"; fi; }