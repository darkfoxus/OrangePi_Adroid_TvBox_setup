REMOTE_DIR=/data/local/tmp
RC_DIR=/vendor/etc/init

die()  { echo "error: $*" >&2; exit 1; }
info() { echo "==> $*"; }
a()    { adb -s "$OPI_HOST:$OPI_PORT" "$@"; }

# Usage: require VAR1 VAR2 ... (dies if any is empty or missing from the env file)
require() {
  local v
  for v in "$@"; do
    [[ -n ${!v:-} ]] || die "$v is not set in $ENV_FILE"
  done
}

connect() {
  adb connect "$OPI_HOST:$OPI_PORT" >/dev/null
  a root >/dev/null 2>&1 || true
  sleep 3
  adb connect "$OPI_HOST:$OPI_PORT" >/dev/null
  timeout 30 adb -s "$OPI_HOST:$OPI_PORT" wait-for-device || die "cannot reach $OPI_HOST:$OPI_PORT"
}

remount_rw() {
  local out
  out=$(a remount 2>&1) || true
  echo "$out"
  if grep -qi "reboot your device" <<<"$out"; then
    info "Overlay enabled, rebooting once and retrying"
    a reboot; sleep 20; connect; a remount
  fi
}