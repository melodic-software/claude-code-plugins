#!/usr/bin/env bash
# test-scope: plugins/guardrails/git-hooks/pre-push-content.sh
# test-scope: plugins/guardrails/git-hooks/content-scan.sh plugins/guardrails/git-hooks/gitleaks-scan.sh plugins/guardrails/git-hooks/gitleaks-content.toml plugins/guardrails/git-hooks/entries.json plugins/guardrails/lib/git-hooks/check-lib.sh plugins/guardrails/lib/git-hooks/install.mjs plugins/guardrails/lib/secret-detection/secret-patterns.sh plugins/guardrails/lib/path-detection/hardcoded-path-patterns.sh
# test-scope: plugins/guardrails/.claude-plugin/plugin.json plugins/guardrails/git-hooks/commit-msg-convention.sh plugins/guardrails/git-hooks/reference-verify.sh
# test-scope: plugins/guardrails/hooks/abort-boundary.sh plugins/guardrails/hooks/cli-flag-verify.sh plugins/guardrails/hooks/hook-git.sh plugins/guardrails/hooks/hook-json.sh plugins/guardrails/hooks/hook-path.sh plugins/guardrails/hooks/hook-stdin.sh plugins/guardrails/hooks/resolve-convention-pattern.sh
# test-scope: plugins/guardrails/hooks/run-guards.sh plugins/guardrails/hooks/skill-reference-verify.sh plugins/guardrails/hooks/stale-path-verify.sh plugins/guardrails/hooks/yaml-subset.awk
# test-scope: plugins/guardrails/lib/verification/cli-flag-cache.sh plugins/guardrails/lib/verification/verify-cli-flag.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG CLAUDECODE AI_AGENT
unset GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT "${!GIT_CONFIG_KEY_@}" "${!GIT_CONFIG_VALUE_@}"

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHECK="$HERE/pre-commit-content.sh"
PLUGIN="$(cd "$HERE/.." && pwd)"
INSTALL="$PLUGIN/lib/git-hooks/install.mjs"

WORK="$(mktemp -d)" || exit 2
trap 'rm -rf "$WORK"' EXIT
export GIT_CONFIG_GLOBAL="$WORK/no-global" GIT_CONFIG_NOSYSTEM=1

# shellcheck source=../lib/git-hooks-test-helpers.sh
source "$PLUGIN/lib/git-hooks-test-helpers.sh"
# shellcheck source=../lib/real-tool.sh
source "$PLUGIN/lib/real-tool.sh"

SL='/'
FAKE_GHP="ghp_$(printf 'A%.0s' {1..36})"
FAKE_OPENAI="sk-$(printf 'A%.0s' {1..20})"
FAKE_LINUX="${SL}home${SL}alice${SL}projects${SL}demo${SL}src${SL}main.sh"

n=0
new_repo() {
  n=$((n + 1))
  REPO="$WORK/r$n"
  git init -q -b main "$REPO"
  git -C "$REPO" config user.name t
  git -C "$REPO" config user.email t@example.invalid
  printf 'line one\nline two\n' >"$REPO/notes.md"
  git -C "$REPO" add notes.md
  git -C "$REPO" commit -q -m seed --no-verify
}

check() {
  local repo="$1" err rc
  shift
  err="$(cd "$repo" && bash "$CHECK" "$@" 2>&1 >/dev/null)"
  rc=$?
  printf '%s|%s' "$rc" "$err"
}

rc_of() {
  local got
  got="$(check "$@")"
  printf '%s' "${got%%|*}"
}

HINT='guardrails: remove the secrets or machine-specific paths above from the change (use a placeholder, an environment variable or a portable path), then commit again.'

new_repo
printf 'line one\nline two\nclean addition\n' >"$REPO/notes.md"
git -C "$REPO" add notes.md
expect "clean staged text passes" "0|" "$(check "$REPO")"

new_repo
printf 'line one\ntoken=%s\nline two\n' "$FAKE_GHP" >"$REPO/notes.md"
git -C "$REPO" add notes.md
expect "a token on an added line blocks, naming that line" "1|notes.md:2: secret or credential pattern: GitHub PAT
$HINT" "$(check "$REPO")"

new_repo
printf 'line one\nline two\nsee %s here\n' "$FAKE_LINUX" >"$REPO/notes.md"
git -C "$REPO" add notes.md
expect "a home path on an added line blocks, naming that line" "1|notes.md:3: machine-specific path (Linux user path detected)
$HINT" "$(check "$REPO")"

new_repo
printf 'line one\ntoken=%s see %s\n' "$FAKE_GHP" "$FAKE_LINUX" >"$REPO/notes.md"
git -C "$REPO" add notes.md
expect "a line holding a token and a home path reports both findings" "1|notes.md:2: machine-specific path (Linux user path detected)
notes.md:2: secret or credential pattern: GitHub PAT
$HINT" "$(check "$REPO")"

new_repo
printf 'line one\nline two\n"cwd": "%s"\nsee %s here\n' "${SL}home${SL}runner" "${SL}home${SL}runner${SL}work${SL}demo${SL}demo" >"$REPO/notes.md"
git -C "$REPO" add notes.md
expect "the hosted runner's home on an added line passes" "0|" "$(check "$REPO")"

new_repo
printf 'line one\ntoken=%s\n' "$FAKE_GHP" >"$REPO/notes.md"
git -C "$REPO" add notes.md
git -C "$REPO" commit -q -m old --no-verify
printf 'line one\ntoken=%s\nclean new line\n' "$FAKE_GHP" >"$REPO/notes.md"
git -C "$REPO" add notes.md
expect "a token on an unchanged line does not block" "0|" "$(check "$REPO")"

