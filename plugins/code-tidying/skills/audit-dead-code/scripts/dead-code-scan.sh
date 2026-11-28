#!/usr/bin/env bash
# Exit:
#   0  the scan ran (candidates or not, analyzers healthy or not) — a read-only
#      audit must never fail its caller, so -e is omitted and no detector's
#      exit code is ever propagated.
#   2  a usage error, the status Bash builtins return for incorrect usage
#      (https://www.gnu.org/software/bash/manual/html_node/Exit-Status.html):
#      an unknown option, an option missing its value, a --max that is not a
#      non-negative integer, a --analyzer outside the set, or a --root that is not
#      a directory; or no temp directory could be created.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/dead-code-shapes.sh
source "$SCRIPT_DIR/lib/dead-code-shapes.sh"

INVOCATION_CWD="$PWD"
TAB=$'\t'

dc_anchor_path() {
  case "$1" in
    /* | ?:[\\/]*) printf '%s' "$1" ;;
    *) printf '%s/%s' "$INVOCATION_CWD" "$1" ;;
  esac
}

MAX=0
ANALYZER_SEL='all'
ROOT_SEL=''
ROOT_FLAG='--root'
JSON_OUT=0
UNATTENDED=0
TARGETS=()

usage() {
  cat <<'EOF'
dead-code-scan.sh — emit dead-code candidates for /code-tidying:audit-dead-code.

Usage:
  dead-code-scan.sh [target]...
  dead-code-scan.sh --max <n> [target]...
  dead-code-scan.sh --analyzer <knip|vulture|gopls|grep|all> [target]...
  dead-code-scan.sh --root <dir> [target]...
  dead-code-scan.sh --repo <dir> [target]...
  dead-code-scan.sh --json [target]...
  dead-code-scan.sh --unattended [target]...
  dead-code-scan.sh --help

Candidate scope is the given targets (default: the whole repository). The
reference search is always repository-wide — a reference from anywhere still
saves a symbol, whatever the candidate scope.

--root <dir> (alias: --repo <dir>) scans the repository that contains <dir>
instead of the one the caller is in, and resolves relative targets against
<dir>. It combines with every other option.

--json emits one structured JSON object on stdout (analyzers, findings, gaps,
uncovered, notes, summary) instead of plain-text records.

--unattended runs strictly read-only without prompts and skips analyzers that
would execute repository-controlled config modules (such as knip.config.*).

--max <n> caps how many candidates are emitted, ordered by git recency,
oldest-untouched first (0 = no cap). The detectors carry no usable confidence
key to order by: vulture pins every symbol-level finding at 60 and knip has no
confidence field at all.

Exit: 0 on every scan path (findings or not, analyzers healthy or not);
      2 on usage errors. A detector's own exit code is never propagated.
EOF
}

# shellcheck source=../../../lib/opt-value.sh
source "$SCRIPT_DIR/../../../lib/opt-value.sh"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --max)
      require_opt_value dead-code-scan.sh "$@"
      MAX="$2"
      shift 2
      ;;
    --analyzer)
      require_opt_value dead-code-scan.sh "$@"
      ANALYZER_SEL="$2"
      shift 2
      ;;
    --root | --repo)
      require_opt_value dead-code-scan.sh "$@"
      ROOT_FLAG="$1"
      ROOT_SEL="$2"
      shift 2
      ;;
    --json)
      JSON_OUT=1
      shift
      ;;
    --unattended)
      UNATTENDED=1
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    --)
      shift
      TARGETS+=("$@")
      break
      ;;
    -*)
      echo "dead-code-scan.sh: unknown arg '$1'" >&2
      exit 2
      ;;
    *)
      TARGETS+=("$1")
      shift
      ;;
  esac
done

if [[ ! "$MAX" =~ ^[0-9]+$ ]]; then
  echo "dead-code-scan.sh: --max requires a non-negative integer" >&2
  exit 2
fi
MAX=$((10#$MAX))

case "$ANALYZER_SEL" in
  all | knip | vulture | gopls | grep) ;;
  *)
    echo "dead-code-scan.sh: --analyzer must be one of knip, vulture, gopls, grep, all" >&2
    exit 2
    ;;
esac

if [[ -n "$ROOT_SEL" ]]; then
  if ! INVOCATION_CWD="$(CDPATH='' cd -- "$ROOT_SEL" 2>/dev/null && pwd)"; then
    echo "dead-code-scan.sh: $ROOT_FLAG must be a directory" >&2
    exit 2
  fi
  cd -- "$INVOCATION_CWD" || exit 2
fi

for target_idx in "${!TARGETS[@]}"; do
  TARGETS[target_idx]="$(dc_anchor_path "${TARGETS[target_idx]}")"
done

REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null | tr -d '\r')"
GIT_OK=1
if [[ -n "$REPO_ROOT" ]]; then
  cd "$REPO_ROOT" 2>/dev/null || true
else
  GIT_OK=0
  REPO_ROOT="$INVOCATION_CWD"
fi

WORK="$(mktemp -d)" || {
  echo "dead-code-scan.sh: could not create a temp directory" >&2
  exit 2
}
case "$WORK" in
  "$REPO_ROOT" | "$REPO_ROOT"/*)
    rm -rf "$WORK"
    WORK="$(TMPDIR=/tmp mktemp -d)" || {
      echo "dead-code-scan.sh: could not create a temp directory" >&2
      exit 2
    }
    ;;
  *) ;;
esac
trap 'rm -rf "$WORK"' EXIT

CAND="$WORK/candidates.tsv"
ANALYZERS="$WORK/analyzers.txt"
ANALYZERS_TSV="$WORK/analyzers.tsv"
NOTES="$WORK/notes.txt"
NOTES_TSV="$WORK/notes.tsv"
: >"$CAND"
: >"$ANALYZERS"
: >"$ANALYZERS_TSV"
: >"$NOTES"
: >"$NOTES_TSV"

NOW="$(date -u +%s 2>/dev/null || echo 0)"

analyzer_line() {
  printf 'Analyzer: %s | root=%s | state=%s | files=%s | detail=%s\n' \
    "$1" "$2" "$3" "$4" "$5" >>"$ANALYZERS"
  printf '%s\t%s\t%s\t%s\t%s\n' \
    "$1" "$2" "$3" "$4" "$5" >>"$ANALYZERS_TSV"
}

note() {
  printf 'Note: %s\n' "$1" >>"$NOTES"
  printf '%s\n' "$1" >>"$NOTES_TSV"
}

declare -A DC_COVERED=()
declare -A DC_UNCOVERED=()

dc_mark_covered() {
  local f
  for f in "$@"; do
    [[ -n "$f" ]] || continue
    DC_COVERED["$f"]=1
    unset "DC_UNCOVERED[$f]"
  done
}

dc_mark_uncovered() {
  local reason="$1"
  shift
  local f
  for f in "$@"; do
    [[ -n "$f" ]] || continue
    [[ -n "${DC_COVERED[$f]:-}" ]] && continue
    [[ -z "${DC_UNCOVERED[$f]:-}" ]] || continue
    DC_UNCOVERED["$f"]="$reason"
  done
}

dc_account_analyzer_files() {
  local state="$1"
  shift
  case "$state" in
    ran) dc_mark_covered "$@" ;;
    degraded) dc_mark_uncovered 'analyzer degraded' "$@" ;;
    skipped) dc_mark_uncovered 'tool not installed' "$@" ;;
    no-manifest) dc_mark_uncovered 'no manifest root' "$@" ;;
    *) ;;
  esac
}

analyzer_files() {
  local analyzer="$1" root="$2" state="$3" detail="$4"
  shift 4
  dc_account_analyzer_files "$state" "$@"
  analyzer_line "$analyzer" "$root" "$state" "$#" "$detail"
}

dc_repo_owned() {
  local root="$1"
  shift
  local f
  for f in "$@"; do
    [[ -n "$f" ]] || continue
    if [[ "$root" == "." || "$f" == /* ]]; then
      printf '%s\n' "$f"
    else
      printf '%s\n' "$root/$f"
    fi
  done
}

repo_relative_reply() {
  local p="$1"
  case "$p" in
    "$REPO_ROOT"/*) DC_REL="${p#"$REPO_ROOT"/}" ;;
    *) DC_REL="$p" ;;
  esac
}

repo_relative() {
  repo_relative_reply "$1"
  printf '%s' "$DC_REL"
}

add_candidate() {
  local raw_file="$1" line="${2:-0}" shape="$3" raw_excerpt="$4"
  local analyzer="${5:-unknown}" root="${6:-.}" symbol="${7-}"
  repo_relative_reply "$raw_file"
  dc_trim_excerpt_reply "$raw_excerpt"
  if [[ $# -lt 7 ]]; then
    dc_extract_symbol_reply "$shape" "$DC_EXCERPT" "$DC_REL"
    symbol="$DC_SYMBOL"
  fi
  [[ -n "$symbol" ]] || symbol='-'
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$DC_REL" "$line" "$shape" "$analyzer" "$root" "$symbol" "$DC_EXCERPT" >>"$CAND"
}

list_repo_files() {
  local pattern="$1" f
  if [[ "$GIT_OK" == '1' ]]; then
    git ls-files -- "$pattern" 2>/dev/null
    return 0
  fi
  while IFS= read -r f; do
    printf '%s\n' "${f#./}"
  done < <(find . -type f -name "${pattern#\*}" 2>/dev/null)
}

list_search_files_z() {
  if [[ "$GIT_OK" == '1' ]]; then
    git ls-files -z 2>/dev/null
  else
    find . -type f -print0 2>/dev/null
  fi
}

list_scope_files() {
  local t f
  local -a scan_roots=('.')
  [[ ${#TARGETS[@]} -eq 0 ]] || scan_roots=("${TARGETS[@]}")
  for t in "${scan_roots[@]}"; do
    if [[ "$GIT_OK" == '1' ]]; then
      git ls-files -- "$t" 2>/dev/null
    else
      while IFS= read -r f; do printf '%s\n' "${f#./}"; done < <(find "$t" -type f 2>/dev/null)
    fi
  done
}

TS_FILES=()
declare -A TS_IN_SCOPE=()
PY_FILES=()
GO_FILES=()
SYM_FILES=()
CS_FILES=()
NOLANE_FILES=()
declare -A NOLANE_IN_SCOPE=()
SOURCE_FILES=()
FILE_REF_FILES=()
STANDALONE_TS_FILES=()
FILE_REF_EMITTED=0

while IFS= read -r scope_line; do
  scope_line="${scope_line//$'\r'/}"
  [[ -n "$scope_line" ]] || continue
  dc_is_excluded_path "$scope_line" && continue
  dc_lang_of_path_reply "$scope_line"
  [[ "$DC_LANG" == 'other' ]] && continue
  [[ -f "$scope_line" ]] || continue
  case "$DC_LANG" in
    ts) TS_FILES+=("$scope_line") TS_IN_SCOPE["$scope_line"]=1 SOURCE_FILES+=("$scope_line") ;;
    py) PY_FILES+=("$scope_line") SOURCE_FILES+=("$scope_line") ;;
    go) GO_FILES+=("$scope_line") SOURCE_FILES+=("$scope_line") ;;
    shell | pwsh) SYM_FILES+=("$scope_line") SOURCE_FILES+=("$scope_line") ;;
    cs) CS_FILES+=("$scope_line") SOURCE_FILES+=("$scope_line") ;;
    nolane) NOLANE_FILES+=("$scope_line") NOLANE_IN_SCOPE["$scope_line"]=1 SOURCE_FILES+=("$scope_line") ;;
    *) ;;
  esac
done < <(list_scope_files | LC_ALL=C sort -u)

nested_roots() {
  local root="$1" arr_name="$2" dst_name="$3"
  local -n _dc_own_all="$arr_name"
  local -n _dc_own_nest="$dst_name"
  local prefix r
  _dc_own_nest=()
  if [[ "$root" == "." ]]; then prefix=""; else prefix="$root/"; fi
  for r in ${_dc_own_all[@]+"${_dc_own_all[@]}"}; do
    [[ "$r" == "$root" || "$r" == "." ]] && continue
    if [[ -z "$prefix" || "$r" == "$prefix"* ]]; then _dc_own_nest+=("$r"); fi
  done
}

owns_path() {
  local root="$1" nest_name="$2" p="$3"
  local -n _dc_own_n="$nest_name"
  local prefix r
  if [[ "$root" == "." ]]; then prefix=""; else prefix="$root/"; fi
  [[ -z "$prefix" || "$p" == "$prefix"* ]] || return 1
  dc_is_excluded_path "$p" && return 1
  for r in ${_dc_own_n[@]+"${_dc_own_n[@]}"}; do
    [[ "$p" == "$r/"* ]] && return 1
  done
  return 0
}

in_ts_files() {
  [[ -n "${TS_IN_SCOPE[$1]:-}" ]]
}

files_owned() {
  local root="$1" nest_name="$2" arr_name="$3" dst_name="$4"
  local -n _dc_own_src="$arr_name"
  local -n _dc_own_dst="$dst_name"
  local prefix f
  _dc_own_dst=()
  if [[ "$root" == "." ]]; then prefix=""; else prefix="$root/"; fi
  for f in ${_dc_own_src[@]+"${_dc_own_src[@]}"}; do
    owns_path "$root" "$nest_name" "$f" || continue
    if [[ -z "$prefix" ]]; then
      _dc_own_dst+=("$f")
    else
      _dc_own_dst+=("${f#"$prefix"}")
    fi
  done
}

rebase_path() {
  local root="$1" p="${2:-}"
  if [[ -z "$p" || "$p" == '-' ]]; then
    printf '%s' "$root"
  elif [[ "$root" == "." || "$p" == /* ]]; then
    printf '%s' "$p"
  else
    printf '%s/%s' "$root" "$p"
  fi
}

project_roots() {
  local marker="$1" f root
  local -a roots=()
  while IFS= read -r f; do
    f="${f//$'\r'/}"
    [[ -n "$f" ]] || continue
    [[ "${f##*/}" == "$marker" ]] || continue
    dc_is_excluded_path "$f" && continue
    if [[ "$f" == */* ]]; then root="${f%/*}"; else root='.'; fi
    roots+=("$root")
  done < <(list_repo_files "*$marker")
  [[ ${#roots[@]} -eq 0 ]] && return 0
  printf '%s\n' "${roots[@]}" | LC_ALL=C sort -u
}

analyzer_knip() {
  local root_rel root_abs bin cfg nfiles rows foreign detail k_path k_file k_line k_shape k_name
  # root_nested is read through a nameref, which shellcheck cannot see.
  # shellcheck disable=SC2034
  local -a roots=() root_nested=() owned_ts=() repo_owned=()
  local -A KNIP_SEEN=()
  local owned_rel ts_left
  mapfile -t roots < <(project_roots package.json)
  if [[ ${#roots[@]} -eq 0 ]]; then
    analyzer_files knip '-' no-manifest 'no package.json project root in this repository' \
      ${TS_FILES[@]+"${TS_FILES[@]}"}
    return 0
  fi
  for root_rel in "${roots[@]}"; do
    nested_roots "$root_rel" roots root_nested
    files_owned "$root_rel" root_nested TS_FILES owned_ts
    repo_owned=()
    while IFS= read -r owned_rel; do
      [[ -n "$owned_rel" ]] || continue
      repo_owned+=("$owned_rel")
      KNIP_SEEN["$owned_rel"]=1
    done < <(dc_repo_owned "$root_rel" ${owned_ts[@]+"${owned_ts[@]}"})
    nfiles="${#repo_owned[@]}"
    if [[ "$nfiles" -eq 0 ]]; then
      analyzer_line knip "$root_rel" scanned-zero-files 0 \
        'no TS/JS file owned by this root in candidate scope (files under a nested project root belong to that root) — a scan of nothing, not a clean bill'
      continue
    fi
    if [[ "$root_rel" == "." ]]; then root_abs="$REPO_ROOT"; else root_abs="$REPO_ROOT/$root_rel"; fi
    if ! dc_find_nonempty_node_modules "$root_abs" "$REPO_ROOT" >/dev/null; then
      analyzer_files knip "$root_rel" degraded \
        'node_modules absent or empty by direct ancestor-walk probe — an unrestored knip run manufactures false unused-file findings, so this root emits no records' \
        "${repo_owned[@]}"
      continue
    fi
    if ! bin="$(dc_locate_binary knip "$root_abs" "$REPO_ROOT")"; then
      analyzer_files knip "$root_rel" skipped \
        'knip not resolvable in a repo-local node_modules/.bin nor on PATH — no package runner is invoked, so nothing was fetched' \
        "${repo_owned[@]}"
      continue
    fi
    if ! dc_binary_invocable "$bin" --version; then
      analyzer_files knip "$root_rel" skipped \
        "located at $bin but invocation failed — presence is proven by invocation, never by command -v" \
        "${repo_owned[@]}"
      continue
    fi
    if cfg="$(dc_knip_config_module "$root_abs")"; then
      if [[ "$UNATTENDED" == '1' ]]; then
        analyzer_files knip "$root_rel" skipped \
          "unattended mode skipped $(rebase_path "$root_rel" "$cfg") because knip evaluates repository-controlled config modules as code" \
          "${repo_owned[@]}"
        continue
      fi
      note "knip evaluated $(rebase_path "$root_rel" "$cfg") through jiti — a DISCLOSED exception to the no-project-code rule, narrower than a build and stated rather than hidden"
    fi
    (cd "$root_abs" && "$bin" --reporter json --no-progress) >"$WORK/knip.out" 2>"$WORK/knip.err" || true
    if dc_knip_stderr_is_degraded "$WORK/knip.err"; then
      analyzer_files knip "$root_rel" degraded \
        'knip wrote an ERROR: line to stderr, which --reporter json discards; such a run manufactures false positives, so this root emits no records' \
        "${repo_owned[@]}"
      continue
    fi
    if [[ ! -s "$WORK/knip.out" ]]; then
      analyzer_files knip "$root_rel" ran 'no unused file, export, type, or enum member reported' "${repo_owned[@]}"
      continue
    fi
    if dc_parse_knip_json <"$WORK/knip.out" >"$WORK/knip.rows"; then
      rows=0
      foreign=0
      while IFS="$TAB" read -r k_file k_line k_shape k_name; do
        [[ -n "$k_shape" ]] || continue
        k_path="$(repo_relative "$(rebase_path "$root_rel" "$k_file")")"
        if ! owns_path "$root_rel" root_nested "$k_path"; then
          foreign=$((foreign + 1))
          continue
        fi
        if ! in_ts_files "$k_path"; then
          foreign=$((foreign + 1))
          continue
        fi
        add_candidate "$k_path" "$k_line" "$k_shape" "$k_name" knip "$root_rel" "$k_name"
        rows=$((rows + 1))
      done <"$WORK/knip.rows"
      detail="$rows candidate(s)"
      if [[ "$foreign" -gt 0 ]]; then
        detail="$detail; $foreign finding(s) this root does not own dropped (a nested project root's file, or a path excluded from candidate scope) — each nested root reports its own, and only when its own run is healthy"
      fi
      analyzer_files knip "$root_rel" ran "$detail" "${repo_owned[@]}"
    else
      add_candidate "$root_rel" 0 detector-drift \
        'knip produced output no parser recognized — its JSON shape may have changed' knip "$root_rel" '-'
      analyzer_files knip "$root_rel" ran 'output not recognized — recorded as T3 drift, never as clean' "${repo_owned[@]}"
    fi
  done
  for ts_left in ${TS_FILES[@]+"${TS_FILES[@]}"}; do
    [[ -n "${KNIP_SEEN[$ts_left]:-}" ]] && continue
    dc_mark_uncovered 'no manifest root' "$ts_left"
  done
}

analyzer_vulture() {
  local bin rc=0 v_line row parsed=0 drift=0 unparsed=0
  local p_file p_line p_shape p_excerpt
  local ignore_decorators='@app.route,@*.route,@pytest.fixture,@property,@*.setter,@*.command,@*.task'
  if [[ ${#PY_FILES[@]} -eq 0 ]]; then
    analyzer_line vulture '.' scanned-zero-files 0 \
      'no .py file in candidate scope — a scan of nothing, not a clean bill'
    return 0
  fi
  if ! bin="$(dc_locate_binary vulture "$REPO_ROOT" "$REPO_ROOT")"; then
    analyzer_files vulture '.' skipped \
      'vulture not resolvable in a repo-local .venv/bin nor on PATH — no package runner is invoked, so nothing was fetched' \
      "${PY_FILES[@]}"
    return 0
  fi
  if ! dc_binary_invocable "$bin" --version; then
    analyzer_files vulture '.' skipped \
      "located at $bin but invocation failed — presence is proven by invocation, never by command -v" \
      "${PY_FILES[@]}"
    return 0
  fi
  "$bin" --min-confidence 60 --ignore-names 'test_*,pytest_*' \
    --ignore-decorators "$ignore_decorators" -- "${PY_FILES[@]}" \
    >"$WORK/vulture.out" 2>"$WORK/vulture.err" || rc=$?
  if dc_vulture_stderr_is_degraded "$WORK/vulture.err"; then
    analyzer_files vulture '.' degraded \
      "vulture wrote a non-input error to stderr (exit $rc) — its output is withheld" \
      "${PY_FILES[@]}"
    return 0
  fi
  local -A unparsed_path=()
  local -a parsed_files=()
  while IFS= read -r v_line; do
    [[ -n "$v_line" ]] || continue
    unparsed=$((unparsed + 1))
    unparsed_path["${v_line%%:*}"]=1
    note "vulture could not parse one input and skipped it (an input note, not a degraded run): $v_line"
  done < <(dc_vulture_unparsed_inputs "$WORK/vulture.err")
  for v_line in "${PY_FILES[@]}"; do
    if [[ -n "${unparsed_path[$v_line]:-}" ]]; then
      dc_mark_uncovered 'tool could not parse it' "$v_line"
    else
      parsed_files+=("$v_line")
    fi
  done
  while IFS= read -r v_line || [[ -n "$v_line" ]]; do
    v_line="${v_line//$'\r'/}"
    [[ -n "$v_line" ]] || continue
    if dc_parse_vulture_line "$v_line" row; then
      IFS="$TAB" read -r p_file p_line p_shape p_excerpt <<<"$row"
      repo_relative_reply "$p_file"
      dc_is_excluded_path "$DC_REL" && continue
      parsed=$((parsed + 1))
      add_candidate "$p_file" "$p_line" "$p_shape" "$p_excerpt" vulture '.'
    else
      drift=$((drift + 1))
      add_candidate '-' 0 detector-drift "vulture line not in the finding grammar: $v_line" vulture '.' '-'
    fi
  done <"$WORK/vulture.out"
  dc_account_analyzer_files ran ${parsed_files[@]+"${parsed_files[@]}"}
  analyzer_line vulture '.' ran "${#PY_FILES[@]}" \
    "$parsed candidate(s), $drift unrecognized stdout line(s), $unparsed input file(s) skipped as unparsable"
}

analyzer_gopls() {
  local root_rel root_abs bin nfiles g_line row parsed=0 drift=0 degraded=0
  local foreign=0 detail g_path
  local p_file p_line p_shape p_excerpt
  # root_nested is read through a nameref (SC2034); mod_files is expanded below.
  # shellcheck disable=SC2034
  local -a roots=() mod_files=() root_nested=() repo_owned=()
  local -A GOPLS_SEEN=()
  local owned_rel go_left
  mapfile -t roots < <(project_roots go.mod)
  if [[ ${#roots[@]} -eq 0 ]]; then
    analyzer_files gopls '-' no-manifest 'no go.mod module root in this repository' \
      ${GO_FILES[@]+"${GO_FILES[@]}"}
    return 0
  fi
  for root_rel in "${roots[@]}"; do
    parsed=0
    drift=0
    degraded=0
    foreign=0
    nested_roots "$root_rel" roots root_nested
    files_owned "$root_rel" root_nested GO_FILES mod_files
    repo_owned=()
    while IFS= read -r owned_rel; do
      [[ -n "$owned_rel" ]] || continue
      repo_owned+=("$owned_rel")
      GOPLS_SEEN["$owned_rel"]=1
    done < <(dc_repo_owned "$root_rel" ${mod_files[@]+"${mod_files[@]}"})
    nfiles="${#repo_owned[@]}"
    if [[ "$nfiles" -eq 0 ]]; then
      analyzer_line gopls "$root_rel" scanned-zero-files 0 \
        'no .go file owned by this module in candidate scope (files under a nested go.mod belong to that module) — a scan of nothing, not a clean bill'
      continue
    fi
    if [[ "$root_rel" == "." ]]; then root_abs="$REPO_ROOT"; else root_abs="$REPO_ROOT/$root_rel"; fi
    if ! bin="$(dc_locate_binary gopls "$root_abs" "$REPO_ROOT")"; then
      analyzer_files gopls "$root_rel" skipped 'gopls not resolvable on PATH' "${repo_owned[@]}"
      continue
    fi
    if ! dc_binary_invocable "$bin" version; then
      analyzer_files gopls "$root_rel" skipped \
        "located at $bin but invocation failed — presence is proven by invocation, never by command -v" \
        "${repo_owned[@]}"
      continue
    fi
    (cd "$root_abs" && "$bin" check -severity=hint -- "${mod_files[@]}") \
      >"$WORK/gopls.out" 2>"$WORK/gopls.err" || true
    if [[ -s "$WORK/gopls.err" ]]; then
      degraded=1
    else
      while IFS= read -r g_line || [[ -n "$g_line" ]]; do
        g_line="${g_line//$'\r'/}"
        [[ -n "$g_line" ]] || continue
        if dc_gopls_stdout_is_degraded "$g_line"; then
          degraded=1
          break
        fi
      done <"$WORK/gopls.out"
    fi
    if [[ "$degraded" == '1' ]]; then
      analyzer_files gopls "$root_rel" degraded \
        'module graph or workspace did not load (import error on stdout or a non-empty stderr, always with exit 0); hints are suppressed, so this module produces false negatives and emits no records' \
        "${repo_owned[@]}"
      continue
    fi
    while IFS= read -r g_line || [[ -n "$g_line" ]]; do
      g_line="${g_line//$'\r'/}"
      [[ -n "$g_line" ]] || continue
      dc_parse_gopls_line "$g_line" row
      case "$?" in
        0)
          IFS="$TAB" read -r p_file p_line p_shape p_excerpt <<<"$row"
          g_path="$(repo_relative "$(rebase_path "$root_rel" "$p_file")")"
          if ! owns_path "$root_rel" root_nested "$g_path"; then
            foreign=$((foreign + 1))
            continue
          fi
          parsed=$((parsed + 1))
          add_candidate "$g_path" "$p_line" "$p_shape" "$p_excerpt" gopls "$root_rel"
          ;;
        1) drift=$((drift + 1)) ;;
        *) ;;
      esac
    done <"$WORK/gopls.out"
    if [[ "$drift" -gt 0 ]]; then
      add_candidate "$root_rel" 0 detector-drift \
        "$drift gopls stdout line(s) were not diagnostics in the file:line:col form" gopls "$root_rel" '-'
    fi
    detail="$parsed unexported candidate(s), $drift unrecognized line(s); exported symbols are outside this analyzer"
    if [[ "$foreign" -gt 0 ]]; then
      detail="$detail; $foreign diagnostic(s) this module does not own dropped (a nested module's file, or a path excluded from candidate scope)"
    fi
    analyzer_files gopls "$root_rel" ran "$detail" "${repo_owned[@]}"
  done
  for go_left in ${GO_FILES[@]+"${GO_FILES[@]}"}; do
    [[ -n "${GOPLS_SEEN[$go_left]:-}" ]] && continue
    dc_mark_uncovered 'no manifest root' "$go_left"
  done
}

dc_path_owned_by_package() {
  local path="$1" roots_name="$2" r
  local -n _dc_pkg_roots="$roots_name"
  # shellcheck disable=SC2034
  local -a nested=()
  [[ ${#_dc_pkg_roots[@]} -eq 0 ]] && return 1
  for r in ${_dc_pkg_roots[@]+"${_dc_pkg_roots[@]}"}; do
    nested_roots "$r" "$roots_name" nested
    owns_path "$r" nested "$path" && return 0
  done
  return 1
}

collect_file_ref_files() {
  local f
  local -a PKG_ROOTS=()
  FILE_REF_FILES=()
  STANDALONE_TS_FILES=()
  # shellcheck disable=SC2034  # read by dc_path_owned_by_package through a nameref
  mapfile -t PKG_ROOTS < <(project_roots package.json)
  for f in ${SYM_FILES[@]+"${SYM_FILES[@]}"}; do
    FILE_REF_FILES+=("$f")
  done
  for f in ${PY_FILES[@]+"${PY_FILES[@]}"}; do
    dc_is_py_entry "$f" || continue
    FILE_REF_FILES+=("$f")
  done
  for f in ${TS_FILES[@]+"${TS_FILES[@]}"}; do
    dc_path_owned_by_package "$f" PKG_ROOTS && continue
    FILE_REF_FILES+=("$f")
    STANDALONE_TS_FILES+=("$f")
  done
  for f in ${CS_FILES[@]+"${CS_FILES[@]}"} ${NOLANE_FILES[@]+"${NOLANE_FILES[@]}"}; do
    FILE_REF_FILES+=("$f")
  done
}

emit_unreferenced_files() {
  local f base stem key pair
  local -A KEY_SEEN=()
  local -A PAIR_SEEN=()
  FILE_REF_EMITTED=0
  exec 3>"$WORK/owners.tsv" 4>"$WORK/filekeys.txt"
  for f in ${FILE_REF_FILES[@]+"${FILE_REF_FILES[@]}"}; do
    [[ -n "$f" ]] || continue
    [[ $f != *$'\t'* && $f != *$'\n'* ]] || continue
    base="${f##*/}"
    stem=''
    dc_lang_of_path_reply "$f"
    case "$DC_LANG" in
      cs) stem="${base%%.*}" ;;
      nolane) stem="${base%.*}" ;;
      *) ;;
    esac
    for key in "$base" "$f" ${stem:+"$stem"}; do
      dc_ref_key_ok "$key" || continue
      pair="${key}"$'\x1f'"${f}"
      [[ -n "${PAIR_SEEN[$pair]:-}" ]] && continue
      PAIR_SEEN["$pair"]=1
      printf '%s\t%s\n' "$key" "$f" >&3
      if [[ -z "${KEY_SEEN[$key]:-}" ]]; then
        KEY_SEEN["$key"]=1
        printf '%s\n' "$key" >&4
      fi
    done
  done
  exec 3>&- 4>&-
  [[ -s "$WORK/filekeys.txt" ]] || return 0
  : >"$WORK/refhits.txt"
  list_search_files_z |
    xargs -0 grep -I -H -o -w -F -f "$WORK/filekeys.txt" -- >>"$WORK/refhits.txt" 2>/dev/null || true
  awk -F '\t' '
    NR == FNR {
      key = $1
      path = $2
      if (key == "" || path == "") next
      owners[key, ++nowners[key]] = path
      want[path] = 1
      next
    }
    {
      line = $0
      sub(/\r$/, "", line)
      best = ""
      n = length(line)
      for (i = 1; i <= n; i++) {
        if (substr(line, i, 1) != ":") continue
        cand = substr(line, i + 1)
        if ((cand in nowners) && length(cand) > length(best)) best = cand
      }
      if (best == "") next
      file = substr(line, 1, length(line) - length(best) - 1)
      sub(/^\.\//, "", file)
      for (j = 1; j <= nowners[best]; j++) {
        path = owners[best, j]
        if (path != file) saved[path] = 1
      }
    }
    END {
      for (path in want) if (!(path in saved)) print path
    }
  ' "$WORK/owners.tsv" "$WORK/refhits.txt" | LC_ALL=C sort -u >"$WORK/unreferenced.txt"
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    add_candidate "$f" 1 'unreferenced-file' \
      'no literal basename or path reference; a computed path or glob can still load it (uncertain)' \
      grep '.' "${f##*/}"
    FILE_REF_EMITTED=$((FILE_REF_EMITTED + 1))
  done <"$WORK/unreferenced.txt"
}

