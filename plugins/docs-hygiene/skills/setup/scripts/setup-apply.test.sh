#!/usr/bin/env bash
# test-scope: plugins/docs-hygiene/lib/resolve-convention-home.sh plugins/docs-hygiene/.claude-plugin/plugin.json
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

settings() {
  awk '/^ *written_against: /{next} /^ *provenance:\r?$/{inblock=1;next} inblock&&/^ +[^ ]+: /{next} {inblock=0;print}' "$1"
}
SUT="$HERE/setup-apply.mjs"
READER="${HERE%/*/*/*}/lib/parse-concern-value.sh"
REL="docs/conventions/docs-hygiene.yaml"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

fails=0
ok() { printf 'ok   - %s\n' "$1"; }
bad() {
  printf 'FAIL - %s\n' "$1" >&2
  fails=$((fails + 1))
}
expect() {
  local label="$1"
  shift
  if "$@"; then ok "$label"; else bad "$label"; fi
}

repo_new() {
  local d
  d="$(mktemp -d "$TMP/repo.XXXXXX")" || exit 2
  git -C "$d" init -q
  printf '%s\n' "$d"
}

OUT=""
CODE=0
run() {
  local r="$1"
  shift
  OUT="$(node "$SUT" --root "$r" "$@" 2>&1)"
  CODE=$?
}
one_line() { [[ "$(printf '%s\n' "$OUT" | wc -l)" -eq 1 && "$OUT" != *"    at "* ]]; }

repo="$(repo_new)" || exit 2
f="$repo/$REL"
run "$repo" verification=standard
expect 'a fresh write exits 0' test "$CODE" -eq 0
expect 'the written value reads back as standard' test "$(bash "$READER" "$f" verification)" = standard
expect 'the new file holds one key line and the schema comment' test "$(settings "$f" | grep -vc '^#')" -eq 1
expect 'no other file is created' test "$(find "$repo" -path "$repo/.git" -prune -o -type f -print | wc -l)" -eq 1
expect 'no temp file is left behind' test -z "$(find "$repo/docs" -name '.*.tmp')"

before="$(cat "$f")"
run "$repo" verification=standard
expect 'an unchanged value reports already configured' test "$CODE" -eq 0 -a "$(cat "$f")" = "$before"
[[ "$OUT" == *"already configured"* ]] || bad 'already configured message'

repo="$(repo_new)" || exit 2
f="$repo/$REL"
mkdir -p "$repo/docs/conventions"
printf '# chosen by the docs team\nverification: light\n' >"$f"
run "$repo" verification=standard
expect 'a change to an existing file exits 3 without --yes' test "$CODE" -eq 3
if [[ "$OUT" == *"-verification: light"* && "$OUT" == *"+verification: standard"* ]]; then ok 'the refusal prints the diff'; else bad 'the refusal prints the diff'; fi
expect 'the file is untouched without --yes' test "$(cat "$f")" = $'# chosen by the docs team\nverification: light'
run "$repo" --yes verification=standard
expect 'with --yes the change is written and the comment kept' test "$CODE" -eq 0 -a "$(settings "$f")" = $'# chosen by the docs team\nverification: standard'

before="$(cat "$f")"
run "$repo" --yes verification=light verification=standard
expect 'a key given twice with the file present exits 1' test "$CODE" -eq 1
if one_line; then ok 'that refusal is one line'; else bad 'that refusal is one line'; fi
expect 'the file is unchanged after that refusal' test "$(cat "$f")" = "$before"

repo="$(repo_new)" || exit 2
run "$repo" verification=drop
expect 'a value outside the levels exits 1' test "$CODE" -eq 1
if [[ "$OUT" == *"verification=drop"* ]]; then ok 'the refusal names the key and value'; else bad 'the refusal names the key and value'; fi
run "$repo" verification=
expect 'an empty value on the command line exits 1' test "$CODE" -eq 1
run "$repo" verbosity=high
expect 'a key outside the schema exits 1' test "$CODE" -eq 1
run "$repo" verification=light verification=standard
expect 'a key given twice with no file exits 1' test "$CODE" -eq 1
if one_line; then ok 'the no-file twice refusal is one line'; else bad 'the no-file twice refusal is one line'; fi
expect 'none of the refusals created docs/' test ! -e "$repo/docs"