new_repo
printf 'if x; then\nsee %s here\ncd  %s\nfi\n' "$FAKE_LINUX" "$FAKE_LINUX" >"$REPO/run.sh"
git -C "$REPO" add run.sh
git -C "$REPO" commit -q -m old --no-verify
printf 'if x; then\n  see %s here\nfi\n' "$FAKE_LINUX" >"$REPO/run.sh"
git -C "$REPO" add run.sh
expect "a formatter-only reindent of a path does not block" "0|" "$(check "$REPO")"
printf 'if x; then\n  see %s here\n  cd %s\n  ls %s\nfi\n' "$FAKE_LINUX" "$FAKE_LINUX" "$FAKE_LINUX" >"$REPO/run.sh"
git -C "$REPO" add run.sh
expect "a path whose inner whitespace changed, or added beside a reindent, blocks, naming only those lines" "1|run.sh:3: machine-specific path (Linux user path detected)
run.sh:4: machine-specific path (Linux user path detected)
$HINT" "$(check "$REPO")"

new_repo
printf 'if x; then\ntoken=%s\nfi\n' "$FAKE_GHP" >"$REPO/run.sh"
git -C "$REPO" add run.sh
git -C "$REPO" commit -q -m old --no-verify
printf 'if x; then\n  token=%s\nfi\n' "$FAKE_GHP" >"$REPO/run.sh"
git -C "$REPO" add run.sh
expect "a token on a reindented line still blocks" "1|run.sh:2: secret or credential pattern: GitHub PAT
$HINT" "$(check "$REPO")"

new_repo
printf 'brand new token=%s\n' "$FAKE_GHP" >"$REPO/new.txt"
git -C "$REPO" add new.txt
expect "a new file is judged whole" 1 "$(rc_of "$REPO")"

new_repo
printf '*.yml -diff\n' >"$REPO/.gitattributes"
printf 'key: value\ntoken: %s\n' "$FAKE_GHP" >"$REPO/ci.yml"
git -C "$REPO" add .gitattributes ci.yml
expect "a token in a .yml file under a -diff attribute blocks, naming that line" "1|ci.yml:2: secret or credential pattern: GitHub PAT
$HINT" "$(check "$REPO")"
new_repo
printf '*.yml -diff\n' >"$REPO/.gitattributes"
printf 'key: value\n' >"$REPO/ci.yml"
git -C "$REPO" add .gitattributes ci.yml
git -C "$REPO" commit -q -m attrs --no-verify
printf 'key: value\nother: %s\n' "$FAKE_GHP" >"$REPO/ci.yml"
git -C "$REPO" add ci.yml
expect "a token added to a changed -diff file blocks, naming that line" "1|ci.yml:2: secret or credential pattern: GitHub PAT
$HINT" "$(check "$REPO")"
new_repo
printf 'MZ\0token=%s\n' "$FAKE_GHP" >"$REPO/blob.bin"
git -C "$REPO" add blob.bin
expect "a token in a file holding a NUL byte blocks" "1|blob.bin:1: secret or credential pattern: GitHub PAT
$HINT" "$(check "$REPO")"
expect "--worktree: a token in an untracked file holding a NUL byte blocks" 1 \
  "$(git -C "$REPO" rm -q --cached blob.bin && rc_of "$REPO" --worktree)"

new_repo
printf 'line one\nline two\n\ntoken=%s\n' "$FAKE_GHP" >"$REPO/notes.md"
{
  printf 'x%.0s' {1..8000}
  printf '\0\ntoken=%s\n' "$FAKE_GHP"
} >"$REPO/late.dat"
printf 'MZ\0\0token=%s' "$FAKE_GHP" >"$REPO/a.bin"
printf '' >"$REPO/empty.md"
printf 'see %s' "$FAKE_LINUX" >"$REPO/tail.md"
git -C "$REPO" add notes.md late.dat a.bin empty.md tail.md
expect "one batch reads text, NUL-holding, empty and unterminated files alike" "1|a.bin:1: secret or credential pattern: GitHub PAT
late.dat:2: secret or credential pattern: GitHub PAT
notes.md:4: secret or credential pattern: GitHub PAT
tail.md:1: machine-specific path (Linux user path detected)
$HINT" "$(check "$REPO")"

printf '%s\n' ". '$PLUGIN/hooks/hook-stdin.sh'" \
  "hook::read_supports_nchars() { : >'$WORK/one-by-one'; return 1; }" >"$WORK/no-nchars.sh"
check_no_nchars() { BASH_ENV="$WORK/no-nchars.sh" check "$@"; }
expect "without read -N, files are read one by one with the same findings" "1|a.bin:1: secret or credential pattern: GitHub PAT
late.dat:2: secret or credential pattern: GitHub PAT
notes.md:4: secret or credential pattern: GitHub PAT
tail.md:1: machine-specific path (Linux user path detected)
$HINT yes" "$(check_no_nchars "$REPO") $([[ -e "$WORK/one-by-one" ]] && echo yes)"
git -C "$REPO" commit -q -m batch --no-verify
printf 'see %s\n' "$FAKE_LINUX" >>"$REPO/notes.md"
expect "--worktree without read -N reports the same findings" "1|notes.md:5: machine-specific path (Linux user path detected)
$HINT" "$(check_no_nchars "$REPO" --worktree)"

edge_file() {
  {
    printf 'token=%s\n' "$FAKE_GHP"
    printf 'x%.0s' {1..9000}
  } | head -c "$1"
  printf '\0\nkept\n'
}
for edge in "7999 binary" "8000 text"; do
  new_repo
  edge_file "${edge% *}" >"$REPO/edge.dat"
  git -C "$REPO" add edge.dat
  git -C "$REPO" commit -q -m edge --no-verify
  printf 'added\n' >>"$REPO/edge.dat"
  want="0|"
  [[ "$edge" == *binary ]] && want="1|edge.dat:1: secret or credential pattern: GitHub PAT
$HINT"
  expect "--worktree: a NUL at byte ${edge% *} reads as ${edge#* }" "$want" "$(check "$REPO" --worktree)"
  expect "--worktree without read -N: a NUL at byte ${edge% *} reads as ${edge#* }" "$want" "$(check_no_nchars "$REPO" --worktree)"
  git -C "$REPO" add edge.dat
  expect "a staged NUL at byte ${edge% *} reads as ${edge#* }" "$want" "$(check "$REPO")"
  expect "without read -N: a staged NUL at byte ${edge% *} reads as ${edge#* }" "$want" "$(check_no_nchars "$REPO")"
done

