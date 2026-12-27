#!/usr/bin/env bash
# Exit:
#   0  exactly one usable pointer resolved and the directory exists; the
#      repo-relative home is printed on stdout (a `duplicate:` warning on
#      stderr does not change this)
#   1  no automation.json conventions.home and no region (or empty region) in
#      AGENTS.md/CLAUDE.md — the caller asks the operator; nothing is inferred
#   2  usage error, an unusable --root, or an invalid or unresolvable --ref
#   3  FAIL, each with a distinct stderr message: non-string or unreadable
#      automation.json conventions.home (including missing JSON parser); two
#      pointer lines in one region; an unterminated or nested region; an
#      invalid pointer path; a pointer whose target directory is missing or
#      reached through a symlink; `declined` beside a pointer
#   4  a region holds a `declined` line: the repository declined a home, so the
#      caller uses the bundled defaults and does not ask again
#   5  not applicable: the root is $HOME, an ancestor of it, or not a git work
#      tree; no home applies and nothing is asked

set -uo pipefail
export LC_ALL=C

BEGIN_MARKER='<!-- BEGIN GENERATED: convention-home -->'
END_MARKER='<!-- END GENERATED: convention-home -->'
MAX_LINE=4096

usage() {
  cat <<'EOF'
resolve-convention-home.sh — read the convention-home pointer line.

Prints the repo-relative convention home named by `conventions.home` in
`automation.json` when set (non-null), otherwise the first backticked token
inside the `<!-- BEGIN GENERATED: convention-home -->` region of AGENTS.md
(canonical) or CLAUDE.md (unless it is a pure `@AGENTS.md` shim).

Usage:
  resolve-convention-home.sh [--root <repo>] [--ref <ref>] [--explain] [--help] [-]

  --root <repo>  repository root (default: git toplevel of AGENT_WORKSPACE_DIR or CLAUDE_PROJECT_DIR, else cwd)
  --ref <ref>    read the files as committed at <ref> (40-hex id or origin/<name>)
  -              read the AGENTS.md text from stdin (not with --root or --ref)
  --explain      write the file, region, and token used to stderr

Exit: 0 resolved (home on stdout); 1 no pointer anywhere (ask); 2 usage;
      3 FAIL — two pointers in one region, unterminated region, invalid path,
      target directory missing or a symlink, or `declined` beside a pointer;
      4 declined (a `declined` line in the region; do not ask again);
      5 not applicable (root is $HOME, an ancestor of it, or not a git work tree).
EOF
}

ROOT_ARG=""
HAS_ROOT=0
REF=""
HAS_REF=0
STDIN_MODE=0
EXPLAIN=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --root)
      if [[ $# -lt 2 ]]; then
        echo "ERROR: --root needs a path" >&2
        exit 2
      fi
      ROOT_ARG="$2"
      HAS_ROOT=1
      shift 2
      ;;
    --ref)
      if [[ $# -lt 2 ]]; then
        echo "ERROR: --ref needs a commit id or origin/<name>" >&2
        exit 2
      fi
      HAS_REF=1
      REF="$2"
      shift 2
      ;;
    -)
      STDIN_MODE=1
      shift
      ;;
    --explain)
      EXPLAIN=1
      shift
      ;;
    *)
      echo "ERROR: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [[ $STDIN_MODE -eq 1 && ($HAS_ROOT -eq 1 || $HAS_REF -eq 1) ]]; then
  echo "ERROR: - (stdin) names no tree; it cannot be combined with --root or --ref" >&2
  exit 2
fi
if [[ $HAS_REF -eq 1 ]]; then
  if ! [[ "$REF" =~ ^[0-9a-f]{40}$ || ("$REF" =~ ^origin/[A-Za-z0-9._/-]+$ && "$REF" != *..* && "$REF" != origin/-*) ]]; then
    echo "ERROR: invalid --ref; expected a 40-hex commit id or origin/<name>" >&2
    exit 2
  fi
fi

explain() {
  [[ $EXPLAIN -eq 1 ]] && echo "$*" >&2
  return 0
}