analyzer_grep() {
  local f lang d_line d_name d_shape d_text cnt nm defs hits
  local inspected_n=0 emitted=0 sym_detail names_n cs_detail=''
  local -A INSPECTED=()
  declare -A DEFS=()
  declare -A HITS=()
  local -a DEF_FILES=()
  collect_file_ref_files
  DEF_FILES=(${SYM_FILES[@]+"${SYM_FILES[@]}"} ${STANDALONE_TS_FILES[@]+"${STANDALONE_TS_FILES[@]}"} ${CS_FILES[@]+"${CS_FILES[@]}"})
  for f in ${SYM_FILES[@]+"${SYM_FILES[@]}"} ${FILE_REF_FILES[@]+"${FILE_REF_FILES[@]}"}; do
    [[ -n "$f" ]] || continue
    [[ -n "${INSPECTED[$f]:-}" ]] && continue
    INSPECTED["$f"]=1
    inspected_n=$((inspected_n + 1))
  done
  if [[ "$inspected_n" -eq 0 ]]; then
    analyzer_line grep '.' scanned-zero-files 0 \
      'no shell, PowerShell, C#, or other unreferenced-file input in candidate scope — a scan of nothing, not a clean bill'
    return 0
  fi
  printf 'dc_probe_symbol\n' >"$WORK/probe.txt"
  if ! grep -H -o -w -F -e 'dc_probe_symbol' -- "$WORK/probe.txt" >/dev/null 2>&1; then
    dc_account_analyzer_files skipped ${DEF_FILES[@]+"${DEF_FILES[@]}"}
    analyzer_line grep '.' skipped "$inspected_n" \
      'grep -w -F did not run here — presence is proven by invocation, never by command -v'
    return 0
  fi
  exec 3>"$WORK/defs.tsv"
  for f in ${DEF_FILES[@]+"${DEF_FILES[@]}"}; do
    dc_lang_of_path_reply "$f"
    lang="$DC_LANG"
    while IFS="$TAB" read -r d_line d_name d_shape d_text; do
      [[ -n "$d_name" ]] || continue
      printf '%s\t%s\t%s\t%s\t%s\n' "$f" "$d_line" "$d_name" "$d_shape" "$d_text" >&3
      DEFS["$d_name"]=$((${DEFS["$d_name"]:-0} + 1))
    done < <(dc_symbol_defs "$f" "$lang")
  done
  exec 3>&-
  if [[ -s "$WORK/defs.tsv" ]]; then
    printf '%s\n' "${!DEFS[@]}" | LC_ALL=C sort -u >"$WORK/names.txt"
    : >"$WORK/hits.txt"
    list_search_files_z |
      xargs -0 grep -o -h -w -F -f "$WORK/names.txt" -- >>"$WORK/hits.txt" 2>/dev/null || true
    while read -r cnt nm; do
      [[ -n "$nm" ]] || continue
      HITS["$nm"]="$cnt"
    done < <(LC_ALL=C sort "$WORK/hits.txt" | uniq -c)
    while IFS="$TAB" read -r f d_line d_name d_shape d_text; do
      [[ -n "$d_name" ]] || continue
      defs="${DEFS["$d_name"]:-1}"
      hits="${HITS["$d_name"]:-0}"
      if [[ "$hits" -le "$defs" ]]; then
        add_candidate "$f" "$d_line" "$d_shape" "$d_text" grep '.' "$d_name"
        emitted=$((emitted + 1))
      fi
    done <"$WORK/defs.tsv"
    names_n="$(wc -l <"$WORK/names.txt" | tr -d ' ')"
    sym_detail="$emitted symbol candidate(s) from $names_n distinct definition name(s)"
  elif [[ ${#DEF_FILES[@]} -eq 0 ]]; then
    sym_detail='no shell, PowerShell, C#, or standalone JS/TS file in candidate scope'
  else
    sym_detail='no symbol definition matched the extractor set'
  fi
  if [[ ${#CS_FILES[@]} -gt 0 ]]; then
    cs_detail="; ${#CS_FILES[@]} C# file(s) read as text, nothing built"
  fi
  emit_unreferenced_files
  local -a searched_nolane=()
  for f in ${NOLANE_FILES[@]+"${NOLANE_FILES[@]}"}; do
    [[ $f != *$'\t'* && $f != *$'\n'* ]] || continue
    if dc_ref_key_ok "${f##*/}" || dc_ref_key_ok "$f"; then searched_nolane+=("$f"); fi
  done
  dc_account_analyzer_files ran ${DEF_FILES[@]+"${DEF_FILES[@]}"} ${searched_nolane[@]+"${searched_nolane[@]}"}
  analyzer_line grep '.' ran "$inspected_n" \
    "$sym_detail; $FILE_REF_EMITTED unreferenced-file candidate(s)$cs_detail"
}

[[ "$ANALYZER_SEL" == 'all' || "$ANALYZER_SEL" == 'knip' ]] && analyzer_knip
[[ "$ANALYZER_SEL" == 'all' || "$ANALYZER_SEL" == 'vulture' ]] && analyzer_vulture
[[ "$ANALYZER_SEL" == 'all' || "$ANALYZER_SEL" == 'gopls' ]] && analyzer_gopls
[[ "$ANALYZER_SEL" == 'all' || "$ANALYZER_SEL" == 'grep' ]] && analyzer_grep

declare -A FILE_TS=()

{
  while IFS="$TAB" read -r c_file c_line c_shape c_analyzer c_root c_symbol c_excerpt; do
    [[ -n "$c_shape" ]] || continue
    ts="${FILE_TS[$c_file]:-}"
    if [[ -z "$ts" ]]; then
      if [[ "$GIT_OK" == '1' && -f "$c_file" ]]; then
        ts="$(git log -1 --format=%ct -- "$c_file" 2>/dev/null | tr -d '\r')"
      fi
      [[ -n "$ts" ]] || ts="$NOW"
      FILE_TS["$c_file"]="$ts"
    fi
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
      "$ts" "$c_file" "$c_line" "$c_shape" "$c_analyzer" "$c_root" "$c_symbol" "$c_excerpt"
  done <"$CAND"
} >"$WORK/keyed.tsv"

LC_ALL=C sort -t"$TAB" -k1,1n -k2,2 -k3,3n "$WORK/keyed.tsv" >"$WORK/sorted.tsv"
TOTAL_CAND="$(wc -l <"$WORK/sorted.tsv" | tr -d ' ')"
awk -F"$TAB" -v m="$MAX" 'm <= 0 || $4 == "detector-drift" || ++n <= m' "$WORK/sorted.tsv" |
  cut -f2- >"$WORK/emitted.tsv"
EMITTED="$(wc -l <"$WORK/emitted.tsv" | tr -d ' ')"
DROPPED=$((TOTAL_CAND - EMITTED))

analyzers_ran=0
analyzers_skipped=0
analyzers_degraded=0
analyzers_zero=0
analyzers_nomanifest=0
while IFS= read -r l_line; do
  case "$l_line" in
    *'state=ran '*) analyzers_ran=$((analyzers_ran + 1)) ;;
    *'state=skipped '*) analyzers_skipped=$((analyzers_skipped + 1)) ;;
    *'state=degraded '*) analyzers_degraded=$((analyzers_degraded + 1)) ;;
    *'state=scanned-zero-files '*) analyzers_zero=$((analyzers_zero + 1)) ;;
    *'state=no-manifest '*) analyzers_nomanifest=$((analyzers_nomanifest + 1)) ;;
    *) ;;
  esac