shape() {
  local label="$1" want="$2" content="$3" r file before
  r="$(repo_new)" || exit 2
  file="$r/$REL"
  mkdir -p "$r/docs/conventions"
  printf '%s' "$content" >"$file"
  before="$(cat "$file")"
  run "$r" --check
  expect "--check warns on $label" test "$CODE" -eq 1
  [[ "$OUT" == WARN* ]] || bad "--check output for $label starts with WARN"
  run "$r" --yes verification=standard
  if [[ "$want" == refuse ]]; then
    expect "apply refuses $label and leaves the file" test "$CODE" -eq 1 -a "$(cat "$file")" = "$before"
    if one_line; then ok "the refusal of $label is one line"; else bad "the refusal of $label is one line"; fi
  else
    expect "apply replaces $label" test "$CODE" -eq 0 -a "$(settings "$file")" = 'verification: standard'
  fi
}
shape 'a duplicate key' refuse $'verification: light\nverification: standard\n'
shape 'a duplicate key spelled with a space before the colon' refuse $'verification: light\nverification : standard\n'
shape 'a duplicate key, once quoted' refuse $'verification: light\n"verification": standard\n'
shape 'a map value' refuse $'verification:\n  level: standard\n'
shape 'a list value' refuse $'verification:\n  - standard\n'
shape 'a one-line flow list value' refuse $'verification: [standard]\n'
shape 'a one-line flow map value' refuse $'verification: {level: standard}\n'
shape 'an empty flow list' refuse $'verification: []\n'
shape 'an empty flow map' refuse $'verification: {}\n'
shape 'an empty double-quoted string' refuse $'verification: ""\n'
shape 'an empty single-quoted string' refuse $'verification: \'\'\n'
shape 'a parse error on the key line' refuse $'verification: "standard\n'
shape 'a parse error on another line' refuse $'verification: light\nother: "open\n'
shape 'an empty value' replace $'verification:\n'
shape 'a null value' replace $'verification: null\n'
shape 'a tilde value' replace $'verification: ~\n'
shape 'a value outside the list' replace $'verification: drop\n'
shape 'an unknown key set twice' refuse $'verification: light\nverbosity: high\nverbosity: low\n'
shape 'an unknown key holding a list' refuse $'verification: light\nstray: [a]\n'

for extra in 'verbosity: high' 'stray:'; do
  repo="$(repo_new)" || exit 2
  mkdir -p "$repo/docs/conventions"
  printf 'verification: light\n%s\n' "$extra" >"$repo/$REL"
  run "$repo" --yes verification=standard
  expect "apply beside '$extra' exits 0 and keeps its line" test "$CODE" -eq 0 -a "$(settings "$repo/$REL")" = "verification: standard"$'\n'"$extra"
  expect "apply beside '$extra' warns once" test "$(grep -c 'WARN.*is not in the schema' <<<"$OUT")" -eq 1
done

