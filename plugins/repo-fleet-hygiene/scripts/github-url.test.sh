#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=github-url.sh
source "$SCRIPT_DIR/github-url.sh"

fails=0
check() {
  local name="$1" want="$2" got="$3"
  if [[ "$got" == "$want" ]]; then
    printf 'PASS: %s\n' "$name"
  else
    printf 'FAIL: %s (want %s, got %s)\n' "$name" "$want" "$got" >&2
    fails=1
  fi
}

for url in "https://GitHub.com/Acme/R" "https://user:tok@github.com/Acme/R.git/" \
  "ssh://git@github.com:22/Acme/R.git" "git@github.com:Acme/R.git" "git@github.com:Acme/R"; do
  parse_github_url "$url"
  check "$url is parsed" "0 github.com/acme/r Acme/R" "$? $PARSED_KEY $PARSED_SLUG"
done
for url in "" "/srv/git/r.git" "github.com/acme/r" "https://gitlab.com/acme/r" "https://github.com/acme/r/extra" \
  "https://github.com/acme"; do
  parse_github_url "$url"
  check "'$url' is rejected and clears the last result" "1  " "$? $PARSED_KEY $PARSED_SLUG"
done

exit "$fails"