SCRATCH=""
cleanup() { [[ -z "$SCRATCH" ]] || rm -rf "$SCRATCH"; }
trap cleanup EXIT

ROOT=""
if [[ $STDIN_MODE -eq 0 ]]; then
  if [[ $HAS_ROOT -eq 1 ]]; then
    ROOT="$ROOT_ARG"
  else
    START="${AGENT_WORKSPACE_DIR:-${CLAUDE_PROJECT_DIR:-$PWD}}"
    ROOT="$(git -C "$START" rev-parse --show-toplevel 2>/dev/null | tr -d '\r')"
    [[ -n "$ROOT" ]] || ROOT="$START"
  fi
  if [[ ! -d "$ROOT" ]]; then
    echo "ERROR: --root is not a directory: $ROOT" >&2
    exit 2
  fi
fi

phys() {
  local p="$1" dir n=0 target
  if command -v realpath >/dev/null 2>&1; then
    realpath -- "$p" 2>/dev/null && return 0
  fi
  while [[ -L "$p" && $n -lt 40 ]]; do
    target="$(readlink "$p")" || return 1
    case "$target" in
      /*) p="$target" ;;
      *) p="$(dirname "$p")/$target" ;;
    esac
    n=$((n + 1))
  done
  if [[ -d "$p" ]]; then
    (CDPATH='' cd -- "$p" && pwd -P)
  else
    dir="$(CDPATH='' cd -- "$(dirname "$p")" && pwd -P)" || return 1
    printf '%s/%s\n' "$dir" "$(basename "$p")"
  fi
}

classify_root() {
  local root_p home_p why=""
  root_p="$(CDPATH='' cd -- "$ROOT" && pwd -P)" || return 0
  if [[ -n "${HOME:-}" && -d "$HOME" ]]; then
    home_p="$(CDPATH='' cd -- "$HOME" && pwd -P)"
    if [[ "$root_p" == "$home_p" ]]; then
      why="the root is \$HOME"
    elif [[ "$root_p" == "/" || "$home_p/" == "$root_p/"* ]]; then
      why="the root is an ancestor of \$HOME"
    fi
  fi
  if [[ -z "$why" ]] && ! git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    why="the root is not inside a git work tree"
  fi
  if [[ -n "$why" ]]; then
    echo "not applicable: $why ($root_p); no convention home applies" >&2
    exit 5
  fi
}

trim() {
  TRIMMED="${1#$'\xEF\xBB\xBF'}"
  TRIMMED="${TRIMMED#"${TRIMMED%%[![:space:]]*}"}"
  TRIMMED="${TRIMMED%"${TRIMMED##*[![:space:]]}"}"
}

is_pure_shim() {
  local line seen=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    trim "$line"
    line="$TRIMMED"
    [[ -z "$line" ]] && continue
    [[ "$line" == "@AGENTS.md" ]] || return 1
    seen=1
  done <"$1"
  [[ $seen -eq 1 ]]
}

scan_file() {
  local file="$1" line in_region=0 regions=0 pointers=0 declined=0 rest
  SCAN_STATE="none"
  SCAN_TOKEN=""
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    line="${line:0:$MAX_LINE}"
    trim "$line"
    case "$TRIMMED" in
      "$BEGIN_MARKER")
        if [[ $in_region -eq 1 ]]; then
          SCAN_STATE="nested"
          return 0
        fi
        in_region=1
        regions=$((regions + 1))
        continue
        ;;
      "$END_MARKER")
        in_region=0
        continue
        ;;
      declined)
        [[ $in_region -eq 1 ]] && declined=1
        continue
        ;;
      *) ;;
    esac
    [[ $in_region -eq 1 ]] || continue
    case "$line" in
      *\`*\`*)
        pointers=$((pointers + 1))
        if [[ $pointers -eq 1 ]]; then
          rest="${line#*\`}"
          SCAN_TOKEN="${rest%%\`*}"
        fi
        ;;
      *) ;;
    esac
  done <"$file"
  if [[ $in_region -eq 1 ]]; then
    SCAN_STATE="unterminated"
  elif [[ $regions -eq 0 ]]; then
    SCAN_STATE="none"
  elif [[ $declined -eq 1 && $pointers -gt 0 ]]; then
    SCAN_STATE="mixed"
  elif [[ $declined -eq 1 ]]; then
    SCAN_STATE="declined"
  elif [[ $pointers -eq 0 ]]; then
    SCAN_STATE="empty"
  elif [[ $pointers -eq 1 ]]; then
    SCAN_STATE="one"
  else
    SCAN_STATE="many"
  fi
}

valid_home() {
  local t="$1" seg bare rest
  INVALID_REASON=""
  case "$t" in
    /*) INVALID_REASON="absolute path" ;;
    '~'*) INVALID_REASON="home-relative (~) path" ;;
    *\\*) INVALID_REASON="backslash" ;;
    *:*) INVALID_REASON="drive letter or colon" ;;
    *) ;;
  esac
  [[ -z "$INVALID_REASON" ]] || return 1
  t="${t%/}"
  if [[ -z "$t" ]]; then
    INVALID_REASON="empty"
    return 1
  fi
  rest="$t/"
  while [[ -n "$rest" ]]; do
    seg="${rest%%/*}"
    rest="${rest#*/}"
    bare="$seg"
    while [[ "$bare" == ?*. ]]; do bare="${bare%.}"; done
    case "$bare" in
      [.][Gg][Ii][Tt])
        INVALID_REASON="a .git segment"
        return 1
        ;;
      *) ;;
    esac
    case "$seg" in
      "")
        INVALID_REASON="empty path segment"
        return 1
        ;;
      . | ..)
        INVALID_REASON="dot segment ($seg)"
        return 1
        ;;
      *[!A-Za-z0-9._-]*)
        INVALID_REASON="characters outside [A-Za-z0-9._/-]"
        return 1
        ;;
      *) ;;
    esac
  done
  return 0
}

