#!/usr/bin/env bash
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# The only place the env file is read
ENV_FILE="${ENV_FILE:-$DIR/.env}"
[[ -f $ENV_FILE ]] || { echo "error: $ENV_FILE not found (cp .env.example .env)" >&2; exit 1; }
source "$ENV_FILE"

source "$DIR/lib/common.sh"
require OPI_HOST OPI_PORT          # needed by every command

MODULES=(hdmi wol obtainium)       # every module, loaded and callable by name
for m in "${MODULES[@]}"; do source "$DIR/modules/$m/$m.sh"; done

usage() {
  cat <<EOF
Usage: $0 <hdmi|wol|obtainium|all> <command> [args]    (settings from $ENV_FILE)
  hdmi:      capture | build [mode] | apply [mode] | install [mode] | uninstall | status
  wol:       apply | install | uninstall | status
  obtainium: setup | status
  all:       install | uninstall | status   (hdmi, wol and obtainium)
  mode: 720p60 | 1080p60, defaults to HDMI_MODE
EOF
  exit 1
}

target="${1:-}"; cmd="${2:-}"; [[ -n $target && -n $cmd ]] || usage
shift 2
connect

run() {  # run <module> <cmd> [args]
  local m="$1" c="$2"; shift 2
  declare -F "${m}_${c}" >/dev/null || die "$m has no command '$c'"
  "${m}_${c}" "$@"
}

# Decide which modules this run will touch
if [[ $target == all ]]; then
  # "all" only makes sense for commands every boot module has
  [[ $cmd =~ ^(install|uninstall|status)$ ]] || usage
  mods=("${BOOT_MODULES[@]}")
else
  # Pad both sides with spaces so "wol" can't match inside another name,
  # then check the target is one of the known modules
  [[ " ${MODULES[*]} " == *" $target "* ]] || usage
  mods=("$target")
fi

# Fail early, before touching the box: every selected module must define
# a function named <module>_<command> (e.g. wol_apply, hdmi_install).
# Without this, a typo would only fail after /vendor had been remounted.
for m in "${mods[@]}"; do
  declare -F "${m}_${cmd}" >/dev/null || die "$m has no command '$cmd'"
done

# install/uninstall write into /vendor/etc/init, which is read-only until remounted
if [[ $cmd == install || $cmd == uninstall ]]; then remount_rw; fi

# Run the command on each selected module (hdmi, wol, ...)
for m in "${mods[@]}"; do run "$m" "$cmd" "$@"; done

# Reboot once for the whole batch: the new .rc files only load at boot
if [[ $cmd == install || $cmd == uninstall ]]; then info "Rebooting"; a reboot; fi