check_case() {
  local label="$1" content="$2" want="$3" r
  r="$(repo_new)" || exit 2
  mkdir -p "$r/docs/conventions"
  printf '%s' "$content" >"$r/$REL"
  run "$r" --check
  if [[ $'\n'"$OUT"$'\n' == *$'\n'"$want"$'\n'* ]]; then ok "--check on $label prints: $want"; else bad "--check on $label prints: $want (got: $OUT)"; fi
}
no_pass_case() {
  local label="$1" content="$2" unwanted="$3" r
  r="$(repo_new)" || exit 2
  mkdir -p "$r/docs/conventions"
  printf '%s' "$content" >"$r/$REL"
  run "$r" --check
  if [[ "$OUT" == WARN* && $'\n'"$OUT" != *$'\n'"$unwanted"* ]]; then ok "--check on $label prints no '$unwanted' line"; else bad "--check on $label prints no '$unwanted' line (got: $OUT)"; fi
}
check_case 'a value outside the list' $'verification: drop\n' 'PASS exclude_paths: (unset)'
check_case 'a value outside the list' $'verification: drop\n' 'WARN docs/conventions/docs-hygiene.yaml: verification=drop is not one of off, light, standard, strict'
no_pass_case 'a value outside the list' $'verification: drop\n' 'PASS verification:'
no_pass_case 'a duplicate key' $'verification: light\nverification: strict\n' 'PASS '
check_case 'an invalid verification_skills entry' $'verification: light\nverification_skills:\n  audit-noise: drop\n' 'WARN docs/conventions/docs-hygiene.yaml: verification_skills.audit-noise=drop is not one of off, light, standard, strict'
no_pass_case 'an unknown key that holds a list' $'verification: light\nstray: [a]\n' 'PASS '
no_pass_case 'an unknown key set twice' $'verification: light\nstray: a\nstray: b\n' 'PASS '
no_pass_case 'an empty written_against' $'verification: light\nwritten_against:\n' 'PASS '
no_pass_case 'a written_against that holds a list' $'verification: light\nwritten_against: [a]\n' 'PASS '
no_pass_case 'a provenance that is not a map' $'verification: light\nprovenance: x\n' 'PASS '
check_case 'an unknown key beside a valid value' $'verification: standard\nverbosity: high\n' 'PASS verification: standard'
check_case 'an unknown key beside a valid value' $'verification: standard\nverbosity: high\n' 'WARN docs/conventions/docs-hygiene.yaml: key verbosity is not in the schema'

repo="$(repo_new)" || exit 2
mkdir -p "$repo/docs/conventions"
printf 'verification: light\nexclude_paths:\n  - "corpus/**"\n' >"$repo/$REL"
run "$repo" --yes verification=standard
expect 'apply beside an exclude_paths list keeps the list' test "$CODE" -eq 0 -a "$(settings "$repo/$REL")" = $'verification: standard\nexclude_paths:\n  - "corpus/**"'

repo="$(repo_new)" || exit 2
f="$repo/$REL"
mkdir -p "$repo/docs/conventions"
printf '# chosen by the docs team\r\nverification: light\r\n' >"$f"
printf '# chosen by the docs team\r\nverification: standard\r\n' >"$TMP/crlf-want"
run "$repo" --yes verification=standard
expect 'a CRLF file is updated in place with CRLF kept' test "$CODE" -eq 0
expect 'the CRLF file holds one key line, ending in CRLF' cmp -s <(settings "$f") "$TMP/crlf-want"
expect 'the record the writer adds to a CRLF file ends each line in CRLF' test "$(grep -cv $'\r$' "$f")" -eq 0
run "$repo" --yes verification=standard
expect 'the same value on a CRLF file reports already configured' test "$CODE" -eq 0 -a "${OUT#*already configured}" != "$OUT"
printf '# chosen by the docs team\r\nverification: light\n' >"$f"
cp "$f" "$TMP/mixed-before"
run "$repo" --yes verification=standard
expect 'a file mixing CRLF and LF is refused' test "$CODE" -eq 1
if one_line; then ok 'the mixed line-ending refusal is one line'; else bad 'the mixed line-ending refusal is one line'; fi
expect 'the mixed file is unchanged' cmp -s "$f" "$TMP/mixed-before"

repo="$(repo_new)" || exit 2
outside="$(mktemp -d "$TMP/outside.XXXXXX")" || exit 2
mkdir -p "$repo/docs"
ln -s "$outside" "$repo/docs/conventions"
run "$repo" verification=standard
expect 'a symlinked docs/conventions is refused and nothing lands outside' test "$CODE" -eq 1 -a -z "$(ls -A "$outside")"

