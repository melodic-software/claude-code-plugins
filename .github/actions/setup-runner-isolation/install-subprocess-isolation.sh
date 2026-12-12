#!/usr/bin/env bash
# shellcheck disable=SC2310 # helper functions intentionally control retry loops under set -e
set -euo pipefail

have() { command -v bwrap >/dev/null && command -v socat >/dev/null; }
deadline=$((SECONDS + ${BUDGET_SECONDS:-540}))
left() {
  local remaining=$((deadline - SECONDS))
  echo $((remaining < $1 ? remaining : $1))
}
apt_get() {
  local secs
  secs=$(left 180)
  [[ "$secs" -gt 0 ]] || return 1
  sudo timeout -k 2 "$secs" apt-get -o DPkg::Lock::Timeout=60 "$@"
}
apt_install() { apt_get install -y --no-install-recommends bubblewrap socat; }
repair() {
  local secs
  secs=$(left 40)
  [[ "$secs" -gt 0 ]] || return 0
  sudo timeout -k 2 "$secs" dpkg --configure -a || true
}

have || apt_install || repair
for i in 1 2 3; do
  have && break
  [[ "$SECONDS" -lt "$deadline" ]] || break
  apt_get update -qq && apt_install && break
  echo "apt-get attempt $i failed or timed out"
  repair
  if [[ "$i" -lt 3 ]] && [[ $((deadline - SECONDS)) -gt $((i * 10)) ]]; then
    sleep $((i * 10))
  fi
done

if [[ -f /proc/sys/kernel/apparmor_restrict_unprivileged_userns ]]; then
  sudo sysctl -w kernel.apparmor_restrict_unprivileged_userns=0
fi
if ! have; then
  echo "::error::bubblewrap or socat is not installed; Claude Code cannot scrub its subprocess environment"
  exit 1
fi
