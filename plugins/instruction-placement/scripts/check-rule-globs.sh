#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GLOB_TOOLS="$SCRIPT_DIR/glob-tools.sh"
EMPTY_TREE=4b825dc642cb6eb9a060e54bf8d69288fbee4904

usage() {
  cat <<'EOF'
check-rule-globs.sh — fail when a change turns a valid .claude/rules paths: glob invalid.

Usage:
  check-rule-globs.sh --base <ref> [--head <ref>] [--root <dir>] [--breadth-max <pct>]
  check-rule-globs.sh --staged [--root <dir>] [--breadth-max <pct>]
  check-rule-globs.sh --worktree [--root <dir>] [--breadth-max <pct>]
  check-rule-globs.sh --help

Compares `glob-tools.sh rules` on the merge base and on the head (or HEAD vs the
staged index / working tree). Fails only on patterns that are invalid on head
(zero-match, bad-bracket, over-budget) and were not already invalid on base.
Skips without invoking glob-tools.sh when the diff deletes or renames no tracked
file and touches no .claude/rules/ path.

Exit: 0 clean or skipped; 1 newly invalid rule glob or runner error; 2 usage error.
EOF
}

die() {
  printf 'ERROR: %s\n' "$1" >&2
  exit 2
}

MODE=""
BASE_REF=""
HEAD_REF="HEAD"
HEAD_GIVEN=0
ROOT="$PWD"
BREADTH_MAX=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --base)
      [[ $# -lt 2 ]] && die "--base needs a ref"
      [[ -z "$MODE" ]] || die "choose only one of --base, --staged, --worktree"
      MODE="range"
      BASE_REF="$2"
      shift 2
      ;;
    --head)
      [[ $# -lt 2 ]] && die "--head needs a ref"
      HEAD_REF="$2"
      HEAD_GIVEN=1
      shift 2
      ;;
    --staged)
      [[ -z "$MODE" ]] || die "choose only one of --base, --staged, --worktree"
      MODE="staged"
      shift
      ;;
    --worktree)
      [[ -z "$MODE" ]] || die "choose only one of --base, --staged, --worktree"
      MODE="worktree"
      shift
      ;;
    --root)
      [[ $# -lt 2 ]] && die "--root needs a path"
      ROOT="$2"
      shift 2
      ;;
    --breadth-max)
      [[ $# -lt 2 ]] && die "--breadth-max needs an integer percent"
      [[ "$2" =~ ^[0-9]+$ ]] || die "--breadth-max must be an integer percent"
      BREADTH_MAX="$2"
      shift 2
      ;;
    *) die "unknown argument: $1" ;;
  esac
done

[[ -n "$MODE" ]] || {
  usage >&2
  exit 2
}
((! HEAD_GIVEN)) || [[ "$MODE" == "range" ]] || die "--head is only valid with --base"
[[ -d "$ROOT" ]] || die "--root is not a directory: $ROOT"
[[ -f "$GLOB_TOOLS" ]] || die "glob-tools.sh not found at: $GLOB_TOOLS"

ROOT="$(cd "$ROOT" && git rev-parse --show-toplevel 2>/dev/null)" || die "--root is not inside a git work tree: $ROOT"

TMP="$(mktemp -d "${TMPDIR:-/tmp}/rule-globs.XXXXXX")" || exit 1
trap 'rm -rf "$TMP"' EXIT

is_rule_path() {
  [[ "$1" == .claude/rules/* || "$1" == */.claude/rules/* ]]
}

diff_is_relevant() {
  local st f f2
  while IFS= read -r -d '' st && IFS= read -r -d '' f; do
    case "$st" in
      R* | C*) IFS= read -r -d '' f2 || break ;;
      *) f2="" ;;
    esac
    case "$st" in
      D* | R* | T*) return 0 ;;
      *) ;;
    esac
    if is_rule_path "$f" || { [[ -n "$f2" ]] && is_rule_path "$f2"; }; then
      return 0
    fi
  done
  return 1
}

filter_rule_md() {
  awk '/(^|\/)\.claude\/rules\/.*\.md$/ && !/(^|\/)(evals|tests)\/fixtures\//' "$1"
}

extract_commit_files() {
  local sha="$1" list_file="$2" dest="$3"
  local -a chunk=()
  local rel count=0
  mkdir -p "$dest" || return 1
  while IFS= read -r rel; do
    [[ -z "$rel" ]] && continue
    chunk+=("$rel")
    count=$((count + 1))
    if ((count >= 100)); then
      git -C "$ROOT" archive --format=tar "$sha" -- "${chunk[@]}" | tar -xf - -C "$dest" || return 1
      chunk=()
      count=0
    fi
  done <"$list_file"
  if ((count > 0)); then
    git -C "$ROOT" archive --format=tar "$sha" -- "${chunk[@]}" | tar -xf - -C "$dest" || return 1
  fi
  return 0
}

run_glob_tools() {
  local rules_dir="$1" tracked_file="$2" out_file="$3" err_file="$4"
  local -a args=(rules --root "$rules_dir" --tracked-file "$tracked_file")
  [[ -z "$BREADTH_MAX" ]] || args+=(--breadth-max "$BREADTH_MAX")
  local rc=0
  "$BASH" "$GLOB_TOOLS" "${args[@]}" >"$out_file" 2>"$err_file" || rc=$?
  if ((rc != 0 && rc != 1)); then
    cat "$err_file" >&2
    printf 'check-rule-globs.sh: glob-tools.sh exited %s without a verdict\n' "$rc" >&2
    return 1
  fi
  return 0
}

BASE_SHA=""
HEAD_SHA=""

case "$MODE" in
  range)
    HEAD_SHA="$(git -C "$ROOT" rev-parse --verify "${HEAD_REF}^{commit}" 2>/dev/null)" ||
      die "cannot resolve --head ref: $HEAD_REF"
    if [[ "$BASE_REF" == "$EMPTY_TREE" ]]; then
      BASE_SHA="$EMPTY_TREE"
    else
      BASE_SHA="$(git -C "$ROOT" merge-base "$BASE_REF" "$HEAD_SHA" 2>/dev/null)" ||
        die "cannot resolve merge-base of $BASE_REF and $HEAD_REF"
    fi
    if ! diff_is_relevant < <(
      git -C "$ROOT" -c core.quotePath=false diff --no-renames --name-status -z "$BASE_SHA" "$HEAD_SHA" --
    ); then
      exit 0
    fi
    ;;
  staged)
    if ! BASE_SHA="$(git -C "$ROOT" rev-parse --verify --quiet HEAD 2>/dev/null)"; then
      BASE_SHA="$EMPTY_TREE"
    fi
    if ! diff_is_relevant < <(
      git -C "$ROOT" -c core.quotePath=false diff --cached --no-renames --name-status -z "$BASE_SHA" --
    ); then
      exit 0
    fi
    ;;
  worktree)
    if ! BASE_SHA="$(git -C "$ROOT" rev-parse --verify --quiet HEAD 2>/dev/null)"; then
      BASE_SHA="$EMPTY_TREE"
    fi
    relevant=0
    if diff_is_relevant < <(
      git -C "$ROOT" -c core.quotePath=false diff --no-renames --name-status -z "$BASE_SHA" --
    ); then
      relevant=1
    fi
    if ((! relevant)); then
      while IFS= read -r -d '' f; do
        if is_rule_path "$f"; then
          relevant=1
          break
        fi
      done < <(git -C "$ROOT" ls-files --others --exclude-standard -z)
    fi
    ((relevant)) || exit 0
    ;;
  *) die "unknown mode: $MODE" ;;
esac

HEAD_TRACKED="$TMP/head-tracked"
HEAD_RULE_LIST="$TMP/head-rules.list"
HEAD_RULES_DIR="$TMP/head-rules"
HEAD_OUT="$TMP/head.out"
HEAD_ERR="$TMP/head.err"
HEAD_INVALID="$TMP/head-invalid"

case "$MODE" in
  range)
    git -C "$ROOT" ls-tree -r -z --name-only "$HEAD_SHA" | tr '\0' '\n' | LC_ALL=C sort >"$HEAD_TRACKED"
    filter_rule_md "$HEAD_TRACKED" >"$HEAD_RULE_LIST"
    [[ -s "$HEAD_RULE_LIST" ]] || exit 0
    extract_commit_files "$HEAD_SHA" "$HEAD_RULE_LIST" "$HEAD_RULES_DIR" || exit 1
    ;;
  staged)
    git -C "$ROOT" ls-files -z | tr '\0' '\n' | LC_ALL=C sort >"$HEAD_TRACKED"
    filter_rule_md "$HEAD_TRACKED" >"$HEAD_RULE_LIST"
    [[ -s "$HEAD_RULE_LIST" ]] || exit 0
    mkdir -p "$HEAD_RULES_DIR" || exit 1
    tr '\n' '\0' <"$HEAD_RULE_LIST" |
      git -C "$ROOT" checkout-index -z --stdin --prefix="$HEAD_RULES_DIR/" || exit 1
    ;;
  worktree)
    git -C "$ROOT" ls-files -z | tr '\0' '\n' | LC_ALL=C sort >"$TMP/wt-ls"
    git -C "$ROOT" diff --no-renames --diff-filter=D --name-only -z | tr '\0' '\n' | LC_ALL=C sort >"$TMP/wt-del"
    LC_ALL=C comm -23 "$TMP/wt-ls" "$TMP/wt-del" >"$HEAD_TRACKED"
    {
      filter_rule_md "$HEAD_TRACKED"
      git -C "$ROOT" ls-files --others --exclude-standard -z | tr '\0' '\n' |
        awk '/(^|\/)\.claude\/rules\/.*\.md$/ && !/(^|\/)(evals|tests)\/fixtures\//'
    } | LC_ALL=C sort -u >"$HEAD_RULE_LIST"
    [[ -s "$HEAD_RULE_LIST" ]] || exit 0
    mkdir -p "$HEAD_RULES_DIR" || exit 1
    while IFS= read -r rel; do
      [[ -n "$rel" && -f "$ROOT/$rel" ]] || continue
      mkdir -p "$HEAD_RULES_DIR/$(dirname "$rel")" || exit 1
      cp "$ROOT/$rel" "$HEAD_RULES_DIR/$rel" || exit 1
    done <"$HEAD_RULE_LIST"
    ;;
  *) exit 2 ;;
esac

run_glob_tools "$HEAD_RULES_DIR" "$HEAD_TRACKED" "$HEAD_OUT" "$HEAD_ERR" || exit 1

awk -F'\t' '$1 == "PATTERN" && ($6 == "zero-match" || $6 == "bad-bracket" || $6 == "over-budget")' \
  "$HEAD_OUT" >"$HEAD_INVALID"

[[ -s "$HEAD_INVALID" ]] || exit 0

BASE_OUT="$TMP/base.out"
: >"$BASE_OUT"

if [[ "$BASE_SHA" != "$EMPTY_TREE" ]]; then
  BASE_TRACKED="$TMP/base-tracked"
  BASE_RULE_LIST="$TMP/base-rules.list"
  BASE_RULES_DIR="$TMP/base-rules"
  BASE_ERR="$TMP/base.err"

  git -C "$ROOT" ls-tree -r -z --name-only "$BASE_SHA" | tr '\0' '\n' | LC_ALL=C sort >"$BASE_TRACKED"
  awk -F'\t' '
    pass == 1 { need[$2] = 1; next }
    ($0 in need) { print }
  ' pass=1 "$HEAD_INVALID" pass=0 "$BASE_TRACKED" >"$BASE_RULE_LIST"

  if [[ -s "$BASE_RULE_LIST" ]]; then
    extract_commit_files "$BASE_SHA" "$BASE_RULE_LIST" "$BASE_RULES_DIR" || exit 1
    run_glob_tools "$BASE_RULES_DIR" "$BASE_TRACKED" "$BASE_OUT" "$BASE_ERR" || exit 1
  fi
fi

awk -F'\t' -v q="'" '
  pass == 1 {
    if ($1 == "PATTERN") base_status[$2 SUBSEP $3] = $6
    next
  }
  {
    key = $2 SUBSEP $3
    bs = (key in base_status) ? base_status[key] : ""
    if (bs == "zero-match" || bs == "bad-bracket" || bs == "over-budget") next
    if (bs != "") {
      printf "%s:1: paths glob %s%s%s became %s (was %s); update or retire the rule\n", $2, q, $3, q, $6, bs
    } else {
      printf "%s:1: paths glob %s%s%s is %s; fix the glob or retire the rule\n", $2, q, $3, q, $6
    }
    failed = 1
  }
  END { exit(failed ? 1 : 0) }
' pass=1 "$BASE_OUT" pass=0 "$HEAD_INVALID" >&2