repo="$(repo_new)" || exit 2
outside="$(mktemp -d "$TMP/outside.XXXXXX")" || exit 2
ln -s "$outside" "$repo/docs"
run "$repo" verification=standard
expect 'a symlinked docs is refused and nothing lands outside' test "$CODE" -eq 1 -a -z "$(ls -A "$outside")"

repo="$(repo_new)" || exit 2
outside="$(mktemp -d "$TMP/outside.XXXXXX")" || exit 2
printf 'verification: light\n' >"$outside/docs-hygiene.yaml"
mkdir -p "$repo/docs/conventions"
ln -s "$outside/docs-hygiene.yaml" "$repo/$REL"
run "$repo" --yes verification=standard
expect 'a symlinked target is refused and its referent is untouched' test "$CODE" -eq 1 -a "$(cat "$outside/docs-hygiene.yaml")" = 'verification: light'

repo="$(repo_new)" || exit 2
outside="$(mktemp -d "$TMP/outside.XXXXXX")" || exit 2
printf 'verification: light\n' >"$outside/shared.yaml"
mkdir -p "$repo/docs/conventions"
ln "$outside/shared.yaml" "$repo/$REL"
run "$repo" --yes verification=standard
expect 'a hard-linked target is refused and the other link is untouched' test "$CODE" -eq 1 -a "$(cat "$outside/shared.yaml")" = 'verification: light'
if [[ "$OUT" == *"hard link"* ]]; then ok 'the hard-link refusal says so'; else bad 'the hard-link refusal says so'; fi

repo="$(repo_new)" || exit 2
outside="$(mktemp -d "$TMP/outside.XXXXXX")" || exit 2
mkdir -p "$repo/docs/conventions"
ln -s "$outside/landed.yaml" "$repo/docs/conventions/.docs-hygiene.yaml.tmp"
run "$repo" verification=standard
expect 'a link at the temp path is refused' test "$CODE" -eq 1
if one_line; then ok 'the temp-path refusal is one line'; else bad 'the temp-path refusal is one line'; fi
expect 'nothing lands through the temp-path link' test ! -e "$outside/landed.yaml" -a ! -e "$repo/$REL"
expect 'the planted link is left in place' test -L "$repo/docs/conventions/.docs-hygiene.yaml.tmp"

repo="$(repo_new)" || exit 2
mkdir -p "$repo/$REL"
run "$repo" --yes verification=standard
expect 'a directory at the target path is refused' test "$CODE" -eq 1
if one_line; then ok 'that refusal is one line with no stack trace'; else bad 'that refusal is one line with no stack trace'; fi
run "$repo" --check
expect '--check on a directory at the target path is refused' test "$CODE" -eq 1
if one_line; then ok 'the --check refusal is one line'; else bad 'the --check refusal is one line'; fi

repo="$(repo_new)" || exit 2
printf 'a file\n' >"$repo/docs"
run "$repo" verification=standard
expect 'docs as a file is refused and left as it was' test "$CODE" -eq 1 -a "$(cat "$repo/docs")" = 'a file'
if one_line; then ok 'the docs-as-file refusal is one line'; else bad 'the docs-as-file refusal is one line'; fi

repo="$(repo_new)" || exit 2
OUT="$(HOME="$repo" node "$SUT" --root "$repo" verification=standard 2>&1)"
CODE=$?
expect "a root equal to \$HOME is refused" test "$CODE" -eq 1 -a ! -e "$repo/docs"
OUT="$(HOME="$repo/sub" node "$SUT" --root "$repo" verification=standard 2>&1)"
CODE=$?
expect "a root above \$HOME is refused" test "$CODE" -eq 1 -a ! -e "$repo/docs"
OUT="$(HOME="${repo}x" node "$SUT" --root "$repo" verification=standard 2>&1)"
CODE=$?
expect "a sibling path sharing a prefix with \$HOME is not refused" test "$CODE" -eq 0 -a -f "$repo/$REL"