done <"$ANALYZERS"

total_t1=0
total_t2=0
total_t3=0
files_audited=0
cur_file=""
t1=0
t2=0
t3=0

flush_file() {
  [[ -n "$cur_file" ]] || return 0
  printf 'Summary file: %s | T1=%s T2=%s T3=%s\n' "$cur_file" "$t1" "$t2" "$t3"
}

if [[ "$JSON_OUT" == '0' ]]; then
  cat "$ANALYZERS"
  cat "$NOTES"
  while IFS="$TAB" read -r e_file e_line e_shape _e_analyzer _e_root _e_symbol e_excerpt; do
    [[ -n "$e_shape" ]] || continue
    if [[ "$e_file" != "$cur_file" ]]; then
      flush_file
      cur_file="$e_file"
      files_audited=$((files_audited + 1))
      t1=0
      t2=0
      t3=0
    fi
    dc_shape_tier_reply "$e_shape"
    tier="$DC_TIER"
    printf 'File: %s\n' "$e_file"
    printf 'Finding tier: %s\n' "$tier"
    printf 'Finding shape: %s\n' "$e_shape"
    printf 'Finding line: %s\n' "$e_line"
    printf 'Finding excerpt: %s\n' "$e_excerpt"
    printf '%s\n' '---'
    case "$tier" in
      1) t1=$((t1 + 1)) total_t1=$((total_t1 + 1)) ;;
      2) t2=$((t2 + 1)) total_t2=$((total_t2 + 1)) ;;
      *) t3=$((t3 + 1)) total_t3=$((total_t3 + 1)) ;;
    esac
  done <"$WORK/emitted.tsv"
  flush_file
