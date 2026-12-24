#!/usr/bin/env bash

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

now_ms() {
  local ms
  ms="$(date +%s%3N 2>/dev/null)"
  if [[ "$ms" =~ ^[0-9]+$ ]]; then
    printf '%s\n' "$ms"
  else
    printf '%s000\n' "$(date +%s)"
  fi
}
START_MS="$(now_ms)"

# shellcheck source=./lib/discover.sh
. "$SCRIPT_DIR/lib/discover.sh"

usage() {
  cat <<'EOF'
detect.sh — deterministic fact emitter for instruction-placement's audit.

Usage:
  detect.sh [--root <dir>] [--tier core|expanded] [--json] [--unattended]
            [--] [<path>...]
  detect.sh identity [--root <dir>] --file <path> --start <n>
                     --direction demote|promote --destination <rung>

  --root <dir>       repository root (default: cwd)
  --repo <dir>       the same as --root
  --tier core        instruction surfaces only; skip ordinary documentation
  --tier expanded    instruction surfaces plus tracked documentation (default)
  <path>...          emit facts for exactly these files, ignoring tier
  --json             print one candidate-handoff/v1 envelope instead of the TSV
  --unattended       strictly read-only, never prompts

Records (TSV, sorted, deterministic):
  FILE     path  tier  total_lines
  SECTION  path  start  end  level  heading
  SIGNAL   path  start  normative_hits  markers
  HINT     path  start  kind  value          kind: ext | dir | lang
  RULE     path  scope  globs                scope: scoped | unscoped
  SKIP     path  reason
  SUMMARY  files_swept  files_skipped  sections  rules
  IDENTITY path  start  check  claim  anchor/v1  finding_id  heading_path
                                                 (identity subcommand only)

identity rungs: path-scoped-rule, nested-agents-md, skill, linter, deletion.

Facts only — this script classifies nothing and proposes nothing. --json maps
the facts to candidates by fixed rules (docs/contracts/candidate-handoff/
adopters/instruction-placement.md); a check it cannot run becomes a gaps[]
entry and the envelope still exits 0.

Exit: 0 success; 2 usage error.
EOF
}

die() {
  printf 'ERROR: %s\n' "$1" >&2
  exit 2
}

ROOT="$PWD"
TIER="expanded"
JSON=0
declare -a EXPLICIT=()
IDENTITY=0
ID_FILE="" ID_START="" ID_DIRECTION="" ID_RUNG=""

id_die() {
  printf 'ERROR: %s\n' "$1" >&2
  usage >&2
  exit 2
}

if [[ "${1:-}" == "identity" ]]; then
  IDENTITY=1
  shift
  while [[ $# -gt 0 ]]; do
    [[ $# -lt 2 ]] && id_die "$1 needs a value"
    case "$1" in
      --root | --repo) ROOT="$2" ;;
      --file) ID_FILE="$2" ;;
      --start) ID_START="$2" ;;
      --direction) ID_DIRECTION="$2" ;;
      --destination) ID_RUNG="$2" ;;
      *) id_die "unknown argument: $1" ;;
    esac
    shift 2
  done
  [[ -n "$ID_FILE" ]] || id_die "--file is required"
  [[ "$ID_FILE" != /* ]] || id_die "--file must be a path relative to --root: $ID_FILE"
  [[ "$ID_START" =~ ^[0-9]+$ ]] || id_die "--start must be an integer"
  case "$ID_DIRECTION" in
    demote | promote) ;;
    *) id_die "--direction must be demote or promote" ;;
  esac
  case "$ID_RUNG" in
    path-scoped-rule | nested-agents-md | skill | linter | deletion) ;;
    *) id_die "--destination must be path-scoped-rule, nested-agents-md, skill, linter, or deletion" ;;
  esac
  case "/$ID_FILE/" in
    */./* | */../* | *//* | *\\*) id_die "--file must be a canonical relative path (no ., .., empty or backslash segments): $ID_FILE" ;;
    *) ;;
  esac
  command -v sha256sum >/dev/null 2>&1 || command -v shasum >/dev/null 2>&1 ||
    id_die "identity needs sha256sum or shasum"
  EXPLICIT=("$ID_FILE")
fi

while [[ $IDENTITY -eq 0 && $# -gt 0 ]]; do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --root | --repo)
      [[ $# -lt 2 ]] && die "$1 needs a path"
      ROOT="$2"
      shift 2
      ;;
    --json)
      JSON=1
      shift
      ;;
    --unattended)
      export GIT_OPTIONAL_LOCKS=0 GIT_TERMINAL_PROMPT=0
      shift
      ;;
    --tier)
      [[ $# -lt 2 ]] && die "--tier needs core or expanded"
      case "$2" in
        core | expanded) TIER="$2" ;;
        *) die "--tier must be core or expanded" ;;
      esac
      shift 2
      ;;
    --)
      shift
      EXPLICIT+=("$@")
      break
      ;;
    -*) die "unknown argument: $1" ;;
    *)
      EXPLICIT+=("$1")
      shift
      ;;
  esac
done

[[ -d "$ROOT" ]] || die "--root is not a directory: $ROOT"
cd "$ROOT" || die "cannot enter --root: $ROOT"

is_excluded() {
  case "$1" in
    */evals/fixtures/* | evals/fixtures/* | \
      */node_modules/* | node_modules/* | \
      */vendor/* | vendor/* | \
      .git/* | \
      CHANGELOG.md | */CHANGELOG.md) return 0 ;;
    *) return 1 ;;
  esac
}

