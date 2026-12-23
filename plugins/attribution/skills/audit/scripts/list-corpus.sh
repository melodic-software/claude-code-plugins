#!/usr/bin/env bash
# Exit: 0 on a clean run (with corpus or empty), 2 on usage or target error.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ ! -r "$SCRIPT_DIR/lib.sh" ]]; then
  echo "list-corpus.sh: cannot read $SCRIPT_DIR/lib.sh" >&2
  for arg in "$@"; do
    if [[ "$arg" == "--show-config" ]]; then
      echo "detector unavailable"
      exit 0
    fi
  done
  exit 2
fi
# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"

TARGET=""
PATHS_FILE=""
REPO_DIR=""
SHOW_CONFIG=0

usage() {
  cat <<'EOF'
list-corpus.sh — enumerate tracked markdown minus the categorical carve-outs.

Usage:
  list-corpus.sh [target] [--repo DIR] [--paths-file F] [--unattended] [--show-config]

  target          file or directory to scan (default: the whole repository)
  --repo DIR      scan DIR as if run from inside it: the corpus root is DIR's
                  git top level, the default scope is DIR, a relative target
                  resolves against DIR, and the config cascade is read from
                  that top level (overrides CLAUDE_PROJECT_DIR)
  --paths-file F  read candidate paths from F, one per line, instead of a
                  target; entries need not be tracked (the eval harness feeds
                  its own fixtures this way); the built-in and configured
                  carve-outs still apply, the bundled fixture default does not
  --unattended    non-interactive caller marker; the script never prompts,
                  so the output is identical with or without it
  --show-config   print the effective config per layer, then exit

Output: JSON on stdout — {target, root, files, declined, counts}. Diagnostics
go to stderr. Exit 2 is usage or an unusable target, never "no files found".
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --paths-file)
      require_opt_value "list-corpus.sh" "$@"
      PATHS_FILE="$2"
      shift 2
      ;;
    --repo)
      require_opt_value "list-corpus.sh" "$@"
      REPO_DIR="$2"
      shift 2
      ;;
    --unattended)
      shift
      ;;
    --show-config)
      SHOW_CONFIG=1
      shift
      ;;
    --help | -h)
      usage
      exit 0
      ;;
    -*)
      echo "list-corpus.sh: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
    *)
      if [[ -n "$TARGET" ]]; then
        echo "list-corpus.sh: only one target is accepted (got '$TARGET' and '$1')" >&2
        exit 2
      fi
      TARGET="$1"
      shift
      ;;
  esac
done

if [[ -n "$PATHS_FILE" && -n "$TARGET" ]]; then
  echo "list-corpus.sh: --paths-file replaces the target; pass one or the other" >&2
  exit 2
fi

