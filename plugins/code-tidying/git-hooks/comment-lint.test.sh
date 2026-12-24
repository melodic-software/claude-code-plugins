#!/usr/bin/env bash
# test-scope: plugins/code-tidying/git-hooks/* plugins/code-tidying/scripts/* plugins/code-tidying/lib/* plugins/code-tidying/lib/git-hooks/* plugins/code-tidying/.claude-plugin/plugin.json
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG CLAUDECODE AI_AGENT STANDARDS_DIR

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHECK="$HERE/comment-lint.sh"
PLUGIN="$(cd "$HERE/.." && pwd)"
# shellcheck source=../lib/real-tool.sh
source "$PLUGIN/lib/real-tool.sh"

WORK="$(mktemp -d)" || exit 2
trap 'rm -rf "$WORK"' EXIT
export GIT_CONFIG_GLOBAL="$WORK/no-global" GIT_CONFIG_NOSYSTEM=1

PASS=0
FAIL=0
expect() {
  if [[ "$2" == "$3" ]]; then
    echo "ok: $1"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $1: want [$2] got [$3]" >&2
    FAIL=$((FAIL + 1))
  fi
}

REAL_PY=""
while IFS= read -r candidate; do
  if "$candidate" -c 'import pygments' >/dev/null 2>&1; then
    REAL_PY="$candidate"
    break
  fi
done < <(type -ap python3)

n=0
new_repo() {
  n=$((n + 1))
  REPO="$WORK/r$n"
  git init -q -b main "$REPO"
  git -C "$REPO" config user.name t
  git -C "$REPO" config user.email t@example.invalid
  mkdir -p "$REPO/docs/conventions"
  printf '%s\n' "$@" >"$REPO/docs/conventions/comment-policy.yaml"
  printf 'x=1\n' >"$REPO/seed.sh"
  git -C "$REPO" add -A
  git -C "$REPO" commit -q -m seed --no-verify
}

new_repo 'comment_lint: block'
printf 'x=1\n# a planted note\n' >"$REPO/seed.sh"
git -C "$REPO" add seed.sh
NOPY="$WORK/nopy"
mkdir -p "$NOPY"
for t in git bash sed awk cat mktemp rm dirname grep tr head mkdir pwd cp; do
  p="$(real_tool::path "$t")" && ln -s "$p" "$NOPY/$t"
done
out="$(cd "$REPO" && CLAUDECODE=1 PATH="$NOPY" bash "$CHECK" 2>&1)"
expect "missing python3: an agent fails with the install command and the skip key" "1|yes|yes" \
  "$?|$(grep -q '^FAIL: python3 missing. Install: ' <<<"$out" && echo yes)|$(grep -qF 'git -c checks.skipmissing=python3 commit' <<<"$out" && echo yes)"
out="$(cd "$REPO" && PATH="$NOPY" bash "$CHECK" 2>&1)"
expect "missing python3: a person gets a notice and exit 0" "0|yes" "$?|$(grep -q '^NOTICE: python3 missing' <<<"$out" && echo yes)"

if [[ -z "$REAL_PY" ]]; then
  echo "SKIP: no python3 on PATH imports pygments -- the judging cases are skipped"
  echo "comment-lint: $PASS passed, $FAIL failed"
  ((FAIL == 0))
  exit
fi

NOPYG="$WORK/nopygments"
mkdir -p "$NOPYG"
printf '#!/bin/sh\nexec "%s" -S "$@"\n' "$REAL_PY" >"$NOPYG/python3"
chmod +x "$NOPYG/python3"
expect "control: the stand-in python3 cannot import pygments" 1 \
  "$(
    "$NOPYG/python3" -c 'import pygments' >/dev/null 2>&1
    echo $?
  )"
out="$(cd "$REPO" && CLAUDECODE=1 PATH="$NOPYG:$PATH" bash "$CHECK" 2>&1)"
expect "python3 without pygments: an agent fails naming pygments" "1|yes|yes" \
  "$?|$(grep -q '^FAIL: pygments missing. Install: ' <<<"$out" && echo yes)|$(grep -qF 'git -c checks.skipmissing=pygments commit' <<<"$out" && echo yes)"
git -C "$REPO" config checks.skipmissing pygments
out="$(cd "$REPO" && CLAUDECODE=1 PATH="$NOPYG:$PATH" bash "$CHECK" 2>&1)"
expect "python3 without pygments, named in checks.skipmissing: skipped, exit 0" "0|SKIPPED: pygments (missing)" "$?|$out"
git -C "$REPO" config --unset checks.skipmissing
out="$(cd "$REPO" && PATH="$NOPYG:$PATH" bash "$CHECK" 2>&1)"
expect "python3 without pygments: a person gets a notice and exit 0" "0|yes" "$?|$(grep -q '^NOTICE: pygments missing' <<<"$out" && echo yes)"

mkdir -p "$WORK/py"
ln -s "$REAL_PY" "$WORK/py/python3"
export PATH="$WORK/py:$PATH"

expect "the engine's line budget is the default of the class_c_max_lines option" yes "$(
  python3 -I -c '
