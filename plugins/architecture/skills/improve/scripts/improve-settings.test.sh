#!/usr/bin/env bash
set -euo pipefail
shopt -s inherit_errexit

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
SUT="$SCRIPT_DIR/improve-settings.mjs"
command -v node >/dev/null 2>&1 || {
  echo "node is required" >&2
  exit 2
}

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

failed=0
settings=""
read_settings() {
  settings="$(node "$SUT" --repo "$@")" || settings=""
}
check() {
  local name="$1" expected="$2" projection="$3"
  local actual
  actual="$(printf '%s' "$settings" | node -e '
    let text = "";
    process.stdin.on("data", (chunk) => { text += chunk; });
    process.stdin.on("end", () => {
      const r = JSON.parse(text);
      process.stdout.write(JSON.stringify(eval(process.argv[1])));
    });' "$projection")" || actual="(the script failed)"
  if [[ "$actual" == "$expected" ]]; then
    echo "ok: $name"
  else
    echo "FAIL: $name" >&2
    printf '  expected: %s\n  actual:   %s\n' "$expected" "$actual" >&2
    failed=1
  fi
}

repo_with() {
  local dir="$work/$1"
  mkdir -p "$dir/docs/conventions"
  printf '%s\n' "$dir"
}

empty="$(repo_with empty)"
read_settings "$empty"
check "with no file, the threshold admits every band" '"Speculative"' 'r.values.unattended_min_badge'
check "with no file, the scan reads the newest 100 commits" '100' 'r.values.history_commits'
check "with no file, bot authors are left out" '["[bot]"]' 'r.values.exclude_authors'
check "with no file, every value is the default's" '"defaults"' 'r.source.unattended_min_badge'
check "with no file, nothing is reported" '[]' 'r.errors'

team="$(repo_with team)"
cat >"$team/docs/conventions/architecture.yaml" <<'YAML'
improve:
  unattended_min_badge: Strong
  history_commits: 250
  exclude_authors:
    - "release-bot"
YAML
read_settings "$team"
check "the team file sets the threshold" '"Strong"' 'r.values.unattended_min_badge'
check "the team file sets the history window" '250' 'r.values.history_commits'
check "a team list replaces the default list" '["release-bot"]' 'r.values.exclude_authors'
check "the source names the team layer" '"team"' 'r.source.history_commits'
read_settings "$team" --no-config
check "--no-config skips the team file" '"Speculative"' 'r.values.unattended_min_badge'

local_repo="$(repo_with personal)"
cp "$team/docs/conventions/architecture.yaml" "$local_repo/docs/conventions/architecture.yaml"
cat >"$local_repo/docs/conventions/architecture.local.yaml" <<'YAML'
improve:
  unattended_min_badge: Worth exploring
YAML
read_settings "$local_repo"
check "the personal file beats the team file" '"Worth exploring"' 'r.values.unattended_min_badge'
check "a key the personal file leaves out keeps the team value" '250' 'r.values.history_commits'

moved="$(repo_with moved)"
mkdir -p "$moved/conventions"
printf 'improve:\n  history_commits: 40\n' >"$moved/conventions/architecture.yaml"
read_settings "$moved" --home conventions
check "--home names the convention home" '40' 'r.values.history_commits'

bad="$(repo_with bad)"
printf 'improve:\n  unattended_min_badge: Excellent\n  history_commits: 0\n' >"$bad/docs/conventions/architecture.yaml"
read_settings "$bad"
check "a badge outside the three bands falls back to the default" '"Speculative"' 'r.values.unattended_min_badge'
check "a history window below 1 falls back to the default" '100' 'r.values.history_commits'
check "each rejected value is reported" '2' 'r.errors.length'

other="$(repo_with other)"
printf 'verification: standard\nlayout:\n  min_revs: 0\n' >"$other/docs/conventions/architecture.yaml"
read_settings "$other"
check "an error in another key's settings is not this skill's to report" '[]' 'r.errors'

code=0
node "$SUT" --unknown >/dev/null 2>&1 || code=$?
if [[ "$code" == 2 ]]; then
  echo "ok: an unknown argument exits 2"
else
  echo "FAIL: an unknown argument exited $code, not 2" >&2
  failed=1
fi

exit "$failed"