repo="$(repo_new)" || exit 2
run "$repo" --check
expect '--check on a missing file exits 0' test "$CODE" -eq 0
if [[ "$OUT" == INFO*absent* ]]; then ok '--check reports the file absent'; else bad '--check reports the file absent'; fi
mkdir -p "$repo/docs/conventions"
printf 'verification: light\n' >"$repo/$REL"
run "$repo" --check
expect '--check on a valid file exits 0 and prints the value' test "$CODE" -eq 0 -a "$(grep -v '^INFO .*no provenance recorded' <<<"$OUT")" = $'PASS verification: light\nPASS verification_skills: (unset)\nPASS exclude_paths: (unset)'
expect '--check on a file with no record prints one INFO line' test "$(grep -c '^INFO .*no provenance recorded' <<<"$OUT")" -eq 1
expect '--check writes nothing' test "$(cat "$repo/$REL")" = 'verification: light'

run "$repo"
expect 'no <key>=<value> exits 2' test "$CODE" -eq 2
run "$repo" --check verification=standard
expect '--check with a pair exits 2' test "$CODE" -eq 2
OUT="$(cd "$TMP" && GIT_CEILING_DIRECTORIES="$TMP" node "$SUT" verification=standard 2>&1)"
CODE=$?
expect 'outside a git working tree without --root exits 2' test "$CODE" -eq 2

VERSION="$(sed -n 's/^ *"version": "\(.*\)",*$/\1/p' "${HERE%/*/*/*}/.claude-plugin/plugin.json")"
repo="$(repo_new)" || exit 2
run "$repo" verification=standard
record="$(grep -v '^# ' "$repo/docs/conventions/docs-hygiene.yaml")"
record_ok=0
[[ "$CODE" -eq 0 && "$record" == $'written_against: docs-hygiene@'"$VERSION"$'\nverification: standard\nprovenance:\n  verification: chosen'* ]] && record_ok=1
repo="$(repo_new)" || exit 2
run "$repo" --default verification
default_ok=0
[[ "$CODE" -eq 0 && "$(grep -c '^  verification: default$' "$repo/docs/conventions/docs-hygiene.yaml")" -eq 1 ]] && default_ok=1
expect 'the file records written_against and a chosen entry' test "$record_ok" -eq 1
expect '--default records a default entry' test "$default_ok" -eq 1

repo="$(repo_new)" || exit 2
mkdir -p "$repo/docs/conventions"
printf 'exclude_paths:\n  - "vendor/**"\n  - "**/*.generated.md"\n' >"$repo/$REL"
run "$repo" --check
expect '--check accepts a valid block list for exclude_paths' test "$CODE" -eq 0
if [[ "$OUT" == *"PASS exclude_paths: 0=vendor/**, 1=**/*.generated.md"* ]]; then ok '--check reports exclude_paths entries'; else bad "--check reports exclude_paths entries (got: $OUT)"; fi

printf 'exclude_paths: []\n' >"$repo/$REL"
run "$repo" --check
expect '--check accepts an empty list for exclude_paths' test "$CODE" -eq 0
check_case 'an empty exclude_paths list' $'exclude_paths: []\n' 'PASS exclude_paths: []'

check_case 'a scalar exclude_paths' $'exclude_paths: "vendor/**"\n' 'WARN docs/conventions/docs-hygiene.yaml: exclude_paths is a string; it takes a list'
check_case 'an empty string item in exclude_paths' $'exclude_paths:\n  - ""\n' 'WARN docs/conventions/docs-hygiene.yaml: exclude_paths.0 is shorter than 1 character'
check_case 'a non-string item in exclude_paths' $'exclude_paths:\n  - 123\n' 'WARN docs/conventions/docs-hygiene.yaml: exclude_paths.0 is a whole number; it takes a string'

if ((fails)); then
  printf '%d failure(s)\n' "$fails" >&2
  exit 1
fi
echo 'all setup-apply checks passed'