committed_file() {
  local entry mode
  entry="$(git -C "$ROOT" ls-tree "$REF" -- "$1" 2>/dev/null)" || return 1
  mode="${entry%% *}"
  case "$mode" in
    100644 | 100755) git -C "$ROOT" show --end-of-options "$REF:./$1" >"$2" 2>/dev/null ;;
    *) return 1 ;;
  esac
}

scan_automation_json() {
  local file="$1" raw="" text=""
  SCAN_STATE="none"
  SCAN_TOKEN=""
  IFS= read -r -d '' text <"$file" || true
  if [[ "$text" != *'"conventions"'* || "$text" != *'"home"'* ]]; then
    return 0
  fi
  if command -v jq >/dev/null 2>&1; then
    if ! raw="$(jq -r 'if (type == "object") and (.conventions | type == "object") and (.conventions | has("home")) then (if .conventions.home == null then "none:" elif (.conventions.home | type) == "string" then "one:" + .conventions.home else "invalid_type:" end) else "none:" end' "$file" 2>/dev/null)"; then
      SCAN_STATE="unparsed"
      return 0
    fi
  elif command -v node >/dev/null 2>&1; then
    if ! raw="$(node -e 'const fs=require("node:fs");try{const d=JSON.parse(fs.readFileSync(process.argv[1],"utf8").replace(/^\uFEFF/,""));const c=d&&typeof d==="object"&&!Array.isArray(d)?d.conventions:null;if(!c||typeof c!=="object"||Array.isArray(c)||!Object.hasOwn(c,"home")||c.home===null)console.log("none:");else if(typeof c.home==="string")console.log("one:"+c.home);else console.log("invalid_type:");}catch{console.log("unparsed:");}' "$file" 2>/dev/null)"; then
      SCAN_STATE="unparsed"
      return 0
    fi
  elif command -v python3 >/dev/null 2>&1; then
    if ! raw="$(python3 -I -c 'import json,sys
try:
 d=json.load(open(sys.argv[1],encoding="utf-8-sig"))
 c=d.get("conventions") if isinstance(d,dict) else None
 if not isinstance(c,dict) or "home" not in c or c["home"] is None: print("none:")
 elif isinstance(c["home"],str): print("one:"+c["home"])
 else: print("invalid_type:")
except Exception: print("unparsed:")' "$file" 2>/dev/null)"; then
      SCAN_STATE="unparsed"
      return 0
    fi
  else
    SCAN_STATE="no_parser"
    return 0
  fi
  raw="${raw%$'\r'}"
  case "$raw" in
    one:*)
      SCAN_STATE="one"
      SCAN_TOKEN="${raw#one:}"
      ;;
    invalid_type:*)
      SCAN_STATE="invalid_type"
      ;;
    unparsed:*)
      SCAN_STATE="unparsed"
      ;;
    *) ;;
  esac
}

