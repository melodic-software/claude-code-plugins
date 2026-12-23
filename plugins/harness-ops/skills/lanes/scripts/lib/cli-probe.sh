# Sourced by lane-launcher.sh and restart-consumer.sh: CLI version floor, bounded calls, schedule text.
# shellcheck shell=bash

PERMISSION_PROMPTS_MIN_VERSION="2.1.259"

# awk component compare, not `sort -V`: POSIX sort has no -V.
# https://pubs.opengroup.org/onlinepubs/9799919799/utilities/sort.html
version_at_least() {
  [[ "$1" =~ ^[0-9]+(\.[0-9]+)*$ ]] || return 1
  awk -F. -v a="$1" -v b="$2" 'BEGIN {
    na = split(a, x, "."); nb = split(b, y, ".")
    n = (na > nb ? na : nb)
    for (i = 1; i <= n; i++) {
      av = (i <= na ? x[i] + 0 : 0); bv = (i <= nb ? y[i] + 0 : 0)
      if (av > bv) exit 0
      if (av < bv) exit 1
    }
    exit 0
  }' 2>/dev/null
}

has_permission_prompts_flag() { version_at_least "$1" "$PERMISSION_PROMPTS_MIN_VERSION"; }

kill_after_timeout() {
  local candidate
  for candidate in timeout gtimeout; do
    if command -v "$candidate" >/dev/null 2>&1 &&
      grep -Fq -- '--kill-after' < <("$candidate" --help 2>&1); then
      printf '%s' "$candidate"
      return 0
    fi
  done
}

cron_expression() {
  if (($1 < 60 && 60 % $1 == 0)); then
    printf '*/%s * * * *' "$1"
  elif (($1 % 60 == 0 && 24 % ($1 / 60) == 0)); then
    printf '0 */%s * * *' "$(($1 / 60))"
  else
    return 1
  fi
}

timer_advice() {
  printf 'cron cannot run every %s minutes; use a systemd --user timer with OnUnitActiveSec=%smin or a launchd StartInterval of %s running %s' \
    "$1" "$1" "$(($1 * 60))" "$2"
}