new_repo
if printf 'token=%s\n' "$FAKE_GHP" 2>/dev/null >"$REPO/a\"b.txt"; then
  git -C "$REPO" add -- "a\"b.txt"
  expect "a token in a file whose name git quotes blocks" 1 "$(rc_of "$REPO")"
else
  echo "skip: this file system refuses a name holding a double quote"
fi
new_repo
if printf 'see %s here\n' "$FAKE_LINUX" 2>/dev/null >"$REPO/a"$'\t'"b.txt"; then
  git -C "$REPO" add -- "a"$'\t'"b.txt"
  expect "a home path in a file whose name holds a tab blocks" 1 "$(rc_of "$REPO")"
else
  echo "skip: this file system refuses a name holding a tab"
fi

new_repo
printf 'line one\nline two\nstaged clean\n' >"$REPO/notes.md"
git -C "$REPO" add notes.md
printf 'line one\nline two\nstaged clean\ntoken=%s\n' "$FAKE_GHP" >"$REPO/notes.md"
expect "an unstaged token in a partly staged file does not block" "0|" "$(check "$REPO")"
printf 'line one\nline two\ntoken=%s\n' "$FAKE_GHP" >"$REPO/notes.md"
git -C "$REPO" add notes.md
printf 'line one\nline two\nfixed in the work tree\n' >"$REPO/notes.md"
expect "a staged token blocks though the work tree is fixed" 1 "$(rc_of "$REPO")"

new_repo
mkdir -p "$REPO/tests/fixtures"
printf 'token=%s\n' "$FAKE_GHP" >"$REPO/tests/fixtures/sample.env"
printf 'OPENAI_KEY=%s\n' "$FAKE_OPENAI" >"$REPO/.env.example"
git -C "$REPO" add -A
expect "secret exemptions hold: tests/fixtures and .env.example" "0|" "$(check "$REPO")"
printf 'see %s\n' "$FAKE_LINUX" >"$REPO/tests/fixtures/path.txt"
git -C "$REPO" add -A
expect "tests/fixtures is still scanned for machine paths" 1 "$(rc_of "$REPO")"

new_repo
mkdir -p "$REPO/docs/conventions" "$REPO/vendor/copies"
printf '# path<TAB>reason\nvendor/copies/\tvendored copies\nlisted.md\tfixture\n' \
  >"$REPO/docs/conventions/guardrails-content-exempt.tsv"
printf 'see %s\n' "$FAKE_LINUX" >"$REPO/vendor/copies/tool.sh"
printf 'see %s\n' "$FAKE_LINUX" >"$REPO/listed.md"
printf 'see %s\n' "$FAKE_LINUX" >"$REPO/unlisted.md"
git -C "$REPO" add docs vendor listed.md unlisted.md
expect "a list not yet on the default branch exempts nothing: all three files flagged" "1|3" \
  "$(
    c="$(check "$REPO")"
    printf '%s|%s' "${c%%|*}" "$(grep -c ':1: machine-specific path' <<<"$c")"
  )"
git -C "$REPO" commit -q -m list --no-verify -- docs
git -C "$REPO" update-ref refs/remotes/origin/main HEAD
git -C "$REPO" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
expect "a listed file and directory are skipped, an unlisted file is still flagged" \
  "1|unlisted.md:1: machine-specific path (Linux user path detected)
$HINT" "$(check "$REPO")"
git -C "$REPO" rm -q --cached unlisted.md
expect "with only listed paths staged, the commit passes" "0|" "$(check "$REPO")"
printf 'see %s\ntoken=%s\n' "$FAKE_LINUX" "$FAKE_GHP" >"$REPO/listed.md"
git -C "$REPO" add listed.md
expect "a secret in a listed file still blocks, its machine path still exempt" \
  "1|listed.md:2: secret or credential pattern: GitHub PAT
$HINT" "$(check "$REPO")"

new_repo
printf '.env\n' >"$REPO/.gitignore"
printf 'token=%s\n' "$FAKE_GHP" >"$REPO/.env"
git -C "$REPO" add .gitignore
git -C "$REPO" add -f .env
expect "a gitignored file force-added is judged" "1|.env:1: secret or credential pattern: GitHub PAT
$HINT" "$(check "$REPO")"
expect "--worktree: a tracked gitignored file is judged" 1 "$(rc_of "$REPO" --worktree)"
git -C "$REPO" rm -q --cached .env
expect "--worktree: an untracked gitignored file is not judged" "0|" "$(check "$REPO" --worktree)"

new_repo
mkdir -p "$REPO/notes"
printf 'notes/\n' >"$REPO/.gitignore"
printf 'token=%s\n' "$FAKE_GHP" >"$REPO/notes/keys.md"
git -C "$REPO" add .gitignore
git -C "$REPO" add -f notes/keys.md
expect "the Write-time path options do not exempt a commit" 1 \
  "$(
    cd "$REPO" && env CLAUDE_PLUGIN_OPTION_SECRET_PATTERN_DETECTION_ALLOWED_ROOTS="$REPO/notes" \
      CLAUDE_PLUGIN_OPTION_SECRET_PATTERN_DETECTION_SKIP_GITIGNORED=true bash "$CHECK" >/dev/null 2>&1
    printf '%s' "$?"
  )"

new_repo
ln -s "token=$FAKE_GHP" "$REPO/link.txt"
git -C "$REPO" add link.txt
expect "a symbolic link is not judged" "0|" "$(check "$REPO")"

