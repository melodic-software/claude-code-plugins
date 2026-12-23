#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=github-remote.sh
source "$SCRIPT_DIR/github-remote.sh"

# shellcheck source=test-helpers.sh
source "$SCRIPT_DIR/test-helpers.sh"

expect() {
  local label="$1" reader="$2" url="$3" want="$4" got rc=0
  got="$("$reader" "$url")" || rc=$?
  if [[ "$want" == "-" ]]; then
    if [[ $rc -ne 0 && -z "$got" ]]; then pass "$label fails: $url"; else fail "$label should fail: $url" "got '$got'"; fi
  elif [[ $rc -eq 0 && "$got" == "$want" ]]; then
    pass "$label: $url"
  else
    fail "$label: $url" "wanted '$want' got '$got' (rc $rc)"
  fi
}
expect_path() { expect path github_remote_path "$@"; }
expect_name() { expect name github_repo_name "$@"; }

for url in \
  "https://github.com/owner/repo.git" \
  "https://github.com/owner/repo" \
  "https://github.com/owner/repo/" \
  "git@github.com:owner/repo.git" \
  "ssh://git@github.com/owner/repo.git" \
  "https://user:token@github.com/owner/repo.git" \
  "https://GitHub.COM/owner/repo.git" \
  "https://www.github.com/owner/repo.git" \
  "https://github.com:443/owner/repo.git" \
  "https://github.com:/owner/repo.git" \
  "ssh://git@github.com:22/owner/repo.git" \
  "https://github.com//owner/repo.git" \
  "git@github.com:/owner/repo.git"; do
  expect_path "$url" "owner/repo"
  expect_name "$url" "repo"
done

expect_path "https://github.com/owner/repo/tree/main" "owner/repo/tree/main"
expect_name "https://github.com/owner/repo/tree/main" "repo"

expect_path "https://github.com/owner" "owner"
expect_name "https://github.com/owner" "-"
expect_name "https://github.com/owner/" "-"

expect_name "https://github.com///owner/repo" "repo"

for url in \
  "" \
  "unknown" \
  "https://evilgithub.com/owner/repo.git" \
  "https://github.com.evil.example/owner/repo.git" \
  "https://api.github.com/owner/repo.git" \
  "https://gitlab.example/acme/repo.git" \
  "https://evil.example/github.com/owner/repo.git" \
  "git@evil.example:github.com/owner/repo.git" \
  "https://github.com:evil/owner/repo.git" \
  "https://github.com:8a/owner/repo.git" \
  "file:///srv/git/github.com/owner/repo.git" \
  "file://github.com/owner/repo.git" \
  "/srv/git/github.com/owner/repo.git" \
  "../github.com/owner/repo" \
  "github.com/owner/repo" \
  "github.com"; do
  expect_path "$url" "-"
  expect_name "$url" "-"
done

shopt -u nocasematch
github_remote_path "https://GITHUB.com/o/r" >/dev/null
if shopt -q nocasematch; then fail "nocasematch left on" "it was off before the call"; else pass "nocasematch restored off"; fi
shopt -s nocasematch
github_remote_path "https://GITHUB.com/o/r" >/dev/null
if shopt -q nocasematch; then pass "nocasematch restored on"; else fail "nocasematch left off" "it was on before the call"; fi
shopt -u nocasematch

finish_cases
