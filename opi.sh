#!/usr/bin/env bash
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# The only place the env file is read
ENV_FILE="${ENV_FILE:-$DIR/.env}"
[[ -f $ENV_FILE ]] || { echo "error: $ENV_FILE not found (cp .env.example .env)" >&2; exit 1; }
source "$ENV_FILE"

source "$DIR/lib/common.sh"
require OPI_HOST OPI_PORT          # needed by every command

MODULES=(hdmi wol)
for m in "${MODULES[@]}"; do source "$DIR/modules/$m/$m.sh"; done

usage() {
  cat <<EOF
Usage: $0 <hdmi|wol|all> <command> [args]    (settings from $ENV_FILE)
  hdmi: capture | build [mode] | apply [mode] | install [mode] | uninstall | status
  wol:  apply | install | uninstall | status
  all:  install | uninstall | status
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

if [[ $target == all ]]; then
  [[ $cmd =~ ^(install|uninstall|status)$ ]] || usage
  mods=("${MODULES[@]}")
else
  [[ " ${MODULES[*]} " == *" $target "* ]] || usage
  mods=("$target")
fi

if [[ $cmd == install || $cmd == uninstall ]]; then remount_rw; fi

for m in "${mods[@]}"; do run "$m" "$cmd" "$@"; done

# one reboot for the whole batch, only when the rc files changed
if [[ $cmd == install || $cmd == uninstall ]]; then info "Rebooting"; a reboot; fi