if [[ -n "$REPO_DIR" ]]; then
  if [[ -n "$PATHS_FILE" && "$PATHS_FILE" != /* ]]; then
    PATHS_FILE="$PWD/$PATHS_FILE"
  fi
  if [[ ! -d "$REPO_DIR" ]] || ! cd -- "$REPO_DIR"; then
    echo "list-corpus.sh: --repo is not a directory: $REPO_DIR" >&2
    exit 2
  fi
  [[ -n "$TARGET" || -n "$PATHS_FILE" ]] || TARGET="$PWD"
fi

anchor_dir() {
  if [[ -d "$TARGET" ]]; then
    printf '%s' "$TARGET"
  elif [[ -f "$TARGET" ]]; then
    dirname "$TARGET"
  else
    printf '%s' "$PWD"
  fi
}

ROOT="$(git -C "$(anchor_dir)" rev-parse --show-toplevel 2>/dev/null || true)"
[[ -n "$ROOT" ]] || ROOT="$PWD"

CONFIG_ROOT="${CLAUDE_PROJECT_DIR:-$ROOT}"
[[ -z "$REPO_DIR" ]] || CONFIG_ROOT="$ROOT"

cfg_layers_init "$CONFIG_ROOT"

DEFAULT_EXCLUDED=('**/fixtures/**' '**/__fixtures__/**' '**/testdata/**' '**/evals/**' '**/CHANGELOG.md')
DEFAULT_REASONS=('test-fixture tree' 'test-fixture tree' 'test-fixture tree' 'eval tree' 'changelog')
EXCLUDED_GLOBS=("${DEFAULT_EXCLUDED[@]}")
cfg_list EXCLUDED_GLOBS excluded_paths
EXCLUDED_FROM="$CFG_SOURCE"

VENDOR_GLOB='**/vendor/**'
VENDOR_REASON='vendored tree (built-in carve-out; upstream owns this text)'
ATTR_PATTERN='linguist-vendored'
ATTR_REASON='marked linguist-vendored in gitattributes (built-in carve-out)'

if [[ "$SHOW_CONFIG" -eq 1 ]]; then
  cfg_layers_print
  echo "Corpus root: $ROOT"
  echo "Config root: $CONFIG_ROOT"
  echo "Built-in carve-out: $VENDOR_GLOB"
  echo "Built-in carve-out: $ATTR_PATTERN (gitattributes)"
  echo "Effective: excluded_paths=${EXCLUDED_GLOBS[*]:-} $(cfg_from_label "$EXCLUDED_FROM")"
  exit 0
fi

CANDIDATES=()
DEFAULT_BASE=""
DEFAULT_OFF=0

declare -A GIT_PLACED=()

# Sets REPLY to the path relative to ROOT, or to the path as written when git
# does not place it under ROOT.
rel_to_root() {
  local p="$1" dir base="" placed
  if [[ -d "$p" ]]; then
    dir="$p"
  elif [[ "$p" == *[\\:$'\n']* ]]; then
    # Windows spellings: dirname there also splits on a backslash and a drive.
    # A newline: command substitution drops the trailing ones.
    dir="$(dirname -- "$p")"
    dir="${dir:-.}"
    base="$(basename -- "$p")"
  else
    dir_of "$p"
    dir="$REPLY"
    base="${p%"${p##*[!/]}"}"
    base="${base##*/}"
  fi
  if [[ -z "${GIT_PLACED[$dir]+x}" ]]; then
    GIT_PLACED["$dir"]="$(git -C "$dir" rev-parse --show-prefix --show-toplevel 2>/dev/null)" ||
      GIT_PLACED["$dir"]=""
  fi
  placed="${GIT_PLACED[$dir]}"
  REPLY="$p"
  if [[ -n "$placed" && "${placed#*$'\n'}" == "$ROOT" ]]; then
    REPLY="${placed%%$'\n'*}$base"
  fi
  while [[ "$REPLY" == *$'\n' ]]; do REPLY="${REPLY%$'\n'}"; done
}

tracked_markdown() {
  git -C "$ROOT" -c core.quotePath=false ls-files -- '*.md' 2>/dev/null
}

if [[ -n "$PATHS_FILE" ]]; then
  if [[ ! -r "$PATHS_FILE" ]]; then
    echo "list-corpus.sh: cannot read --paths-file: $PATHS_FILE" >&2
    exit 2
  fi
  DEFAULT_OFF=1
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    rel_to_root "$line"
    CANDIDATES+=("$REPLY")
  done <"$PATHS_FILE"
elif [[ -z "$TARGET" || -d "$TARGET" ]]; then
  prefix=""
  if [[ -n "$TARGET" ]]; then
    rel_to_root "$TARGET"
    prefix="$REPLY"
  fi
  prefix="${prefix%/}"
  DEFAULT_BASE="$prefix"
  mapfile -t CANDIDATES < <(tracked_markdown | PREFIX="$prefix" LC_ALL=C awk '
    $0 != "" && (ENVIRON["PREFIX"] == "" || index($0, ENVIRON["PREFIX"] "/") == 1)')
elif [[ -f "$TARGET" ]]; then
  DEFAULT_OFF=1
  rel_to_root "$TARGET"
  CANDIDATES+=("$REPLY")
else
  echo "list-corpus.sh: target does not exist: $TARGET" >&2
  exit 2
fi

flagged_candidates() {
  local c
  for c in ${CANDIDATES[@]+"${CANDIDATES[@]}"}; do
    if [[ -f "$ROOT/$c" ]]; then
      printf '1\t%s\n' "$c"
    else
      printf '0\t%s\n' "$c"
    fi
  done
}

vendored_attr_lines() {
  [[ "${#CANDIDATES[@]}" -gt 0 ]] && command -v git >/dev/null 2>&1 || return 0
  printf '%s\0' "${CANDIDATES[@]}" |
    git -C "$ROOT" check-attr -z --stdin linguist-vendored 2>/dev/null | tr '\0' '\n'
}

EXCLUDED_REASONS=()
if [[ -n "$EXCLUDED_FROM" ]]; then
  for _ in ${EXCLUDED_GLOBS[@]+"${EXCLUDED_GLOBS[@]}"}; do
    EXCLUDED_REASONS+=("excluded_paths (config cascade)")
  done
else
  for reason in "${DEFAULT_REASONS[@]}"; do
    EXCLUDED_REASONS+=("excluded_paths (bundled default: $reason)")
  done
fi

join_lines() {
  [[ $# -eq 0 ]] || printf '%s\n' "$@"
}

LC_TARGET="${TARGET:-${PATHS_FILE:-$ROOT}}" LC_ROOT="$ROOT" \
  LC_VENDOR_GLOB="$VENDOR_GLOB" LC_VENDOR_REASON="$VENDOR_REASON" \
  LC_ATTR_PATTERN="$ATTR_PATTERN" LC_ATTR_REASON="$ATTR_REASON" \
  LC_GLOBS="$(join_lines ${EXCLUDED_GLOBS[@]+"${EXCLUDED_GLOBS[@]}"})" \
  LC_REASONS="$(join_lines ${EXCLUDED_REASONS[@]+"${EXCLUDED_REASONS[@]}"})" \
  LC_SCOPED="$([[ -z "$EXCLUDED_FROM" ]] && echo 1)" \
  LC_DEFAULT_OFF="$DEFAULT_OFF" LC_DEFAULT_BASE="$DEFAULT_BASE" \
  LC_ALL=C awk '
# Bash case-pattern semantics: * and ? cross "/", [..] is a class, \ escapes.
function glob_re(g,    out, n, i, j, c) {
  out = ""
  n = length(g)
  for (i = 1; i <= n; i++) {
    c = substr(g, i, 1)
    if (c == "*") {
      out = out ".*"
    } else if (c == "?") {
      out = out "."
    } else if (c == "\\" && i < n) {
      i++
      out = out lit(substr(g, i, 1))
    } else if (c == "[") {
      j = i + 1
      if (substr(g, j, 1) == "!" || substr(g, j, 1) == "^") j++
      if (substr(g, j, 1) == "]") j++
      while (j <= n && substr(g, j, 1) != "]") {
        if (substr(g, j, 2) == "[:" && index(substr(g, j + 2), ":]") > 0) {
          j += index(substr(g, j + 2), ":]") + 2
        }
        j++
      }
      if (j > n) {
        out = out lit(c)
      } else {
        c = substr(g, i + 1, j - i - 1)
        if (substr(c, 1, 1) == "!") c = "^" substr(c, 2)
        out = out "[" c "]"
        i = j
      }
    } else {
      out = out lit(c)
    }
  }
  return out
}
function lit(c) {
  return index("\\^$.|+(){}[]", c) > 0 ? "\\" c : c
}
function glob_match(path, k) {
  if (path == pat[k] || path ~ re[k]) return 1
  return (k in bare_re) && path ~ bare_re[k]
}
function compile(k, g) {
  pat[k] = g
  re[k] = "^" glob_re(g) "$"
  if (substr(g, 1, 3) == "**/") bare_re[k] = "^" glob_re(substr(g, 4)) "$"
}
function decline(p, reason) {
  if (!(p in decl_count)) {
    decl_order[++ndecl] = p
    decl_count[p] = 0
    decl_reason[p] = reason
  }
  decl_count[p]++
  declined++
}
function json_str(s,    out, i, c) {
  if (s !~ /[\\"\t\r]/) return "\"" s "\""
  out = ""
  for (i = 1; i <= length(s); i++) {
    c = substr(s, i, 1)
    if (c == "\\") c = "\\\\"
    else if (c == "\"") c = "\\\""
    else if (c == "\t") c = "\\t"
    else if (c == "\r") c = "\\r"
    out = out c
  }
  return "\"" out "\""
}
function json_array(items, n,    i, out) {
  if (n == 0) return "[]"
  out = "["
  for (i = 1; i <= n; i++) out = out (i > 1 ? "," : "") "\n    " items[i]
  return out "\n  ]"
}
BEGIN {
  compile(0, ENVIRON["LC_VENDOR_GLOB"])
  nglobs = split(ENVIRON["LC_GLOBS"], globs, "\n")
  split(ENVIRON["LC_REASONS"], reasons, "\n")
  for (k = 1; k <= nglobs; k++) compile(k, globs[k])
  scoped = ENVIRON["LC_SCOPED"] == "1"
  default_off = ENVIRON["LC_DEFAULT_OFF"] == "1"
  base = ENVIRON["LC_DEFAULT_BASE"]
}
FILENAME == ARGV[1] {
  slot = (FNR - 1) % 3
  if (slot == 0) attr_path = $0
  else if (slot == 2 && ($0 == "set" || $0 == "true")) vendored[attr_path] = 1
  next
}
{
  exists = substr($0, 1, 1) == "1"
  candidate = substr($0, 3)
  if (candidate !~ /\.md$/) { decline(candidate, "not markdown"); next }
  if (!exists) { decline(candidate, "path does not exist"); next }
  if (glob_match(candidate, 0)) { decline(pat[0], ENVIRON["LC_VENDOR_REASON"]); next }
  if (candidate in vendored) { decline(ENVIRON["LC_ATTR_PATTERN"], ENVIRON["LC_ATTR_REASON"]); next }
  subject = candidate
  if (scoped) {
    if (default_off) subject = ""
    else if (base != "" && index(candidate, base "/") == 1) subject = substr(candidate, length(base) + 2)
  }
  if (subject != "") {
    for (k = 1; k <= nglobs; k++) {
      if (globs[k] != "" && glob_match(subject, k)) {
        decline(globs[k], reasons[k])
        next
      }
    }
  }
  files[++nfiles] = json_str(candidate)
}
END {
  for (i = 1; i <= ndecl; i++) {
    p = decl_order[i]
    items[i] = "{\"path_pattern\": " json_str(p) ", \"count\": " decl_count[p] ", \"reason\": " json_str(decl_reason[p]) "}"
  }
  printf "{\n"
  printf "  \"target\": %s,\n", json_str(ENVIRON["LC_TARGET"])
  printf "  \"root\": %s,\n", json_str(ENVIRON["LC_ROOT"])
  printf "  \"files\": %s,\n", json_array(files, nfiles)
  printf "  \"declined\": %s,\n", json_array(items, ndecl)
  printf "  \"counts\": {\"considered\": %d, \"included\": %d, \"declined\": %d}\n", nfiles + declined, nfiles, declined
  printf "}\n"
}
' <(vendored_attr_lines) <(flagged_candidates)
