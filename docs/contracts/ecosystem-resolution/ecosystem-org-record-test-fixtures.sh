# shellcheck shell=bash

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$HERE/ecosystem-org-record.sh"
WORK="$(mktemp -d)" || exit 2
trap 'rm -rf "$WORK"' EXIT
WORK="$(cd "$WORK" && { pwd -W 2>/dev/null || pwd; })" || exit 2
export GIT_CONFIG_GLOBAL="$WORK/gitconfig" GIT_CONFIG_NOSYSTEM=1 HOME="$WORK/home"
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG GIT_INDEX_FILE STANDARDS_DIR
mkdir -p "$HOME"
git config --global user.email t@example.invalid
git config --global user.name t
git config --global commit.gpgsign false

PASS=0
FAIL=0
expect() {
  if [[ "$2" == "$3" ]]; then
    PASS=$((PASS + 1))
    printf 'ok: %s\n' "$1"
  else
    FAIL=$((FAIL + 1))
    printf 'FAIL: %s: want [%s] got [%s]\n' "$1" "$2" "$3" >&2
  fi
}
expect_error() {
  case "$ERR" in
    *"$2"*) expect "$1" "" "" ;;
    *) expect "$1" "*$2*" "$ERR" ;;
  esac
}

RECORDS=docs/conventions/ecosystems
CONFIG="$WORK/repo/docs/conventions/source-control.yaml"

standards() {
  mkdir -p "$1/$RECORDS"
  printf 'globs: ["*.sh", "*.bash"]\ncheck-cmd: "shellcheck <files>"\n' >"$1/$RECORDS/bash.org.yaml"
  printf 'check-cmd: "go vet"\n"globs":\n  # Go only\n  - "**/*.go"\n  - '"'go.mod'"'\nfix-cmd: null\n' >"$1/$RECORDS/go.org.yaml"
  printf 'globs: ["**"]\n' >"$1/$RECORDS/cross-cutting.org.yaml"
  printf 'globs: ["*.sh"]\n' >"$1/$RECORDS/bash.yaml"
  [[ -d "$1/.git" ]] || git init -q -b main "$1"
  publish "$1"
}

repository() {
  rm -rf "$WORK/repo"
  mkdir -p "$WORK/repo/docs/conventions" "$WORK/repo/bin"
  git init -q -b main "$WORK/repo"
  printf 'echo\n' >"$WORK/repo/bin/tool.sh"
  [[ -z "${1:-}" ]] || printf 'standards_repository: %s\n' "$1" >"$CONFIG"
  publish "$WORK/repo"
}
publish() {
  git -C "$1" add -A
  git -C "$1" commit -q --allow-empty -m "state"
  git -C "$1" update-ref refs/remotes/origin/main HEAD
}
run() {
  OUT="$(bash "$SCRIPT" --root "$WORK/repo" "$@" 2>"$WORK/err")"
  RC=$?
  ERR="$(cat "$WORK/err")"
}
folder() { printf '%s/.git/ecosystem-org-records/%s' "$1" "$(git -C "$1" rev-parse "origin/main:$RECORDS")"; }
row() { printf '%s\t%s/%s.org.yaml\tacme/standards:%s/%s.org.yaml' "$1" "$(folder "$2")" "$1" "$RECORDS" "$1"; }
printed_record() { printf '%s|%s' "$RC" "$(cat "$(cut -f2 <<<"$OUT")")"; }
listed() { printf '%s|%s' "$RC" "$(cut -f1 <<<"$OUT" | xargs)"; }

CLONE="$HOME/ghq/github.com/acme/standards"
standards "$CLONE"
repository acme/standards

NO_JSON="$WORK/no-json"
mkdir -p "$NO_JSON"
for tool in bash git awk cat dirname head mkdir mktemp mv rm; do ln -sf "$(command -v "$tool")" "$NO_JSON/$tool"; done

report() {
  printf '%d passed, %d failed\n' "$PASS" "$FAIL"
  ((FAIL == 0))
}