classify_tier() {
  case "$1" in
    CLAUDE.md | AGENTS.md | CLAUDE.local.md | .claude/CLAUDE.md | \
      */CLAUDE.md | */AGENTS.md | */CLAUDE.local.md | \
      .claude/rules/*.md | */.claude/rules/*.md) TIER_OF=core ;;
    CONTRIBUTING.md | SECURITY.md | ARCHITECTURE.md | CONVENTIONS.md | \
      *guidelines*.md | *Guidelines*.md | \
      *conventions*.md | *Conventions*.md | \
      *standards*.md | *Standards*.md | \
      *style*.md | *Style*.md) TIER_OF=named ;;
    docs/*.md | documentation/*.md | .github/*.md) TIER_OF=docs ;;
    */README.md) TIER_OF=module-readme ;;
    *) TIER_OF=other ;;
  esac
}

declare -a FILES=()
SKIPPED=0
SKIP_ROWS="$(mktemp)"
ROWS="$(mktemp)"
GAPS="$(mktemp)"
WC_COUNTS="$(mktemp)"
trap 'rm -f "$SKIP_ROWS" "$ROWS" "$GAPS" "$WC_COUNTS"' EXIT

skip_row() {
  printf 'SKIP\t%s\t%s\n' "$1" "$2" >>"$SKIP_ROWS"
  SKIPPED=$((SKIPPED + 1))
}

gap_row() {
  printf '%s\t%s\t%s\n' "$1" "$2" "$3" >>"$GAPS"
}

