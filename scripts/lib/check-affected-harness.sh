# shellcheck shell=bash

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  printf 'scripts/lib/check-affected-harness.sh is sourced-only\n' >&2
  exit 2
fi

check_affected_args=()
check_stubs=(check-shell-portability check-changelog-fragments check-stale-base-overlap affected-tests
  check-spoke-plugin-root check-as-of-recheck check-cost-figures check-cross-plugin-source-drift
  check-org-repo-tokens check-plugin-imports check-token-literals check-changelog-parity
  check-changed-skills check-comment-hygiene)

write_check_stubs() {
  local dir="$1" s var
  shift
  for s in "${check_stubs[@]}" "$@"; do
    var="STUB_$(printf '%s' "$s" | tr 'a-z-' 'A-Z_')"
    printf "#!/usr/bin/env bash\necho \"%s ran: \$*\" >&2\nexit \"\${%s:-0}\"\n" "$s" "$var" >"$dir/$s.sh"
    chmod +x "$dir/$s.sh"
  done
}

commit_all() { git_test_config "$1" add -A && git_test_config "$1" commit -q -m "$2"; }

run() {
  local -a envs=()
  while [[ "$1" != -- ]]; do
    envs+=("$1")
    shift
  done
  shift
  RC=0
  OUT="$(cd "${repo:?}" && env ${envs[@]+"${envs[@]}"} bash scripts/check-affected.sh \
    ${check_affected_args[@]+"${check_affected_args[@]}"} "$@" 2>"${tmp:?}/err")" || RC=$?
  ERR="$(cat "$tmp/err")"
}

check() {
  if eval "$2"; then ok "$1"; else bad "$1" "rc=$RC out=$OUT err=$ERR"; fi
}