AUTO_STATE="none"
AUTO_TOKEN=""
AUTO_FILE=""
AGENTS_STATE="none"
AGENTS_TOKEN=""
CLAUDE_STATE="none"
CLAUDE_TOKEN="" # gitleaks:allow (false-positive: an empty parser state, no secret)
CLAUDE_SHIM=0
CLAUDE_SAME=0
AGENTS_FILE=""
CLAUDE_FILE=""

if [[ $STDIN_MODE -eq 1 ]]; then
  SCRATCH="$(mktemp -d)" || exit 2
  cat >"$SCRATCH/AGENTS.md"
  AGENTS_FILE="$SCRATCH/AGENTS.md"
else
  classify_root
  if [[ $HAS_REF -eq 1 ]]; then
    if ! git -C "$ROOT" rev-parse --verify --quiet --end-of-options "$REF^{commit}" >/dev/null; then
      echo "ERROR: --ref does not resolve to a commit: $REF" >&2
      exit 2
    fi
    SCRATCH="$(mktemp -d)" || exit 2
    committed_file automation.json "$SCRATCH/automation.json" && AUTO_FILE="$SCRATCH/automation.json"
    committed_file AGENTS.md "$SCRATCH/AGENTS.md" && AGENTS_FILE="$SCRATCH/AGENTS.md"
    committed_file CLAUDE.md "$SCRATCH/CLAUDE.md" && CLAUDE_FILE="$SCRATCH/CLAUDE.md"
  else
    [[ ! -L "$ROOT/automation.json" && -f "$ROOT/automation.json" ]] && AUTO_FILE="$ROOT/automation.json"
    [[ -f "$ROOT/AGENTS.md" ]] && AGENTS_FILE="$ROOT/AGENTS.md"
    [[ -f "$ROOT/CLAUDE.md" ]] && CLAUDE_FILE="$ROOT/CLAUDE.md"
    if [[ -n "$AGENTS_FILE" && -n "$CLAUDE_FILE" && "$(phys "$AGENTS_FILE")" == "$(phys "$CLAUDE_FILE")" ]]; then
      CLAUDE_SAME=1
      CLAUDE_FILE=""
    fi
  fi
fi

if [[ -n "$AUTO_FILE" ]]; then
  scan_automation_json "$AUTO_FILE"
  AUTO_STATE="$SCAN_STATE"
  AUTO_TOKEN="$SCAN_TOKEN"
fi
if [[ -n "$AGENTS_FILE" ]]; then
  scan_file "$AGENTS_FILE"
  AGENTS_STATE="$SCAN_STATE"
  AGENTS_TOKEN="$SCAN_TOKEN"
fi
if [[ -n "$CLAUDE_FILE" ]]; then
  if is_pure_shim "$CLAUDE_FILE"; then
    CLAUDE_SHIM=1
  else
    scan_file "$CLAUDE_FILE"
    CLAUDE_STATE="$SCAN_STATE"
    CLAUDE_TOKEN="$SCAN_TOKEN"
  fi
fi

if [[ $STDIN_MODE -eq 1 ]]; then
  explain "source:    stdin"
elif [[ $HAS_REF -eq 1 ]]; then
  explain "root:      $ROOT at $REF"
else
  explain "root:      $ROOT"
fi
explain "automation.json: $AUTO_STATE"
explain "AGENTS.md: $AGENTS_STATE"
if [[ $CLAUDE_SAME -eq 1 ]]; then
  explain "CLAUDE.md: the same file as AGENTS.md (not read twice)"