else
  {
    while IFS="$TAB" read -r e_file e_line e_shape e_analyzer e_root e_symbol e_excerpt; do
      [[ -n "$e_shape" ]] || continue
      if [[ "$e_file" != "$cur_file" ]]; then
        cur_file="$e_file"
        files_audited=$((files_audited + 1))
      fi
      dc_shape_tier_reply "$e_shape"
      tier="$DC_TIER"
      case "$tier" in
        1) total_t1=$((total_t1 + 1)) ;;
        2) total_t2=$((total_t2 + 1)) ;;
        *) total_t3=$((total_t3 + 1)) ;;
      esac
      printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$e_file" "$e_line" "$e_shape" "$e_analyzer" "$e_root" "$e_symbol" "$tier" "$e_excerpt"
    done <"$WORK/emitted.tsv"
  } >"$WORK/emitted_tiered.tsv"
fi

covered_n=0
uncovered_n=0
{
  for cov_file in ${SOURCE_FILES[@]+"${SOURCE_FILES[@]}"}; do
    if [[ -n "${DC_COVERED[$cov_file]:-}" ]]; then
      covered_n=$((covered_n + 1))
      continue
    fi
    cov_reason="${DC_UNCOVERED[$cov_file]:-}"
    if [[ -z "$cov_reason" ]]; then
      if [[ -n "${NOLANE_IN_SCOPE[$cov_file]:-}" ]]; then
        cov_reason='no analyzer for the language'
      else
        cov_reason='analyzer not selected'
      fi
    fi
    printf '%s\t%s\n' "$cov_file" "$cov_reason"
    uncovered_n=$((uncovered_n + 1))
  done
} >"$WORK/uncovered.tsv"
if [[ -s "$WORK/uncovered.tsv" ]]; then
  LC_ALL=C sort -o "$WORK/uncovered.tsv" "$WORK/uncovered.tsv"