if ((${#EXPLICIT[@]} > 0)); then
  for f in "${EXPLICIT[@]}"; do
    f="${f#./}"
    case "/$f/" in
      //* | */../* | *\\* | /[A-Za-z]:*)
        if ((JSON)); then
          gap_row outside-read-root "$f" "a named path that is absolute or leaves the read root has no root-relative location, so it was not read"
          continue
        fi
        ;;
      *) ;;
    esac
    if [[ ! -f "$f" ]]; then
      skip_row "$f" "not a readable file"
      gap_row file-unreadable "$f" "the named path is not a readable file under the read root"
      continue
    fi
    FILES+=("$f")
  done
else
  if ! command -v git >/dev/null 2>&1; then
    gap_row tool-missing git "git is not on PATH, so tracked status is unknown and every markdown file under the read root was swept"
  elif ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    gap_row not-a-repository git "$PWD is not a git work tree, so tracked status is unknown and every markdown file under it was swept"
  fi
  tracked="$(git ls-files -z -- '*.md' 2>/dev/null | tr '\0' '\n')"
  if [[ -z "$tracked" && -z "$(git ls-files 2>/dev/null | head -n 1)" ]]; then
    tracked="$(find . -type f -name '*.md' 2>/dev/null | sed 's|^\./||')"
  fi
  while IFS= read -r f; do
    [[ -z "$f" ]] && continue
    [[ "$f" == *.md ]] || continue
    if is_excluded "$f"; then
      skip_row "$f" "excluded by corpus rules"
      continue
    fi
    classify_tier "$f"
    if [[ "$TIER" == "core" && "$TIER_OF" != "core" ]]; then
      skip_row "$f" "outside the core tier"
      continue
    fi
    FILES+=("$f")
  done <<<"$tracked"

  listed=$'\n'"$tracked"$'\n'
  while IFS= read -r r; do
    [[ -z "$r" ]] && continue
    [[ "$listed" == *$'\n'"$r"$'\n'* ]] && continue
    is_excluded "$r" && continue
    classify_tier "$r"
    [[ "$TIER" == "core" && "$TIER_OF" != "core" ]] && continue
    FILES+=("$r")
  done < <(ip_discover_rules .)
fi

emit_file_facts() {
  local -a args=()
  local f
  for f in "$@"; do
    case "$f" in
      /*) args+=("$f") ;;
      *) args+=("./$f") ;;
    esac
  done
  wc -l -- "${args[@]}" >"$WC_COUNTS" 2>/dev/null </dev/null
  IP_WC_FILE="$WC_COUNTS" awk -f "$SCRIPT_DIR/detect-sections.awk" "${args[@]}" </dev/null
}

sha256_hex() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum | cut -d' ' -f1
  else
    shasum -a 256 | cut -d' ' -f1
  fi
}

emit_identity() {
  [[ -f "$ID_FILE" ]] || id_die "not a readable file: $ID_FILE"
  local -a starts=() levels=() heads=()
  local kind start level head
  while IFS=$'\t' read -r kind _ start _ level head; do
    [[ "$kind" == SECTION ]] || continue
    starts+=("$start")
    levels+=("$level")
    heads+=("$head")
  done < <(emit_file_facts "$ID_FILE")

  local want=$((10#$ID_START)) idx=-1 i
  for ((i = 0; i < ${#starts[@]}; i++)); do
    if ((starts[i] == want)); then
      idx=$i
      break
    fi
  done
  ((idx >= 0)) || id_die "no section starts at line $want in $ID_FILE"

  local -a elems=("${heads[idx]}")
  local cur="${levels[idx]}"
  for ((i = idx - 1; i >= 0 && cur > 1; i--)); do
    if ((levels[i] < cur)); then
      elems=("${heads[i]}" "${elems[@]}")
      cur="${levels[i]}"
    fi
  done

  local us=$'\x1f' joined="" display="" e claim
  for e in "${elems[@]}"; do
    joined+="${joined:+$us}$e"
    display+="${display:+ > }$e"
  done
  local check="instruction-placement/audit/$ID_DIRECTION"
  if [[ "$ID_DIRECTION" == demote ]]; then
    claim="narrower-scope:$ID_RUNG"
  else
    claim="unloaded-convention:$ID_RUNG"
  fi
  local anchor fid
  anchor="$(printf '%s' "$joined" | sha256_hex)"
  anchor="${anchor:0:8}"
  fid="$(printf '%s' "$check$us$claim$us$ID_FILE$us$anchor" | sha256_hex)"
  printf 'IDENTITY\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$ID_FILE" "$want" "$check" "$claim" "$anchor" "${fid:0:16}" "$display"
}

repo_identity() {
  local url
  url="$(git remote get-url origin 2>/dev/null | tr -d '\r')"
  url="${url%.git}"
  if [[ "$url" =~ ^(https?|ssh)://[^/]+/(.+)$ ]]; then
    printf '%s\n' "${BASH_REMATCH[2]}"
  elif [[ "$url" =~ ^[^@/]+@[^:]+:(.+)$ ]]; then
    printf '%s\n' "${BASH_REMATCH[1]}"
  elif [[ -n "$url" ]]; then
    printf '%s\n' "$url"
  else
    pwd -P
  fi
}

emit_envelope() {
  ((${#FILES[@]} > 0)) || gap_row no-markdown . "no markdown file was left to sweep under the read root"
  local elapsed=$(($(now_ms) - START_MS))
  ((elapsed >= 0)) || elapsed=0
  LC_ALL=C sort -t $'\t' -k1,1 -k2,2 -k3,3n "$ROWS" | LC_ALL=C awk -F'\t' \
    -v repo="$(repo_identity)" -v elapsed="$elapsed" -v gapfile="$GAPS" -v nfiles="${#FILES[@]}" -f "$SCRIPT_DIR/envelope-json.awk"
}

if ((IDENTITY)); then
  emit_identity
  exit 0
fi

TIERS=""
for f in "${FILES[@]}"; do
  classify_tier "$f"
  TIERS+="$TIER_OF"$'\n'
done
if ((${#FILES[@]} > 0)); then
  IP_TIERS="$TIERS" emit_file_facts "${FILES[@]}" >>"$ROWS"
fi

ip_require_rule_parser || exit 2
RULE_COUNT=0
while IFS= read -r rule; do
  [[ -z "$rule" ]] && continue
  globs="$(ip_parse_paths "$rule" | paste -sd, -)"
  if [[ -n "$globs" ]]; then
    printf 'RULE\t%s\tscoped\t%s\n' "$rule" "$globs" >>"$ROWS"
  else
    printf 'RULE\t%s\tunscoped\t-\n' "$rule" >>"$ROWS"
  fi
  RULE_COUNT=$((RULE_COUNT + 1))
done < <(ip_discover_rules .)

if ((JSON)); then
  emit_envelope
  exit 0
fi

SECTION_COUNT="$(grep -c '^SECTION	' "$ROWS" || true)"

LC_ALL=C sort "$SKIP_ROWS" 2>/dev/null
LC_ALL=C sort "$ROWS"
printf 'SUMMARY\t%s\t%s\t%s\t%s\n' \
  "${#FILES[@]}" "$SKIPPED" "$SECTION_COUNT" "$RULE_COUNT"

exit 0