elif [[ $CLAUDE_SHIM -eq 1 ]]; then
  explain "CLAUDE.md: pure @AGENTS.md shim (not consulted)"
else
  explain "CLAUDE.md: $CLAUDE_STATE"
fi

if [[ "$AUTO_STATE" != "none" ]]; then
  CHOSEN="automation.json"
  STATE="$AUTO_STATE"
  TOKEN="$AUTO_TOKEN"
elif [[ "$AGENTS_STATE" == "none" ]]; then
  CHOSEN="CLAUDE.md"
  STATE="$CLAUDE_STATE"
  TOKEN="$CLAUDE_TOKEN"
else
  CHOSEN="AGENTS.md"
  STATE="$AGENTS_STATE"
  TOKEN="$AGENTS_TOKEN"
  if [[ "$CLAUDE_STATE" != "none" ]]; then
    echo "duplicate: CLAUDE.md also carries a convention-home region; AGENTS.md is canonical, remove the CLAUDE.md copy" >&2
  fi
fi
[[ $STDIN_MODE -eq 1 ]] && CHOSEN="stdin"
explain "chosen:    $CHOSEN ($STATE)"

case "$STATE" in
  no_parser)
    echo "FAIL: automation.json could not be read because jq, node, or python3 is required" >&2
    exit 3
    ;;
  unparsed)
    echo "FAIL: $CHOSEN could not be parsed as JSON" >&2
    exit 3
    ;;
  invalid_type)
    echo "FAIL: conventions.home in $CHOSEN must be a repo-relative directory string" >&2
    exit 3
    ;;
  none)
    echo "no convention-home region in AGENTS.md or CLAUDE.md under ${ROOT:-stdin}; ask the operator for the home" >&2
    exit 1
    ;;
  empty)
    echo "convention-home region in $CHOSEN has no pointer line; ask the operator for the home" >&2
    exit 1
    ;;
  declined)
    echo "declined: convention-home region in $CHOSEN records that this repository declined a home; use the bundled defaults and do not ask again" >&2
    exit 4
    ;;
  mixed)
    echo "FAIL: convention-home region in $CHOSEN holds both a declined line and a pointer line; keep one" >&2
    exit 3
    ;;
  many)
    echo "FAIL: two pointer lines in one convention-home region ($CHOSEN); keep exactly one" >&2
    exit 3
    ;;
  unterminated)
    echo "FAIL: convention-home region in $CHOSEN has a BEGIN marker with no END marker" >&2
    exit 3
    ;;
  nested)
    echo "FAIL: convention-home region in $CHOSEN opens a second BEGIN marker before its END" >&2
    exit 3
    ;;
  *) ;;
esac

if ! valid_home "$TOKEN"; then
  echo "FAIL: invalid pointer path in $CHOSEN (${INVALID_REASON}); a home is a repo-relative directory of [A-Za-z0-9._-] segments" >&2
  exit 3
fi
HOME_DIR="${TOKEN%/}"
explain "token:     $TOKEN"

if [[ $STDIN_MODE -eq 1 ]]; then
  :
elif [[ $HAS_REF -eq 1 ]]; then
  if [[ "$(git -C "$ROOT" cat-file -t "$REF:./$HOME_DIR" 2>/dev/null)" != "tree" ]]; then
    echo "FAIL: pointer target directory missing: $HOME_DIR (named in $CHOSEN, not found at $REF)" >&2
    exit 3
  fi
elif [[ ! -d "$ROOT/$HOME_DIR" ]]; then
  echo "FAIL: pointer target directory missing: $HOME_DIR (named in $CHOSEN, not found under $ROOT)" >&2
  exit 3
elif [[ "$(phys "$ROOT/$HOME_DIR")" != "$(phys "$ROOT")/$HOME_DIR" ]]; then
  echo "FAIL: pointer target is reached through a symlink, or named in a case other than on disk: $HOME_DIR (named in $CHOSEN); bind the real directory as spelled on disk" >&2
  exit 3
fi

printf '%s\n' "$HOME_DIR"