fi

if [[ "$JSON_OUT" == '1' ]]; then
  dc_emit_json "$ANALYZERS_TSV" "$WORK/emitted_tiered.tsv" "$WORK/uncovered.tsv" "$NOTES_TSV" \
    "$analyzers_ran" "$analyzers_skipped" "$analyzers_degraded" "$analyzers_zero" "$analyzers_nomanifest" \
    "$covered_n" "$uncovered_n" "$TOTAL_CAND" "$EMITTED" "$DROPPED" "$MAX" \
    "$files_audited" "$total_t1" "$total_t2" "$total_t3"
  exit 0
fi

printf 'Summary analyzers: ran=%s skipped=%s degraded=%s scanned-zero-files=%s no-manifest=%s\n' \
  "$analyzers_ran" "$analyzers_skipped" "$analyzers_degraded" "$analyzers_zero" "$analyzers_nomanifest"
printf 'Summary coverage: covered=%s uncovered=%s\n' "$covered_n" "$uncovered_n"
printf 'Summary candidates: total=%s emitted=%s dropped-by-cap=%s cap=%s\n' \
  "$TOTAL_CAND" "$EMITTED" "$DROPPED" "$MAX"
printf 'Summary total: files-with-findings=%s T1=%s T2=%s T3=%s\n' \
  "$files_audited" "$total_t1" "$total_t2" "$total_t3"

if [[ "$uncovered_n" -gt 0 ]]; then
  while IFS="$TAB" read -r u_file u_reason; do
    [[ -n "$u_file" ]] || continue
    printf 'Note: uncovered %s — %s\n' "$u_file" "$u_reason"
  done <"$WORK/uncovered.tsv"
elif [[ "$TOTAL_CAND" -eq 0 ]]; then
  if [[ "$analyzers_ran" -eq 0 ]]; then
    echo "Note: no analyzer ran — this is a scan of nothing, not a clean bill. Read the Analyzer lines above before reporting anything as clean."
  else
    echo "Note: no candidates from the analyzers that ran — read their Analyzer lines for what each one actually covered."
  fi
fi

exit 0