new_repo
s="token=$FAKE_GHP"
{
  printf '\377\376'
  for ((i = 0; i < ${#s}; i++)); do printf '%s\0' "${s:i:1}"; done
  printf '\n\0'
} >"$REPO/export.reg"
git -C "$REPO" add export.reg
expect "a token in a UTF-16LE file blocks" "1|export.reg:1: secret or credential pattern: GitHub PAT
$HINT" "$(check "$REPO")"

new_repo
printf '\211PNG\r\n\032\n\0\0\0\rIHDR\0\0\0\001' >"$REPO/image.png"
git -C "$REPO" add image.png
expect "an ordinary binary with no secret still passes" "0|" "$(check "$REPO")"

new_repo
printf 'line one\nline two\ntoken=%s\n' "$FAKE_GHP" >"$REPO/notes.md"
expect "--worktree: an uncommitted token blocks" 1 "$(rc_of "$REPO" --worktree)"
git -C "$REPO" checkout -q notes.md
printf 'see %s\n' "$FAKE_LINUX" >"$REPO/loose.md"
expect "--worktree: an untracked file is judged whole" "1|loose.md:1: machine-specific path (Linux user path detected)
$HINT" "$(check "$REPO" --worktree)"
rm "$REPO/loose.md"
expect "--worktree: no uncommitted change passes" "0|" "$(check "$REPO" --worktree)"

new_repo
printf 'token=%s\n\0' "$FAKE_GHP" >"$REPO/held.bin"
git -C "$REPO" add held.bin
git -C "$REPO" commit -q -m held --no-verify
git -C "$REPO" mv held.bin moved.bin
expect "--worktree: an exact rename of a file holding a token is still scanned" "1|moved.bin:1: secret or credential pattern: GitHub PAT
$HINT" "$(check "$REPO" --worktree)"

new_repo
BS="\\"
FAKE_WIN="C:${BS}Users${BS}alice${BS}build.log"
printf 'token=%s\n' "$FAKE_GHP" >"$REPO/a.md"
printf 'see %s here\n' "$FAKE_LINUX" >"$REPO/b.md"
for c in c c2 c3; do
  printf '#!/bin/sh\necho %s >%sdev%snull\n' "$c" "$SL" "$SL" >"$REPO/$c.sh"
done
printf 'log = "%s"\n' "$FAKE_WIN" >"$REPO/d.ps1"
printf 'log = "%s"\nsrc = "%s"\n' "$FAKE_WIN" "$FAKE_LINUX" >"$REPO/e.ps1"
printf '\303\251t\303\251 dev notes\n' >"$REPO/f.md"
printf 'MZ\0token=%s\n' "$FAKE_GHP" >"$REPO/n.bin"
want="1|a.md:1: secret or credential pattern: GitHub PAT
b.md:1: machine-specific path (Linux user path detected)
e.ps1:2: machine-specific path (Linux user path detected)
n.bin:1: secret or credential pattern: GitHub PAT"
if printf 'token=%s\n' "$FAKE_GHP" 2>/dev/null >"$REPO/q\"x.txt"; then
  want="$want
q\"x.txt:1: secret or credential pattern: GitHub PAT"
else
  echo "skip: this file system refuses a name holding a double quote"
fi
git -C "$REPO" add -A
expect "files judged together keep each file's findings" "$want
$HINT" "$(check "$REPO")"

new_repo
for n in 1 2 3 4; do printf 'p%s %s\n' "$n" "$FAKE_LINUX"; done >"$REPO/x.md"
printf 'ci %shome%srunner%swork\nsee %s\n' "$SL" "$SL" "$SL" "$FAKE_LINUX" >"$REPO/y.md"
git -C "$REPO" add -A
expect "files judged in one batch each keep their first three path lines and their own exemptions" \
  "1|x.md:1: machine-specific path (Linux user path detected)
x.md:2: machine-specific path (Linux user path detected)
x.md:3: machine-specific path (Linux user path detected)
y.md:2: machine-specific path (Linux user path detected)
$HINT" "$(check "$REPO")"

BSD_TR="$WORK/bsd-tr"
mkdir "$BSD_TR"
cat >"$BSD_TR/tr" <<EOF
#!/bin/sh
[ "\${LC_ALL:-}" = C ] && exec $(command -v tr) "\$@"
f=\$(mktemp) || exit 2
cat >"\$f"
if LC_ALL=C grep -aq "\$(printf '\\351')" "\$f"; then rm -f "\$f"; echo 'tr: Illegal byte sequence' >&2; exit 1; fi
$(command -v tr) "\$@" <"\$f"
rc=\$?
rm -f "\$f"
exit \$rc
EOF
chmod +x "$BSD_TR/tr"
new_repo
latin1_name=$'latin1-\351.md'
without_gawk_locale_warning() {
  printf '%s|%s' "${1%%|*}" "$(printf '%s\n' "${1#*|}" | grep -av '^awk:.*warning: Invalid multibyte data')"
}
if printf 'see %s here\n' "$FAKE_LINUX" 2>/dev/null >"$REPO/$latin1_name"; then
  printf 'see %s here\n' "$FAKE_LINUX" >"$REPO/plain.md"
  git -C "$REPO" add -A
  want="1|$latin1_name:1: machine-specific path (Linux user path detected)
plain.md:1: machine-specific path (Linux user path detected)
$HINT"
  expect "a file name that is not valid UTF-8 keeps the batch path findings" "$want" \
    "$(without_gawk_locale_warning "$(check "$REPO")")"
  expect "a file name that is not valid UTF-8 keeps the batch path findings under a tr that stops at an invalid byte" \
    "$want" "$(without_gawk_locale_warning "$(PATH="$BSD_TR:$PATH" check "$REPO")")"
else
  echo "skip: this file system refuses a name that is not valid UTF-8"
fi

# shellcheck disable=SC2016 # $1, $2 and $? expand in the inner shell
expect "the batch path scan reports an error, not a clean result, when its file directory is missing" 2 \
  "$(bash -c '. "$1"; hpp::scan_files "" "$2" 0 "$PWD/x.md" >/dev/null 2>&1; echo $?' _ \
    "$PLUGIN/lib/path-detection/hardcoded-path-patterns.sh" "$WORK/no-such-dir")"

new_repo
git -C "$REPO" checkout -q -b side
printf 'line one\nside change\nsee %s here\n' "$FAKE_LINUX" >"$REPO/notes.md"
printf 'token=%s\n' "$FAKE_GHP" >"$REPO/side.txt"
printf 'MZ\0token=%s\n' "$FAKE_GHP" >"$REPO/side.bin"
git -C "$REPO" add notes.md side.txt side.bin
git -C "$REPO" commit -q -m side --no-verify
git -C "$REPO" checkout -q main
printf 'line one\nmain change\n' >"$REPO/notes.md"
git -C "$REPO" commit -q -am main --no-verify
git -C "$REPO" merge -q --no-commit side >/dev/null 2>&1
expect "the merge stops on the conflict" yes "$(test -f "$REPO/.git/MERGE_HEAD" && echo yes)"
printf 'line one\nresolved\nsee %s here\n' "$FAKE_LINUX" >"$REPO/notes.md"
git -C "$REPO" add notes.md
expect "a merge: a path and secrets the merged branch already holds pass" "0|" "$(check "$REPO")"
FAKE_LINUX_NEW="${SL}home${SL}bob${SL}build${SL}out.log"
printf 'line one\nresolved at %s\nsee %s here\n' "$FAKE_LINUX_NEW" "$FAKE_LINUX" >"$REPO/notes.md"
git -C "$REPO" add notes.md
expect "a merge: a path the conflict resolution writes blocks, naming that line" "1|notes.md:2: machine-specific path (Linux user path detected)
$HINT" "$(check "$REPO")"
printf 'line one\nresolved %s\nsee %s here\n' "$FAKE_GHP" "$FAKE_LINUX" >"$REPO/notes.md"
git -C "$REPO" add notes.md
expect "a merge: a secret the conflict resolution writes blocks" "1|notes.md:2: secret or credential pattern: GitHub PAT
$HINT" "$(check "$REPO")"
printf 'line one\nresolved\nsee %s here\n' "$FAKE_LINUX" >"$REPO/notes.md"
printf 'token=%s\nmerge adds %s\n' "$FAKE_GHP" "$FAKE_LINUX_NEW" >"$REPO/side.txt"
git -C "$REPO" add notes.md side.txt
expect "a merge: a path the merge adds to a file the merged branch brings blocks" "1|side.txt:2: machine-specific path (Linux user path detected)
$HINT" "$(check "$REPO")"

new_repo
for b in one two; do
  git -C "$REPO" checkout -q -b "$b" main
done
git -C "$REPO" checkout -q one
printf 'token=%s\n' "$FAKE_GHP" >"$REPO/one.txt"
printf 'MZ\0token=%s\n' "$FAKE_GHP" >"$REPO/one.bin"
git -C "$REPO" add one.txt one.bin
git -C "$REPO" commit -q -m one --no-verify
git -C "$REPO" checkout -q two
printf 'see %s here\n' "$FAKE_LINUX" >"$REPO/two.txt"
printf 'MZ\0token=%s\n' "$FAKE_OPENAI" >"$REPO/two.bin"
git -C "$REPO" add two.txt two.bin
git -C "$REPO" commit -q -m two --no-verify
git -C "$REPO" checkout -q main
printf 'line one\nmain change\n' >"$REPO/notes.md"
git -C "$REPO" commit -q -am main --no-verify
git -C "$REPO" merge -q --no-commit one two >/dev/null 2>&1
expect "an octopus merge stops before committing with two merge heads" 2 "$(wc -l <"$REPO/.git/MERGE_HEAD" | tr -d ' ')"
expect "an octopus merge: secrets and paths each merged branch already holds pass" "0|" "$(check "$REPO")"
printf 'see %s here\nmerge adds %s\n' "$FAKE_LINUX" "$FAKE_LINUX_NEW" >"$REPO/two.txt"
git -C "$REPO" add two.txt
expect "an octopus merge: a path the merge adds to a file the second merged branch brings blocks" "1|two.txt:2: machine-specific path (Linux user path detected)
$HINT" "$(check "$REPO")"

new_repo
blob="$(printf 'token=%s' "$FAKE_GHP" | git -C "$REPO" hash-object -w --stdin)"
tree="$(printf '120000 blob %s\tt.txt\n' "$blob" | git -C "$REPO" mktree)"
side="$(git -C "$REPO" commit-tree -p "$(git -C "$REPO" rev-parse HEAD)" -m side "$tree")"
git -C "$REPO" update-index --add --cacheinfo "100644,$blob,t.txt"
printf '%s\n' "$side" >"$REPO/.git/MERGE_HEAD"
expect "a merge: a symlink target turned into a regular file with the same bytes is judged" "1|t.txt:1: secret or credential pattern: GitHub PAT
$HINT" "$(check "$REPO")"

new_repo
blob="$(printf 'elsewhere' | git -C "$REPO" hash-object -w --stdin)"
git -C "$REPO" update-index --add --cacheinfo "120000,$blob,t.txt"
git -C "$REPO" commit -q -m link --no-verify
blob="$(printf 'clean\ntoken=%s\n' "$FAKE_GHP" | git -C "$REPO" hash-object -w --stdin)"
git -C "$REPO" update-index --cacheinfo "100644,$blob,t.txt"
expect "a symlink turned into a regular file is judged whole" "1|t.txt:2: secret or credential pattern: GitHub PAT
$HINT" "$(check "$REPO")"

notes="$(git -C "$REPO" rev-parse HEAD:notes.md)"
tree="$(printf '100644 blob %s\tnotes.md\n100644 blob %s\tt.txt\n' "$notes" "$blob" | git -C "$REPO" mktree)"
side="$(git -C "$REPO" commit-tree -p "$(git -C "$REPO" rev-parse HEAD~1)" -m side "$tree")"
blob="$(printf 'clean\ntoken=%s\nmerge adds %s\n' "$FAKE_GHP" "$FAKE_LINUX_NEW" | git -C "$REPO" hash-object -w --stdin)"
git -C "$REPO" update-index --cacheinfo "100644,$blob,t.txt"
printf '%s\n' "$side" >"$REPO/.git/MERGE_HEAD"
expect "a merge: a symlink turned into a regular file is judged on what the merge adds" "1|t.txt:3: machine-specific path (Linux user path detected)
$HINT" "$(check "$REPO")"

new_repo
printf 'clean\n' >"$REPO/t.txt"
git -C "$REPO" add t.txt
git -C "$REPO" commit -q -m file --no-verify
blob="$(printf 'token=%s' "$FAKE_GHP" | git -C "$REPO" hash-object -w --stdin)"
git -C "$REPO" update-index --cacheinfo "120000,$blob,t.txt"
expect "a regular file turned into a symlink is not judged" "0|" "$(check "$REPO")"

NO_GL="$WORK/no-gitleaks"
mkdir "$NO_GL"
for b in git awk grep sed sort cut tr cat cmp wc head uniq mktemp rm mkdir cp mv dirname basename sh; do
  p="$(real_tool::path "$b" 2>/dev/null || true)"
  if [[ -n "$p" ]]; then
    printf '#!%s\nexec %q "$@"\n' "$BASH" "$p" >"$NO_GL/$b"
    chmod +x "$NO_GL/$b"
  fi
done
SHIMS="$WORK/shims"
SHIMS_FB="$WORK/shims-fb"
mkdir "$SHIMS" "$SHIMS_FB"
HAS_GL=0
command -v gitleaks >/dev/null 2>&1 && HAS_GL=1
for t in gitleaks awk grep sed sort cut; do
  if [[ "$t" == gitleaks && "$HAS_GL" -eq 0 ]]; then
    continue
  fi
  # shellcheck disable=SC2016 # $* and $SHIM_* expand when the shim runs
  printf '#!%s\ncase " $* " in\n*"$SHIM_FAIL"*) echo "%s: cmd. line:2: fatal error: internal error" >&2; [ -z "$SHIM_RC" ] || cat >/dev/null; exit "${SHIM_RC:-2}" ;;\nesac\nexec %q "$@"\n' \
    "$BASH" "$t" "$(command -v "$t")" >"$SHIMS/$t"
  chmod +x "$SHIMS/$t"
  if [[ "$t" != gitleaks ]]; then
    cp "$SHIMS/$t" "$SHIMS_FB/$t"
  fi
done
check_failing() {
  local err rc
  err="$(cd "$1" && PATH="$SHIMS:$PATH" SHIM_FAIL="$2" "$BASH" "$CHECK" 2>&1 >/dev/null)"
  rc=$?
  printf '%s|%s' "$rc" "${err##*$'\n'}"
}
check_failing_fb() {
  local err rc
  err="$(cd "$1" && PATH="$SHIMS_FB:$NO_GL" SHIM_FAIL="$2" "$BASH" "$CHECK" 2>&1 >/dev/null)"
  rc=$?
  printf '%s|%s' "$rc" "${err##*$'\n'}"
}
SCAN_ERR='guardrails: the content scan did not finish, so this change was not fully scanned; fix the tool failure named above, then commit again.'
FAKE_MAC_SHARED="${SL}Users${SL}Shared${SL}cache"
FAKE_MAC="${SL}Users${SL}alice${SL}projects${SL}demo"
if ((HAS_GL)); then
  # shellcheck disable=SC2016 # each marker is literal program text
  for c in \
    'the gitleaks scan|--staged|token=%s\n' \
    'the reindent line filter|bare(s)|see '"$FAKE_LINUX"' here %.0s\n' \
    'the findings sort|-k1,1|token=%s\n'; do
    IFS='|' read -r label marker body <<<"$c"
    new_repo
    # shellcheck disable=SC2059 # false-positive: body is the fixture format
    printf "line one\nline two\n$body" "$FAKE_GHP" >"$REPO/notes.md"
    git -C "$REPO" add notes.md
    expect "a failing scan tool blocks: $label" "1|$SCAN_ERR" "$(check_failing "$REPO" "$marker")"
  done
fi
# shellcheck disable=SC2016 # each marker is literal program text
for c in \
  'the changed-line ranges|/^\+\+\+ /|token=%s\n' \
  'the added-lines filter|left == 1|token=%s\n' \
  'the findings filter|match($0, /:[0-9]+: /)|token=%s\n' \
  'the path findings|found[id]|see '"$FAKE_LINUX"' here %.0s\n' \
  'the per-file path findings|tag=|accent \303\251 %.0s\n' \
  'the macOS Shared re-test|keep=|a '"$FAKE_MAC_SHARED"' b '"$FAKE_MAC"' %.0s\n' \
  'the secret prefilter grep|-hE|token=%s\n' \
  'the secret findings sed|(line|token=%s\n' \
  'the fallback findings sort|-k1,1n|token=%s\n' \
  'the findings cut|-f3-|token=%s\n'; do
  IFS='|' read -r label marker body <<<"$c"
  new_repo
  # shellcheck disable=SC2059 # false-positive: body is the fixture format
  printf "line one\nline two\n$body" "$FAKE_GHP" >"$REPO/notes.md"
  git -C "$REPO" add notes.md
  expect "a failing fallback scan tool blocks: $label" "1|$SCAN_ERR" "$(check_failing_fb "$REPO" "$marker")"
done
new_repo
printf 'line one\nline two\ntoken=%s\n' "$FAKE_GHP" >"$REPO/notes.md"
git -C "$REPO" add notes.md
if ((HAS_GL)); then
  err="$(cd "$REPO" && PATH="$SHIMS:$PATH" SHIM_FAIL='--staged' "$BASH" "$CHECK" 2>&1 >/dev/null)"
  expect "a failing scan tool is named even when its stderr is discarded" yes \
    "$(grep -qxF 'guardrails: gitleaks exited 2 during the content scan' <<<"$err" && echo yes)"
fi
err="$(cd "$REPO" && PATH="$SHIMS_FB:$NO_GL" SHIM_FAIL='-hE' "$BASH" "$CHECK" 2>&1 >/dev/null)"
expect "a failing fallback grep is named even when its stderr is discarded" yes \
  "$(grep -qxF 'guardrails: grep exited 2 during the content scan' <<<"$err" && echo yes)"
new_repo
printf 'line one\na %s b %s\n' "$FAKE_MAC_SHARED" "$FAKE_MAC" >"$REPO/notes.md"
git -C "$REPO" add notes.md
expect "a macOS user path beside /Users/Shared on the same line still blocks" \
  "1|notes.md:2: machine-specific path (macOS user path detected)
$HINT" "$(check "$REPO")"
new_repo
mkdir -p "$REPO/scripts/linux" "$REPO/scripts/macos"
printf 'line one\ncd '\''%s'\''\n' "$FAKE_LINUX" >"$REPO/scripts/linux/setup.sh"
printf 'line one\ncd '\''%s'\''\n' "$FAKE_MAC" >"$REPO/scripts/macos/setup.sh"
printf 'line one\ncd '\''%s'\''\ncd '\''%s'\''\n' "${SL}home${SL}runner" "$FAKE_MAC_SHARED" >"$REPO/notes.md"
git -C "$REPO" add scripts/linux/setup.sh scripts/macos/setup.sh notes.md
expect "root-relative OS script directories and quoted runner/Shared paths pass" "0|" "$(check "$REPO")"
new_repo
printf 'line one\ntoken=%s # gitleaks:allow\n' "$FAKE_GHP" >"$REPO/notes.md"
git -C "$REPO" add notes.md
expect "gitleaks:allow comments do not bypass detection" \
  "1|notes.md:2: secret or credential pattern: GitHub PAT
$HINT" "$(check "$REPO")"
new_repo
printf 'line one\ntoken=%s\n' "$FAKE_GHP" >"$REPO/notes.md"
printf 'notes.md:secret-github-pat:2\n' >"$REPO/.gitleaksignore"
git -C "$REPO" add notes.md .gitleaksignore
expect ".gitleaksignore does not bypass detection" \
  "1|notes.md:2: secret or credential pattern: GitHub PAT
$HINT" "$(check "$REPO")"
new_repo
printf '*.sec diff=hide\n' >"$REPO/.gitattributes"
git -C "$REPO" config diff.hide.textconv true
printf 'line one\ntoken=%s\n' "$FAKE_GHP" >"$REPO/payload.sec"
git -C "$REPO" add .gitattributes payload.sec
expect "a custom textconv diff driver cannot hide a staged token" \
  "1|payload.sec:2: secret or credential pattern: GitHub PAT
$HINT" "$(check "$REPO")"
OLD_GIT="$WORK/old-git"
mkdir -p "$OLD_GIT"
# shellcheck disable=SC2016 # $1 expands when the shim runs
printf '#!%s\nif [ "${1:-}" = version ]; then echo "git version 2.39.0"; exit 0; fi\nexec %q "$@"\n' \
  "$BASH" "$(command -v git)" >"$OLD_GIT/git"
chmod +x "$OLD_GIT/git"
err="$(cd "$REPO" && PATH="$OLD_GIT:$PATH" "$BASH" "$CHECK" 2>&1 >/dev/null)"
rc=$?
expect "git < 2.40 falls back and still blocks a token under a custom textconv driver" \
  "1|payload.sec:2: secret or credential pattern: GitHub PAT" \
  "$rc|$(head -1 <<<"$err")"
new_repo
printf 'MZ\0token=%s\n' "$FAKE_GHP" >"$REPO/n.bin"
git -C "$REPO" add n.bin
expect "a failing scan tool blocks: the NUL-file pass merge" "1|$SCAN_ERR" "$(check_failing "$REPO" 'p2 = 1')"
for c in 'notes.md|token=%s\n' 'n.bin|MZ\0token=%s\n'; do
  IFS='|' read -r f body <<<"$c"
  new_repo
  # shellcheck disable=SC2059 # false-positive: body is the fixture format
  printf "$body" "$FAKE_GHP" >"$REPO/$f"
  git -C "$REPO" add "$f"
  expect "a secret whose label step prints nothing still blocks: $f" "1|$HINT" "$(SHIM_RC=0 check_failing_fb "$REPO" '-d: -f1')"
  err="$(cd "$REPO" && PATH="$SHIMS_FB:$NO_GL" SHIM_FAIL='-d: -f1' SHIM_RC=0 "$BASH" "$CHECK" 2>&1 >/dev/null)"
  expect "a secret whose label step prints nothing names its file: $f" yes \
    "$(grep -qxF "$f: secret or credential pattern: a secret pattern (line unknown)" <<<"$err" && echo yes)"
done
new_repo
printf 'line one\nline two\nclean\n' >"$REPO/notes.md"
git -C "$REPO" add notes.md
expect "a scan whose tools all succeed passes through the shims" "0|" "$(check_failing "$REPO" 'no-such-marker')"

new_repo
printf 'line one\ntoken=%s\n' "$FAKE_GHP" >"$REPO/notes.md"
git -C "$REPO" add notes.md
err="$(cd "$REPO" && PATH="$NO_GL" "$BASH" "$CHECK" 2>&1 >/dev/null)"
rc=$?
expect "missing gitleaks falls back and blocks a planted token (human)" \
  "1|notes.md:2: secret or credential pattern: GitHub PAT" \
  "$rc|$(head -1 <<<"$err")"
err="$(cd "$REPO" && PATH="$NO_GL" CLAUDECODE=1 "$BASH" "$CHECK" 2>&1 >/dev/null)"
rc=$?
expect "missing gitleaks falls back and blocks a planted token (agent)" \
  "1|notes.md:2: secret or credential pattern: GitHub PAT" \
  "$rc|$(head -1 <<<"$err")"
err="$(cd "$REPO" && PATH="$NO_GL" CLAUDECODE=1 GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=checks.skipmissing GIT_CONFIG_VALUE_0=gitleaks "$BASH" "$CHECK" 2>&1 >/dev/null)"
rc=$?
expect "checks.skipmissing=gitleaks cannot bypass detection when gitleaks is absent" \
  "1|notes.md:2: secret or credential pattern: GitHub PAT" \
  "$rc|$(head -1 <<<"$err")"
printf 'clean\n' >"$REPO/notes.md"
git -C "$REPO" add notes.md
err="$(cd "$REPO" && PATH="$NO_GL" "$BASH" "$CHECK" 2>&1 >/dev/null)"
rc=$?
expect "missing gitleaks passes a clean staged file via fallback" "0|" "$rc|$err"
err="$(cd "$REPO" && PATH="$NO_GL" "$BASH" "$CHECK" --worktree 2>&1 >/dev/null)"
rc=$?
expect "missing gitleaks passes --worktree cleanly" "0|" "$rc|$err"

new_repo
printf 'line one of unchanged context\nline two of unchanged context\nline three of unchanged context\nline four of unchanged context\n%s\n' "$FAKE_LINUX" >"$REPO/old.md"
git -C "$REPO" add old.md
git -C "$REPO" commit -q -m "seed path" --no-verify
git -C "$REPO" mv old.md moved.md
printf 'line one of unchanged context\nline two of unchanged context\nline three of unchanged context\nline four of unchanged context\n  %s\n' "$FAKE_LINUX" >"$REPO/moved.md"
git -C "$REPO" add moved.md
expect "a renamed and reindented file carrying an existing machine path passes" "0|" "$(check "$REPO")"

new_repo
printf '%s\nkeep one\nkeep two\nkeep three\n' "$FAKE_LINUX" >"$REPO/cross.md"
git -C "$REPO" add cross.md
git -C "$REPO" commit -q -m "seed cross-hunk" --no-verify
printf 'keep one\nkeep two\nkeep three\n  %s\n' "$FAKE_LINUX" >"$REPO/cross.md"
git -C "$REPO" add cross.md
expect "a machine path moved and reindented across separate -U0 hunks passes" "0|" "$(check "$REPO")"

new_repo
git -C "$REPO" config color.diff always
git -C "$REPO" config diff.noprefix true
git -C "$REPO" config diff.mnemonicPrefix true
git -C "$REPO" config diff.srcPrefix old/
git -C "$REPO" config diff.dstPrefix new/
printf 'line one\ntoken=%s\n' "$FAKE_GHP" >"$REPO/colored.md"
git -C "$REPO" add colored.md
expect "pre-commit blocks a planted token with color.diff=always and custom diff prefixes" \
  "1|colored.md:2: secret or credential pattern: GitHub PAT
$HINT" "$(check "$REPO")"

new_repo
BS="\\"
FAKE_AWS="AKIA$(printf 'A%.0s' {1..16})"
FAKE_WIN="C:${BS}Users${BS}alice${BS}projects${BS}demo"
FAKE_PEM="-----BEGIN RSA ""PRIVATE KEY-----"
printf 'clean line\ntoken=%s\nkey=%s\naws=%s\npem=%s\nlinux=%s\nmac=%s\nwin=%s\nrunner=%s\nshared=%s\n' \
  "$FAKE_GHP" "$FAKE_OPENAI" "$FAKE_AWS" "$FAKE_PEM" "$FAKE_LINUX" "$FAKE_MAC" "$FAKE_WIN" "${SL}home${SL}runner" "$FAKE_MAC_SHARED" \
  >"$REPO/parity.md"
git -C "$REPO" add parity.md
gl_par="$(check "$REPO")"
fb_par_err="$(cd "$REPO" && PATH="$NO_GL" "$BASH" "$CHECK" 2>&1 >/dev/null)"
fb_par_rc=$?
expect "gitleaks and fallback paths report identical findings across secret and machine-path rules" \
  "$fb_par_rc|$fb_par_err" "$gl_par"

new_repo
status="$(node "$INSTALL" copy --scope local --entry pre-commit-content --repo "$REPO")"
expect "the vendored installer installs the entry" '[{"entry":"pre-commit-content","status":"installed"}]' "$status"
for a in content-scan.sh gitleaks-scan.sh gitleaks-content.toml secret-patterns.sh hardcoded-path-patterns.sh machine-path-patterns.sh; do
  expect "the $a asset is installed beside the copy" yes \
    "$(test -f "$REPO/.git/hooks/guardrails/$a" && echo yes)"
done
printf 'line one\nline two\ntoken=%s\n' "$FAKE_GHP" >"$REPO/notes.md"
git -C "$REPO" add notes.md
err="$(git -C "$REPO" commit -q -m change 2>&1)"
expect "git commit runs the installed entry and fails on the added line" "1" "$?"
expect "the commit failure names the line" "notes.md:3: secret or credential pattern: GitHub PAT" \
  "$(printf '%s\n' "$err" | head -1)"
printf 'line one\nline two\nclean\n' >"$REPO/notes.md"
git -C "$REPO" add notes.md
git -C "$REPO" commit -q -m clean 2>/dev/null
expect "a clean commit passes through the installed entry" 0 "$?"
expect "verify reports the entry ok" "ok	pre-commit-content" \
  "$(node "$INSTALL" verify --repo "$REPO" | grep 'pre-commit-content')"

OVER='is over 1048576 bytes, so the content scan did not read it; check it for secrets and machine-specific paths yourself.'
big_file() { {
  printf 'token=%s\n' "$FAKE_GHP"
  head -c 1048577 /dev/zero | tr '\0' 'a'
} >"$1"; }
new_repo
big_file "$REPO/big.log"
git -C "$REPO" add big.log
expect "a staged file over the cap passes unread and says so" "0|guardrails: big.log $OVER" "$(check "$REPO")"
expect "--worktree: a file over the cap passes unread and says so" "0|guardrails: big.log $OVER" "$(check "$REPO" --worktree)"

new_repo
node "$INSTALL" copy --scope shared --manager plain --entry pre-commit-content --repo "$REPO" >/dev/null
git -C "$REPO" config core.hooksPath .githooks
git -C "$REPO" add .githooks .gitattributes
git -C "$REPO" commit -q -m "add shared hooks" 2>"$WORK/shared.err"
expect "committing the shared copies passes their own check" "0|" "$?|$(cat "$WORK/shared.err")"

new_repo
node "$INSTALL" copy --scope local --manager plain --entry pre-commit-content --repo "$REPO" >/dev/null
printf 'token=%s\n' "$FAKE_GHP" >"$REPO/secret.md"
git -C "$REPO" add secret.md
for skip_val in 1 all guardrails-pre-commit-content pre-commit-content; do
  err="$(SKIP_PLUGIN_GIT_HOOKS="$skip_val" git -C "$REPO" commit -q -m "try bypass" 2>&1)"
  expect "SKIP_PLUGIN_GIT_HOOKS=$skip_val cannot bypass installed pre-commit-content" "1" "$?"
  expect "SKIP_PLUGIN_GIT_HOOKS=$skip_val still reports the finding" \
    "secret.md:1: secret or credential pattern: GitHub PAT" \
    "$(printf '%s\n' "$err" | head -1)"
done

echo "pre-commit-content: $PASS passed, $FAIL failed"
((FAIL == 0))