import importlib.util, json, sys
spec = importlib.util.spec_from_file_location("comment_lint", sys.argv[1])
lint = importlib.util.module_from_spec(spec)
spec.loader.exec_module(lint)
default = json.load(open(sys.argv[2]))["userConfig"]["class_c_max_lines"]["default"]
print("yes" if lint.CLASS_C_MAX_LINES == default else f"{lint.CLASS_C_MAX_LINES} is not {default}")
' "$HERE/comment-lint.py" "$PLUGIN/.claude-plugin/plugin.json"
)"

judged() {
  printf '%s\n' "$1" | sed -nE 's/^([^ :]+:[0-9]+): .*/\1/p' | tr '\n' ' '
}
stage_mixed() {
  printf '/// <summary>Counts items.</summary>\ninternal class Hidden { }\nclass Plain { }\n' >"$REPO/Hidden.cs"
  printf '/// <summary>Counts items.</summary>\npublic class Shown { }\n' >"$REPO/Shown.cs"
  printf 'x=1\n# region setup\ny=1\n# endregion\n# region note without an end\n# TODO: tidy\n# TODO(#12): tidy\n# FIXME(#12): tidy\n' >"$REPO/a.sh"
  git -C "$REPO" add -A
}
WANT='Hidden.cs:1 a.sh:5 a.sh:6 a.sh:8 '

new_repo 'comment_lint: block'
mkdir -p "$REPO/docs/adr"
printf '# 42\n' >"$REPO/docs/adr/0042-use-postgres.md"
printf 'x=1\n# See ADR-0042\ny=1\n# See docs/adr/0042\n' >"$REPO/a.sh"
git -C "$REPO" add -A
out="$(cd "$REPO" && bash "$CHECK" 2>&1 </dev/null)"
expect "a pointer to the repository's own decision record fails" 1 "$?"
expect "both pointers are named" 'a.sh:2 a.sh:4' "$(grep -oE '^a\.sh:[0-9]+' <<<"$out" | paste -sd' ' -)"

new_repo 'comment_lint: block' 'doc_scope: public'
stage_mixed
out="$(cd "$REPO" && bash "$CHECK" 2>&1 </dev/null)"
expect "in the plugin folder: the internal doc comment, the unpaired region and the untracked markers fail" \
  "1|$WANT" "$?|$(judged "$out")"

INSTALL="$PLUGIN/lib/git-hooks/install.mjs"
expect "the vendored installer installs the entry" '[{"entry":"comment-lint","status":"installed"}]' \
  "$(node "$INSTALL" copy --scope local --repo "$REPO")"
expect "the installed copy carries the stamp on line 2" yes \
  "$(grep -qE '^# code-tidying comment-lint sha256:[0-9a-f]{64}$' <<<"$(sed -n 2p "$REPO/.git/hooks/code-tidying/comment-lint.sh")" && echo yes)"
installed="$(git -C "$REPO" commit -q -m change 2>&1)"
expect "git commit runs the installed copy, which judges as the plugin does" "1|$out" "$?|$installed"
expect "verify reports ok after the install" "ok	comment-lint" "$(node "$INSTALL" verify --repo "$REPO")"
rm "$REPO/Hidden.cs"
printf 'x=1 # TODO(#12): tidy\n' >"$REPO/a.sh"
git -C "$REPO" add -A
err="$(git -C "$REPO" commit -q -m clean 2>&1)"
rc=$?
expect "git commit with only allowed comments passes" "0|" "$rc|$(grep -vE '^comment-lint: pygments .* is installed' <<<"$err")"

printf 'comment_lint: off\n' >"$REPO/docs/conventions/comment-policy.yaml"
printf '{"schemaVersion":1,"conventions":{"commentPolicy":{"lint":"block"}}}\n' >"$REPO/automation.json"
stage_mixed
out="$(cd "$REPO" && bash "$CHECK" 2>&1 </dev/null)"
expect "in the plugin folder: automation.json turns the lint on over the team file" 1 "$?"
installed="$(git -C "$REPO" commit -q -m automation 2>&1)"
expect "the installed copy reads automation.json as the plugin does" "1|$out" "$?|$installed"

new_repo 'comment_lint: block' \
  'comment_lint_allow:' "  - '^#[[:space:]]*keep\\.me:[[:space:]]'" \
  'comment_lint_exclude:' '  - vendor/**/*.sh' \
  'comment_lint_keep_opening:' '  - evals/**/scaffold.sh'
mkdir -p "$REPO/vendor/a/b" "$REPO/evals/a/b"
printf 'x=1\n# a note\n' | tee "$REPO/vendor/a/b/x.sh" >"$REPO/b.sh"
printf '#!/bin/sh\n# Builds the fixture.\nx=1\n# a note\n' >"$REPO/evals/a/b/scaffold.sh"
printf 'x=1\n# keep.me: a tool reads this\ny=1\n# keepXme: no tool reads this\n' >"$REPO/a.sh"
git -C "$REPO" add -A
out="$(cd "$REPO" && bash "$CHECK" 2>&1 </dev/null)"
expect "in the plugin folder: only what the three lists do not cover fails" \
  "1|a.sh:4 b.sh:2 evals/a/b/scaffold.sh:4 " "$?|$(judged "$out")"
node "$INSTALL" copy --scope local --repo "$REPO" >/dev/null
installed="$(git -C "$REPO" commit -q -m lists 2>&1)"
expect "the installed copy reads the three lists as the plugin does" "1|$out" "$?|$installed"

echo "comment-lint: $PASS passed, $FAIL failed"
((FAIL == 0))
