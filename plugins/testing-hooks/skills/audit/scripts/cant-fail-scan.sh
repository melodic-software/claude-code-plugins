#!/usr/bin/env bash
# GENERATED from plugins/testing/skills/audit/scripts/cant-fail-scan.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
set -uo pipefail

usage() {
  cat <<'EOF'
cant-fail-scan.sh — detect tests that cannot fail.

Usage: cant-fail-scan.sh [--repo <dir> | --file <path> [--lines <list>]] [[--blocks] [--brief] | --check [--strict] | --findings | --count | --json | --help]
       cant-fail-scan.sh --file <path> --inventory <text> [--inventory <text>...]

  (no arg)    print one finding line per detection, then the coverage block; exit 0 (2 on scan gap)
  --check     exit 1 when a gating rule fired, 2 when the scan could not run, could not fully
              read its inputs, or examined 0 test files, 0 only for a fully read finding-free
              scan of at least one test file (fail closed)
  --strict    with --check: mock-only-oracle and the runner config findings gate too
              (advisory otherwise; one switch for all three, no finer grain)
  --findings  emit a detector-findings-conforming findings file on stdout; coverage on stderr;
              refuses (exit 2) when no test file was examined or no branch is checked out
  --count     integer finding count on stdout, coverage block on stderr
  --json      emit one structured JSON object (root, counts, rules, findings, coverage) on stdout
              instead of the text report; combines with --check and --strict
  --repo <d>  scan directory <d> (aliases $CANT_FAIL_SCAN_ROOT; takes precedence over it)
  --file <p>  scan exactly one test file instead of the tree; same modes and exit codes
  --lines <l> with --file: report only findings whose test block overlaps these lines
              (a list like 12,20-24), for an edit hook scoped to what the edit changed
  --blocks    also print `block <file>:<start>-<end> <ordinal> <name>` per examined test
              block (within --lines); the ordinal tells same-named blocks apart
  --brief     finding lines with no threshold or Action, then one `action [rule-<slug>] <text>`
              line per distinct Action
  --inventory <text>
              with --file, repeatable: no rules; for the n-th <text>, one record per line
              `n<TAB>test|assertion|skip<TAB><count><TAB><line>`, one per equality with a
              literal side `n<TAB>expect<TAB><actual><TAB><literal>`, and `n<TAB>unjudged`
              when the text ends inside a string or comment, judged with the adapter and
              config of the --file path. `rule<TAB><slug><TAB><level>` comes first per
              configured rule level; an excluded or unclaimed path prints nothing else

Rules v1: testing/audit/rule-zero-assertion, testing/audit/rule-recomputed-expectation,
testing/audit/rule-conditional-assertion, testing/audit/rule-inert-assertion, testing/audit/rule-mock-only-oracle, and over each Playwright config found,
testing/audit/rule-flaky-passes-suite and testing/audit/rule-only-not-forbidden, and
rule-flaky-passes-suite over pytest and Vitest configs and Jest retryTimes calls.
Report-only, never gating:
testing/audit/rule-constant-restatement, testing/audit/rule-source-text-read,
testing/audit/rule-recomputed-derived,
testing/audit/rule-snapshot-only, testing/audit/rule-weak-oracle,
testing/audit/rule-throw-only-oracle.
Exempt a deliberate case with `cant-fail-ok: <reason>` in the test, or anywhere in the
config. Scan root: $CANT_FAIL_SCAN_ROOT, else the cwd's git toplevel, else
$CLAUDE_PROJECT_DIR; unresolvable refuses rather than guessing.
EOF
}

mode="report"
strict=0
json_out=0
REPO_ARG=""
FILE=""
SCOPE_LINES=""
INV_TEXTS=()
list_blocks=0
brief=0
blk_lines=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --blocks) list_blocks=1 ;;
    --brief) brief=1 ;;
    --check) mode="check" ;;
    --findings) mode="findings" ;;
    --count) mode="count" ;;
    --json) json_out=1 ;;
    --strict) strict=1 ;;
    --repo)
      if [[ $# -lt 2 || -z "$2" ]]; then
        printf 'ERROR: --repo needs a directory\n' >&2
        usage >&2
        exit 2
      fi
      REPO_ARG="$2"
      shift
      ;;
    --file)
      if [[ $# -lt 2 || -z "$2" ]]; then
        printf 'ERROR: --file needs a path\n' >&2
        usage >&2
        exit 2
      fi
      FILE="$2"
      shift
      ;;
    --lines)
      if [[ $# -lt 2 || ! "$2" =~ ^[0-9]+(-[0-9]+)?(,[0-9]+(-[0-9]+)?)*$ ]]; then
        printf 'ERROR: --lines needs a list like 12,20-24\n' >&2
        exit 2
      fi
      SCOPE_LINES="$2"
      shift
      ;;
    --inventory)
      if [[ $# -lt 2 || ! -r "$2" ]]; then
        printf 'ERROR: --inventory needs a readable file\n' >&2
        exit 2
      fi
      mode="inventory"
      INV_TEXTS+=("$2")
      shift
      ;;
    *)
      printf 'ERROR: unknown argument %s\n' "$1" >&2
      usage >&2
      exit 2
      ;;
  esac
  shift
done

dir_of() {
  local p="$1"
  if [[ "$p" != *[!/]* ]]; then
    DIR_OF=/
    [[ -n "$p" ]] || DIR_OF=.
    return 0
  fi
  p="${p%"${p##*[!/]}"}"
  if [[ "$p" != */* ]]; then
    DIR_OF=.
    return 0
  fi
  p="${p%/*}"
  p="${p%"${p##*[!/]}"}"
  DIR_OF="${p:-/}"
}
dir_of "${BASH_SOURCE[0]}"
SCRIPT_DIR="$(cd "$DIR_OF" && pwd)"
AWK_PROG="$SCRIPT_DIR/cant-fail-scan.awk"
MASK_AWK="$SCRIPT_DIR/mask-js.awk"
CONFIG_AWK="$SCRIPT_DIR/runner-config-scan.awk"
RETRY_AWK="$SCRIPT_DIR/retry-config-scan.awk"
require_readable() {
  [[ -r "$1" ]] && return 0
  printf 'ERROR: %s not found: %s\n' "$2" "$1" >&2
  exit 2
}
require_readable "$AWK_PROG" 'rule engine'
require_readable "$MASK_AWK" 'shared JavaScript masker'
require_readable "$CONFIG_AWK" 'runner-config rule engine'
require_readable "$RETRY_AWK" 'retry-setting rule engine'
LOADER="$SCRIPT_DIR/adapter-load.awk"
CLASSIFY_AWK="$SCRIPT_DIR/classify-files.awk"
require_readable "$LOADER" 'adapter loader'
require_readable "$CLASSIFY_AWK" 'file classifier'
ADAPTER_DIR="$SCRIPT_DIR/../adapters"

if ((list_blocks || brief)) && [[ "$mode" != report ]]; then
  printf 'ERROR: --blocks and --brief apply to the report mode only\n' >&2
  exit 2
fi
if ((list_blocks || brief)) && ((json_out)); then
  printf 'ERROR: --blocks and --brief cannot combine with --json\n' >&2
  exit 2
fi
if ((json_out)) && [[ "$mode" != report && "$mode" != check ]]; then
  printf 'ERROR: --json applies to report and --check modes only\n' >&2
  exit 2
fi
if [[ (-n "$SCOPE_LINES" || "$mode" == inventory) && -z "$FILE" ]]; then
  printf 'ERROR: --lines and --inventory need --file\n' >&2
  exit 2
fi
ROOT_SOURCE=""
if [[ -n "$FILE" ]]; then
  if [[ ! -f "$FILE" ]]; then
    printf 'ERROR: --file is not a file: %s\n' "$FILE" >&2
    exit 2
  fi
  dir_of "$FILE"
  ROOT="$(cd "$DIR_OF" && pwd)"
  FILE="$ROOT/${FILE##*/}"
  ROOT_SOURCE="--file"
elif [[ -n "$REPO_ARG" ]]; then
  if [[ ! -d "$REPO_ARG" ]]; then
    printf 'ERROR: --repo does not exist or is not a directory: %s\n' "$REPO_ARG" >&2
    exit 2
  fi
  ROOT="$(cd "$REPO_ARG" && pwd)"
  ROOT_SOURCE="--repo"
elif [[ -n "${CANT_FAIL_SCAN_ROOT:-}" ]]; then
  ROOT="$CANT_FAIL_SCAN_ROOT"
  ROOT_SOURCE="\$CANT_FAIL_SCAN_ROOT"
else
  ROOT="$(git rev-parse --show-toplevel 2>/dev/null | tr -d '\r')"
  ROOT_SOURCE="git toplevel"
  if [[ -z "$ROOT" ]]; then
    ROOT="${CLAUDE_PROJECT_DIR:-}"
    ROOT_SOURCE="\$CLAUDE_PROJECT_DIR"
  fi
fi
if [[ -z "$ROOT" ]]; then
  cat >&2 <<'EOF'
ERROR: no scan root resolved — refusing to scan.

Tried, in order: $CANT_FAIL_SCAN_ROOT, the current directory's git toplevel,
then $CLAUDE_PROJECT_DIR. None resolved, and there is deliberately no fallback
to the current directory: outside a repository that is usually the user
profile, and a scan of the wrong tree that reports "no findings" is
indistinguishable from a clean bill.

Fix by running from inside the repository to scan, or set $CANT_FAIL_SCAN_ROOT
to the directory to scan explicitly (a supported operator lever; point it at a
subdirectory to narrow the scan).
EOF
  exit 2
fi
if [[ ! -d "$ROOT" ]]; then
  printf 'ERROR: scan root does not exist or is not a directory: %s\n' "$ROOT" >&2
  exit 2
fi

SCRATCH="$(mktemp -d)" || {
  printf 'ERROR: could not create a temporary directory; refusing to scan.\n' >&2
  exit 2
}
trap 'rm -rf "${SCRATCH:?}"' EXIT
WALK_ERR="$SCRATCH/walk-errors"
ADAPTER_TABLE="$SCRATCH/adapters"
: >"$WALK_ERR"
EXTEND_FILE=""
ENGINE_DIR=""

TOP=""
REPO_PREFIX=""
{
  IFS= read -r TOP
  IFS= read -r REPO_PREFIX
} < <(git -C "$ROOT" rev-parse --show-toplevel --show-prefix 2>/dev/null)
TOP="${TOP//$'\r'/}"
REPO_PREFIX="${REPO_PREFIX//$'\r'/}"

CFG_ROOT="${TOP:-${CLAUDE_PROJECT_DIR:-$ROOT}}"
tc_layers=0 tc_read=0
for f in "$CFG_ROOT/docs/conventions/testing.yaml" "$CFG_ROOT/docs/conventions/testing.md" \
  "$CFG_ROOT/docs/conventions/testing.local.yaml" \
  "$CFG_ROOT/.claude/testing.yaml" "$CFG_ROOT/.claude/testing.local.yaml" \
  "${HOME:+$HOME/.claude/testing.yaml}"; do
  [[ -n "$f" && -f "$f" ]] && tc_layers=$((tc_layers + 1))
done
tc_extra=()
tc_enable=()
tc_exclude_re=()
tc_include_re=()
tc_uncovered=()
tc_pk_re=()
tc_pk_kind=()
declare -A tc_on=() tc_off=() rule_level=()
if ((tc_layers)); then
  RESOLVER="${SCRIPT_DIR%/*/*/*}/scripts/resolve-config.sh"
  require_readable "$RESOLVER" 'config resolver'
  # shellcheck source-path=SCRIPTDIR/../../..
  # shellcheck source=scripts/resolve-config.sh
  source "$RESOLVER"
  tc_out="$(bash "$RESOLVER" --root "$CFG_ROOT" ${FILE:+--quick})" || {
    printf 'ERROR: the testing config did not resolve (see above); refusing to scan.\n' >&2
    exit 2
  }
  while IFS=$'\t' read -r key val; do
    case "$key" in
      layer) tc_read=$((tc_read + 1)) ;;
      adapters.enable)
        tc_enable+=("$val")
        tc_on[$val]=1
        ;;
      adapters.disable) tc_off[$val]=1 ;;
      paths.exclude)
        tcfg_glob_re "$val"
        tc_exclude_re+=("$TCFG_RE")
        ;;
      paths.include)
        tcfg_glob_re "$val"
        tc_include_re+=("$TCFG_RE")
        ;;
      adapter_dirs) for f in "$val"/*.yaml; do [[ -f "$f" ]] && tc_extra+=("$f"); done ;;
      extend.*)
        val="${key#extend.}"$'\t'"$val"
        EXTEND_FILE="$SCRATCH/extend"
        printf '%s\t%s\n' "${val%%.*}" "${val#*.}" >>"$EXTEND_FILE"
        ;;
      rules.*) rule_level[${key#rules.}]="$val" ;;
      hook.uncovered) tc_uncovered+=("$val") ;;
      project_kinds)
        tcfg_norm "${val%=*}"
        tcfg_glob_re "$TCFG_NORM"
        tc_pk_re+=("$TCFG_RE")
        tc_pk_kind+=("${val##*=}")
        ;;
      *) ;;
    esac
  done <<<"$tc_out"
fi
adapter_on() {
  [[ -z "${tc_off[$1]:-}" ]] && [[ ${#tc_enable[@]} -eq 0 || -n "${tc_on[$1]:-}" ]]
}

if ! awk -v EXTEND="$EXTEND_FILE" -f "$LOADER" "$ADAPTER_DIR"/*.yaml ${tc_extra[@]+"${tc_extra[@]}"} >"$ADAPTER_TABLE"; then
  printf 'ERROR: adapter load failed (see above); refusing to scan.\n' >&2
  exit 2
fi
adapter_ids=()
declare -A a_lang=() a_globs=() a_cglobs=() a_cregex=() a_detect=() a_advisory=()
all_globs=()
while IFS=$'\t' read -r id key val; do
  [[ -n "${a_lang[$id]+x}" ]] || {
    adapter_ids+=("$id")
    a_lang[$id]=""
  }
  case "$key" in
    language) a_lang[$id]="$val" ;;
    files)
      a_globs[$id]+="$val"$'\n'
      all_globs+=("$val")
      ;;
    claim_by_content.files) a_cglobs[$id]+="$val"$'\n' ;;
    claim_by_content.any_regex) a_cregex[$id]+="$val"$'\n' ;;
    detect.any_regex) a_detect[$id]+="$val"$'\n' ;;
    advisory) [[ "$val" == true ]] && adapter_on "$id" && a_advisory[$id]=1 ;;
    *) ;;
  esac
done <"$ADAPTER_TABLE"

collect_files() {
  find "$ROOT" \
    \( -name .git -o -name node_modules -o -name vendor -o -name dist \
    -o -name build -o -name out -o -name obj -o -name bin -o -name target \
    -o -name .work -o -name __pycache__ -o -name .venv -o -name venv \
    -o \( -name fixtures -path '*/evals/fixtures' \) \) -prune \
    -o -type f -print 2>>"$WALK_ERR"
}

include_files() {
  [[ ${#tc_include_re[@]} -gt 0 && -z "$FILE" ]] || return 0
  local f rel re
  while IFS= read -r f; do
    rel="$REPO_PREFIX${f#"$ROOT"/}"
    for re in "${tc_include_re[@]}"; do
      if [[ "$rel" =~ $re ]]; then
        printf '%s\n' "$f"
        break
      fi
    done
  done < <(find "$ROOT" \( -name .git -o -name node_modules \) -prune -o -type f -print 2>>"$WALK_ERR")
}

EXCL_FILE=""
if [[ ${#tc_exclude_re[@]} -gt 0 ]]; then
  EXCL_FILE="$SCRATCH/excl.re"
  printf '%s\n' "${tc_exclude_re[@]}" >"$EXCL_FILE"
fi
INCL_FILE=""
if [[ ${#tc_include_re[@]} -gt 0 ]]; then
  INCL_FILE="$SCRATCH/incl.re"
  printf '%s\n' "${tc_include_re[@]}" >"$INCL_FILE"
fi

SCAN_RETRY=0
[[ "$mode" != inventory && -z "$SCOPE_LINES" ]] && SCAN_RETRY=1
AWK_BIN="${CANT_FAIL_SCAN_AWK:-}"
if [[ -z "$AWK_BIN" ]]; then
  _awk_path="$(command -v awk 2>/dev/null || true)"
  if [[ "$_awk_path" == /usr/bin/awk || "$_awk_path" == /bin/awk ]] && command -v mawk >/dev/null 2>&1; then
    AWK_BIN="$(command -v mawk)"
  else
    AWK_BIN="awk"
  fi
fi

js_files=()
py_files=()
cs_files=()
sh_files=()
ps_files=()
go_files=()
cfg_files=()
rc_py_files=()
rc_vt_files=()
rc_js_files=()
tc_excluded=0
tc_unclaimed=0
tc_disabled=0
tc_off_winner=""
declare -A file_adapter=()
JSCHECK_Z="$SCRATCH/jscheck.z"
: >"$JSCHECK_Z"
exec 3>"$JSCHECK_Z"

while IFS=$'\t' read -r c_kind c_a c_b; do
  case "$c_kind" in
    CFG) cfg_files+=("$c_a") ;;
    RCPY) rc_py_files+=("$c_a") ;;
    RCVT) rc_vt_files+=("$c_a") ;;
    JSCHECK) printf '%s\0' "$c_a" >&3 ;;
    EXCL)
      tc_excluded=$((tc_excluded + 1))
      file_adapter[$c_a]=""
      ;;
    TEST)
      id="$c_a"
      f="$c_b"
      if [[ -z "$id" || "$id" == "-" ]]; then
        tc_unclaimed=$((tc_unclaimed + 1))
        file_adapter[$f]=""
        continue
      fi
      if ! adapter_on "$id"; then
        tc_disabled=$((tc_disabled + 1))
        tc_off_winner="$id"
        file_adapter[$f]=""
        continue
      fi
      file_adapter[$f]="$id"
      case "${a_lang[$id]}" in
        js) js_files+=("$f") ;;
        python) py_files+=("$f") ;;
        cs) cs_files+=("$f") ;;
        bash) sh_files+=("$f") ;;
        pwsh) ps_files+=("$f") ;;
        go) go_files+=("$f") ;;
        *) ;;
      esac
      ;;
    *) ;;
  esac
done < <(
  {
    if [[ -n "$FILE" ]]; then
      printf '%s\n' "$FILE"
    else
      collect_files
      include_files
    fi
  } | LC_ALL=C sort -u | "$AWK_BIN" -v ADAPTER_TABLE="$ADAPTER_TABLE" -v ROOT="$ROOT" \
    -v REPO_PREFIX="$REPO_PREFIX" -v EXCL_FILE="$EXCL_FILE" -v INCL_FILE="$INCL_FILE" \
    -v SCAN_RETRY="$SCAN_RETRY" -f "$CLASSIFY_AWK" 2>>"$WALK_ERR"
)
exec 3>&-

if [[ "$mode" == inventory ]]; then
  for key in "${!rule_level[@]}"; do printf 'rule\t%s\t%s\n' "$key" "${rule_level[$key]}"; done
  id="${file_adapter[$FILE]:-}"
  [[ -n "$id" ]] || exit 0
  n=0
  for t in "${INV_TEXTS[@]}"; do
    n=$((n + 1))
    "$AWK_BIN" -v ADAPTER="$id" -v ADAPTER_TABLE="$ADAPTER_TABLE" -v INVENTORY="$n" \
      -f "$MASK_AWK" -f "$AWK_PROG" "$t" || exit 2
  done
  exit 0
fi

PYTEST_NAMES=(pytest.toml .pytest.toml pytest.ini .pytest.ini pyproject.toml tox.ini setup.cfg)
VITEST_EXTS=(ts mts cts js mjs cjs)
if [[ "$SCAN_RETRY" -eq 1 && -s "$JSCHECK_Z" ]]; then
  mapfile -t rc_js_files < <(LC_ALL=C xargs -0 -r grep -lE 'retryTimes' -- <"$JSCHECK_Z" 2>/dev/null | LC_ALL=C sort)
fi

enum_js="${#js_files[@]}"
enum_py="${#py_files[@]}"
enum_cs="${#cs_files[@]}"
enum_sh="${#sh_files[@]}"
enum_ps="${#ps_files[@]}"
enum_go="${#go_files[@]}"
examined=0
unreadable=0
lost=0
blocks=0
exempted=0
cfg_enum="${#cfg_files[@]}"
cfg_examined=0
cfg_shadowed=0
cfg_unparsed=0
cfg_unreadable=0
rc_py_enum=0
rc_py_exam=0
rc_py_shadow=0
rc_vt_enum="${#rc_vt_files[@]}"
rc_vt_exam=0
rc_vt_shadow=0
rc_js_exam=0
rc_unreadable=0
n_rcfg=0
x_rcfg=0
d_rcfg=0

f_rule=()
f_loc=()
f_detail=()
f_lang=()
f_sev=()
n_cf1=0
n_adv=0
n_cf2=0
n_cf3=0
x_cf1=0
x_cf3=0
n_cfg1=0
n_cfg2=0
x_cfg1=0
x_cfg2=0
d_cfg1=0
d_cfg2=0
n_ia=0
n_cr=0
n_st=0
n_ca=0
n_rd=0
n_so=0
n_wo=0
n_to=0

SOURCE_EXT_RE='\.(ts|tsx|mts|cts|js|jsx|mjs|cjs|py|cs|razor|go|sh|bash|ps1|psm1|vue|svelte)$'
TRACKED_LOADED=0
TOP_PHYSICAL=""
declare -A TRACKED_FILES=()
declare -A DIR_PHYSICAL=()

load_tracked_index() {
  ((TRACKED_LOADED)) && return 0
  TRACKED_LOADED=1
  [[ -n "$TOP" ]] || TOP="$(git -C "$ROOT" rev-parse --show-toplevel 2>/dev/null | tr -d '\r')"
  [[ -n "$TOP" ]] || return 0
  TOP_PHYSICAL="$(cd "$TOP" 2>/dev/null && pwd -P)" || return 0
  local tf
  while IFS= read -r -d '' tf; do
    [[ -n "$tf" ]] && TRACKED_FILES["$tf"]=1
  done < <(git -C "$TOP" ls-files -z 2>/dev/null)
}

SOURCE_TARGET=""
source_target() {
  SOURCE_TARGET=""
  local file="$1" path="$2" cand cdir dir rel glob
  [[ "$path" =~ $SOURCE_EXT_RE && "$path" != /* ]] || return 0
  load_tracked_index
  [[ -n "$TOP_PHYSICAL" ]] || return 0
  for cand in "${file%/*}/$path" "$TOP/$path"; do
    [[ -f "$cand" ]] || continue
    cdir="${cand%/*}"
    dir="${DIR_PHYSICAL[$cdir]:-}"
    if [[ -z "$dir" ]]; then
      dir="$(cd "$cdir" 2>/dev/null && pwd -P)" || continue
      DIR_PHYSICAL["$cdir"]="$dir"
    fi
    rel="$dir/${cand##*/}"
    [[ "$rel" == "$TOP_PHYSICAL"/* ]] || continue
    rel="${rel#"$TOP_PHYSICAL"/}"
    for glob in "${all_globs[@]}"; do
      # shellcheck disable=SC2053 # the glob is a pattern on purpose
      [[ "${rel##*/}" == $glob ]] && return 0
    done
    [[ -n "${TRACKED_FILES[$rel]:-}" ]] || continue
    SOURCE_TARGET="$rel"
    return 0
  done
}

tc_dropped=0
tc_gate=0
tc_ungate=0
rule_override() {
  case "${rule_level[$1]:-}" in
    off)
      tc_dropped=$((tc_dropped + 1))
      return 1
      ;;
    warn) [[ "$2" -eq 1 ]] && tc_ungate=$((tc_ungate + 1)) ;;
    error) [[ "$2" -eq 0 ]] && tc_gate=$((tc_gate + 1)) ;;
    *) ;;
  esac
  return 0
}

engine() {
  "$AWK_BIN" -v ADAPTER="${file_adapter[$1]}" -v ADAPTER_TABLE="$ADAPTER_TABLE" -v SCOPE="$SCOPE_LINES" -v BLOCKS="$list_blocks" \
    -f "$MASK_AWK" -f "$AWK_PROG" "$1"
}

engine_batch() {
  local adapter_id="$1"
  shift
  "$AWK_BIN" -v BATCH=1 -v ADAPTER="$adapter_id" -v ADAPTER_TABLE="$ADAPTER_TABLE" -v SCOPE="$SCOPE_LINES" -v BLOCKS="$list_blocks" \
    -f "$MASK_AWK" -f "$AWK_PROG" "$@"
}

declare -A BATCH_RECS=()
BATCH_MODE=0

scan_one() {
  local file="$1" rel kind slug line detail target gates sev rec_buf
  rel="$REPO_PREFIX${file#"$ROOT"/}"
  if [[ ! -f "$file" || ! -r "$file" ]]; then
    unreadable=$((unreadable + 1))
    printf 'unreadable: %s\n' "$rel" >>"$WALK_ERR"
    return 0
  fi
  examined=$((examined + 1))
  if [[ "$BATCH_MODE" -eq 1 ]]; then
    if [[ ! -s "$file" ]]; then
      rec_buf=$'B\t0\n'
    elif [[ -n "${BATCH_RECS[$file]+x}" ]]; then
      rec_buf="${BATCH_RECS[$file]}"
    else
      printf 'engine: no records for %s\n' "$file" >>"$WALK_ERR"
      return 0
    fi
  else
    rec_buf="$(engine "$file" 2>>"$WALK_ERR")"
  fi
  while IFS=$'\t' read -r kind slug line detail; do
    [[ -n "$kind" ]] || continue
    if [[ "$kind" == S ]]; then
      source_target "$file" "$detail"
      target="$SOURCE_TARGET"
      [[ -n "$target" ]] || continue
      kind="$slug" slug=source-text-read detail="reads tracked source file $target as text"
    fi
    case "$kind" in
      B) blocks=$((blocks + slug)) ;;
      K) blk_lines+=("block $rel:$slug $line $detail") ;;
      L) lost=$((lost + 1)) ;;
      F)
        gates=0
        sev="report-only"
        case "$slug" in
          zero-assertion | recomputed-expectation | conditional-assertion | inert-assertion)
            if [[ -z "${a_advisory[${file_adapter[$file]}]:-}" || "$strict" -eq 1 ]]; then
              gates=1
              sev="gating"
            else
              sev="advisory"
            fi
            ;;
          mock-only-oracle)
            if [[ "$strict" -eq 1 ]]; then
              gates=1
              sev="gating"
            else
              sev="advisory"
            fi
            ;;
          *) ;;
        esac
        if [[ ${#rule_level[@]} -gt 0 ]]; then
          rule_override "$slug" "$gates" || continue
          case "${rule_level[$slug]:-}" in
            error) sev="gating" ;;
            warn) sev="advisory" ;;
            *) ;;
          esac
        fi
        f_rule+=("$slug")
        f_loc+=("$rel:$line")
        f_detail+=("$detail")
        f_lang+=("${a_lang[${file_adapter[$file]}]}")
        f_sev+=("$sev")
        case "$slug" in
          zero-assertion) n_cf1=$((n_cf1 + 1)) ;;
          recomputed-expectation) n_cf2=$((n_cf2 + 1)) ;;
          mock-only-oracle) n_cf3=$((n_cf3 + 1)) ;;
          inert-assertion) n_ia=$((n_ia + 1)) ;;
          constant-restatement) n_cr=$((n_cr + 1)) ;;
          source-text-read) n_st=$((n_st + 1)) ;;
          conditional-assertion) n_ca=$((n_ca + 1)) ;;
          recomputed-derived) n_rd=$((n_rd + 1)) ;;
          snapshot-only) n_so=$((n_so + 1)) ;;
          weak-oracle) n_wo=$((n_wo + 1)) ;;
          throw-only-oracle) n_to=$((n_to + 1)) ;;
          *) printf 'engine drift: unknown finding rule %s\n' "$slug" >>"$WALK_ERR" ;;
        esac
        case "$slug" in
          zero-assertion | recomputed-expectation | conditional-assertion | inert-assertion) [[ -n "${a_advisory[${file_adapter[$file]}]:-}" ]] && n_adv=$((n_adv + 1)) ;;
          *) ;;
        esac
        ;;
      X)
        exempted=$((exempted + 1))
        case "$slug" in
          zero-assertion) x_cf1=$((x_cf1 + 1)) ;;
          recomputed-expectation | inert-assertion | constant-restatement | source-text-read | conditional-assertion | recomputed-derived | snapshot-only | weak-oracle | throw-only-oracle) ;;
          mock-only-oracle) x_cf3=$((x_cf3 + 1)) ;;
          *) printf 'engine drift: unknown exempt rule %s\n' "$slug" >>"$WALK_ERR" ;;
        esac
        ;;
      E) printf 'engine: %s %s\n' "${slug:-}" "${line:-}" >>"$WALK_ERR" ;;
      *) printf 'engine drift: unrecognized record kind %s\n' "$kind" >>"$WALK_ERR" ;;
    esac
  done <<<"$rec_buf"
}

scan_config() {
  local file="$1" rel kind slug line detail
  rel="$REPO_PREFIX${file#"$ROOT"/}"
  if [[ ! -f "$file" || ! -r "$file" ]]; then
    cfg_unreadable=$((cfg_unreadable + 1))
    printf 'unreadable playwright config: %s\n' "$rel" >>"$WALK_ERR"
    return 0
  fi
  while IFS=$'\t' read -r kind slug line detail; do
    case "$kind" in
      C)
        if [[ "$slug" == "1" ]]; then
          cfg_examined=$((cfg_examined + 1))
        else
          cfg_unparsed=$((cfg_unparsed + 1))
        fi
        ;;
      F)
        rule_override "$slug" "$strict" || continue
        f_rule+=("$slug")
        f_loc+=("$rel:$line")
        f_detail+=("$detail")
        f_lang+=(config)
        if [[ "${rule_level[$slug]:-}" == error ]] || [[ "$strict" -eq 1 && "${rule_level[$slug]:-}" != warn ]]; then
          f_sev+=(gating)
        else
          f_sev+=(advisory)
        fi
        case "$slug" in
          flaky-passes-suite) n_cfg1=$((n_cfg1 + 1)) ;;
          only-not-forbidden) n_cfg2=$((n_cfg2 + 1)) ;;
          *) printf 'engine drift: unknown config finding rule %s\n' "$slug" >>"$WALK_ERR" ;;
        esac
        ;;
      X)
        exempted=$((exempted + 1))
        case "$slug" in
          flaky-passes-suite) x_cfg1=$((x_cfg1 + 1)) ;;
          only-not-forbidden) x_cfg2=$((x_cfg2 + 1)) ;;
          *) printf 'engine drift: unknown config exempt rule %s\n' "$slug" >>"$WALK_ERR" ;;
        esac
        ;;
      D)
        case "$slug" in
          flaky-passes-suite) d_cfg1=$((d_cfg1 + 1)) ;;
          only-not-forbidden) d_cfg2=$((d_cfg2 + 1)) ;;
          *) printf 'engine drift: unknown config decline rule %s\n' "$slug" >>"$WALK_ERR" ;;
        esac
        ;;
      E) printf 'config engine: %s %s\n' "${slug:-}" "${line:-}" >>"$WALK_ERR" ;;
      *) printf 'engine drift: unrecognized config record kind %s\n' "$kind" >>"$WALK_ERR" ;;
    esac
  done < <(awk -f "$MASK_AWK" -f "$CONFIG_AWK" "$file" 2>>"$WALK_ERR")
}

scan_files=(${js_files[@]+"${js_files[@]}"} ${py_files[@]+"${py_files[@]}"} ${cs_files[@]+"${cs_files[@]}"}
  ${sh_files[@]+"${sh_files[@]}"} ${ps_files[@]+"${ps_files[@]}"} ${go_files[@]+"${go_files[@]}"})
max_jobs=1
if [[ -z "$FILE" && ${#scan_files[@]} -gt 1 ]]; then
  max_jobs="${CANT_FAIL_SCAN_JOBS:-}"
  [[ "$max_jobs" =~ ^[1-9][0-9]*$ ]] || max_jobs="$(nproc 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null)"
  [[ "$max_jobs" =~ ^[1-9][0-9]*$ ]] || max_jobs=1
fi
if [[ -z "$FILE" && ${#scan_files[@]} -gt 1 ]]; then
  BATCH_MODE=1
  ENGINE_DIR="$SCRATCH"
  declare -A adapter_buckets=()
  for f in "${scan_files[@]}"; do
    [[ -f "$f" && -r "$f" && -s "$f" ]] || continue
    id="${file_adapter[$f]}"
    adapter_buckets["$id"]+="$f"$'\n'
  done
  batch_idx=0
  running=0
  for id in "${!adapter_buckets[@]}"; do
    mapfile -t bucket_files <<<"${adapter_buckets[$id]%$'\n'}"
    nb="${#bucket_files[@]}"
    ((nb > 0)) || continue
    n_slots="$max_jobs"
    ((nb < n_slots)) && n_slots="$nb"
    min_slots=$(((nb + 199) / 200))
    ((n_slots < min_slots)) && n_slots="$min_slots"
    for ((slot = 0; slot < n_slots; slot++)); do
      batch_slice=()
      for ((bi = slot; bi < nb; bi += n_slots)); do
        batch_slice+=("${bucket_files[$bi]}")
      done
      if ((max_jobs > 1 && running >= max_jobs)); then
        wait -n
        running=$((running - 1))
      fi
      if ((max_jobs > 1)); then
        {
          engine_batch "$id" "${batch_slice[@]}" >"$ENGINE_DIR/b$batch_idx.part" 2>"$ENGINE_DIR/b$batch_idx.err"
          mv "$ENGINE_DIR/b$batch_idx.part" "$ENGINE_DIR/b$batch_idx"
        } &
        running=$((running + 1))
      else
        engine_batch "$id" "${batch_slice[@]}" >"$ENGINE_DIR/b$batch_idx" 2>"$ENGINE_DIR/b$batch_idx.err"
      fi
      batch_idx=$((batch_idx + 1))
    done
  done
  ((max_jobs > 1)) && wait
  for ((bi = 0; bi < batch_idx; bi++)); do
    [[ -s "$ENGINE_DIR/b$bi.err" ]] && cat "$ENGINE_DIR/b$bi.err" >>"$WALK_ERR"
    cur_bf=""
    while IFS= read -r bline; do
      if [[ "$bline" == FILE$'\t'* ]]; then
        cur_bf="${bline#FILE$'\t'}"
        BATCH_RECS["$cur_bf"]=""
      elif [[ -n "$cur_bf" ]]; then
        BATCH_RECS["$cur_bf"]+="$bline"$'\n'
      fi
    done <"$ENGINE_DIR/b$bi"
  done
fi
for i in "${!scan_files[@]}"; do
  scan_one "${scan_files[$i]}" "$i"
done

cfg_dirs=()
declare -A cfg_seen=()
for f in ${cfg_files[@]+"${cfg_files[@]}"}; do
  dir_of "$f"
  cfg_dir="$DIR_OF"
  if [[ -z "${cfg_seen[$cfg_dir]:-}" ]]; then
    cfg_seen["$cfg_dir"]=1
    cfg_dirs+=("$cfg_dir")
  fi
done
cfg_shadowed=$((cfg_enum - ${#cfg_dirs[@]}))
for d in ${cfg_dirs[@]+"${cfg_dirs[@]}"}; do
  for ext in ts js mts mjs cts cjs; do
    if [[ -f "$d/playwright.config.$ext" ]]; then
      scan_config "$d/playwright.config.$ext"
      break
    fi
  done
done

scan_retry() {
  local kind="$1" file="$2" rel rec slug line detail
  rel="$REPO_PREFIX${file#"$ROOT"/}"
  if [[ ! -f "$file" || ! -r "$file" ]]; then
    rc_unreadable=$((rc_unreadable + 1))
    printf 'unreadable %s retry setting file: %s\n' "$kind" "$rel" >>"$WALK_ERR"
    return 0
  fi
  case "$kind" in
    pytest) rc_py_exam=$((rc_py_exam + 1)) ;;
    vitest) rc_vt_exam=$((rc_vt_exam + 1)) ;;
    *) rc_js_exam=$((rc_js_exam + 1)) ;;
  esac
  while IFS=$'\t' read -r rec slug line detail; do
    [[ "$rec" == C ]] && continue
    if [[ "$rec" == E ]]; then
      printf 'retry engine: %s %s\n' "${slug:-}" "${line:-}" >>"$WALK_ERR"
      continue
    fi
    if [[ "$slug" != flaky-passes-suite ]]; then
      printf 'engine drift: unknown retry-setting rule %s\n' "$slug" >>"$WALK_ERR"
      continue
    fi
    case "$rec" in
      F)
        rule_override "$slug" "$strict" || continue
        f_rule+=("$slug")
        f_loc+=("$rel:$line")
        f_detail+=("$detail")
        f_lang+=("config-$kind")
        if [[ "${rule_level[$slug]:-}" == error ]] || [[ "$strict" -eq 1 && "${rule_level[$slug]:-}" != warn ]]; then
          f_sev+=(gating)
        else
          f_sev+=(advisory)
        fi
        n_rcfg=$((n_rcfg + 1))
        ;;
      X)
        exempted=$((exempted + 1))
        x_rcfg=$((x_rcfg + 1))
        ;;
      D) d_rcfg=$((d_rcfg + 1)) ;;
      *) printf 'engine drift: unrecognized retry-setting record kind %s\n' "$rec" >>"$WALK_ERR" ;;
    esac
  done < <(awk -v KIND="$kind" -v NAME="${file##*/}" -f "$MASK_AWK" -f "$RETRY_AWK" "$file" 2>>"$WALK_ERR")
}

declare -A rc_seen=()
for f in ${rc_py_files[@]+"${rc_py_files[@]}"}; do
  dir_of "$f"
  d="$DIR_OF"
  [[ -z "${rc_seen[$d]:-}" ]] || continue
  rc_seen["$d"]=1
  picked=""
  for n in "${PYTEST_NAMES[@]}"; do
    c="$d/$n"
    [[ -f "$c" ]] || continue
    case "$n" in
      pyproject.toml) grep -qE '^[[:space:]]*\[[[:space:]]*tool\.pytest(\.ini_options)?[[:space:]]*\]' -- "$c" 2>/dev/null || continue ;;
      tox.ini) grep -qE '^[[:space:]]*\[[[:space:]]*pytest[[:space:]]*\]' -- "$c" 2>/dev/null || continue ;;
      setup.cfg) grep -qE '^[[:space:]]*\[[[:space:]]*tool:pytest[[:space:]]*\]' -- "$c" 2>/dev/null || continue ;;
      *) ;;
    esac
    rc_py_enum=$((rc_py_enum + 1))
    if [[ -z "$picked" ]]; then picked="$c"; else rc_py_shadow=$((rc_py_shadow + 1)); fi
  done
  [[ -z "$picked" ]] || scan_retry pytest "$picked"
done
rc_seen=()
for f in ${rc_vt_files[@]+"${rc_vt_files[@]}"}; do
  dir_of "$f"
  d="$DIR_OF"
  [[ -z "${rc_seen[$d]:-}" ]] || continue
  rc_seen["$d"]=1
  picked=""
  for n in vitest vite; do
    for e in "${VITEST_EXTS[@]}"; do
      c="$d/$n.config.$e"
      [[ -f "$c" ]] || continue
      if [[ -z "$picked" ]]; then picked="$c"; else rc_vt_shadow=$((rc_vt_shadow + 1)); fi
    done
  done
  [[ -z "$picked" ]] || scan_retry vitest "$picked"
done
for f in ${rc_js_files[@]+"${rc_js_files[@]}"}; do
  scan_retry jest "$f"
done

cfg_findings=$((n_cfg1 + n_cfg2 + n_rcfg))
advisory=$((n_cf3 + cfg_findings + n_adv))
report_only=$((n_cr + n_st + n_rd + n_so + n_wo + n_to))
total=$((n_cf1 + n_cf2 + n_ca + n_ia + n_cf3 + cfg_findings + report_only))
gating=$((n_cf1 + n_cf2 + n_ca + n_ia - n_adv))
[[ "$strict" -eq 1 ]] && gating=$((gating + n_cf3 + cfg_findings + n_adv))
gating=$((gating + tc_gate - tc_ungate))
walk_errors=0
while IFS= read -r err_line || [[ -n "$err_line" ]]; do
  [[ "$err_line" == *[!$' \t']* ]] && walk_errors=$((walk_errors + 1))
done <"$WALK_ERR"
read_gap() {
  ((unreadable > 0 || cfg_unreadable > 0 || walk_errors > 0))
}
enumerated=$((enum_js + enum_py + enum_cs + enum_sh + enum_ps + enum_go))
fired_blocks=$((n_cf1 + n_cf3 + x_cf1 + x_cf3))
declined_cf1=$((blocks - n_cf1 - x_cf1))
declined_cf3=$((blocks - n_cf3 - x_cf3))

rule_id() {
  printf 'testing/audit/rule-%s' "$1"
}

threshold_of() {
  case "$1:${2:-}" in
    flaky-passes-suite:config-pytest) printf 'threshold: --reruns, --force-reruns or reruns > 0 or not an integer, --fail-on-flaky absent from addopts' ;;
    flaky-passes-suite:config-vitest) printf 'threshold: retry or retry.count under a test key > 0 or an expression; Vitest has no fail-on-flaky option' ;;
    flaky-passes-suite:config-jest) printf 'threshold: jest.retryTimes(n) with n > 0 or an expression; Jest has no fail-on-flaky option' ;;
    zero-assertion:*) printf 'threshold: 0 assertion tokens' ;;
    recomputed-expectation:*) printf 'threshold: >=1 self-identical equality assertion' ;;
    mock-only-oracle:*) printf 'threshold: 100%% of assertions are mock-interaction' ;;
    flaky-passes-suite:*) printf 'threshold: retries > 0 or an expression, failOnFlakyTests absent or literal false' ;;
    only-not-forbidden:*) printf 'threshold: forbidOnly absent or literal false' ;;
    inert-assertion:*) printf 'threshold: >=1 assertion statement that never evaluates' ;;
    constant-restatement:*) printf 'threshold: >=1 constant or local literal compared to a literal, with no call under test' ;;
    source-text-read:*) printf 'threshold: >=1 static-path read of a tracked non-test source file' ;;
    conditional-assertion:*) printf 'threshold: 100%% of assertions inside an if, a catch or a loop over a result, no else and no length check, or a C# return; before every assertion' ;;
    recomputed-derived:*) printf 'threshold: >=1 expected value built from the arguments of the call under test' ;;
    snapshot-only:*) printf 'threshold: 100%% of assertions are snapshot calls' ;;
    weak-oracle:*) printf 'threshold: 100%% of assertions are weak matchers or over-broad exception checks' ;;
    throw-only-oracle:*) printf 'threshold: 100%% of assertions check only that a value the test constructed exists or has its type' ;;
    *) printf 'threshold: unknown rule' ;;
  esac
}

action_of() {
  case "$1:${2:-}" in
    inert-assertion:js)
      printf 'Make the assertion evaluate: await (or return) the async matcher so it settles before the test ends, and call a matcher on every expect(...).'
      ;;
    inert-assertion:cs)
      printf 'Make the assertion evaluate: await the async assertion (await Assert.ThrowsAsync<...>(...)), chain a matcher after .Should() (.Should().Be(...)), and assert a condition the code computes rather than a literal true or a typeof or nameof constant.'
      ;;
    inert-assertion:python)
      printf "Make the assertion evaluate: write assert cond, msg without the tuple's parentheses, and call the mock's assert_* method (m.assert_called_once_with(...)) instead of the plain attribute."
      ;;
    inert-assertion:bash)
      # shellcheck disable=SC2016  # literal remedy text names bats variables
      printf 'Make the assertion evaluate: check what run captured ($status, $output, or assert_success / assert_output), or use run -N / run ! cmd; a ! cmd fails the test only as its last line; in a harness end a [ ] test with || fail.'
      ;;
    inert-assertion:pwsh)
      # shellcheck disable=SC2016  # literal remedy text names a PowerShell variable
      printf 'Make the assertion evaluate: pipe the value to a Should assertion ($x | Should -Be 5); Pester discards the bool a bare comparison returns.'
      ;;
    inert-assertion:go)
      printf 'Make the assertion evaluate: report the mismatch with t.Errorf or t.Fatalf in the branch; an empty branch or t.Log never fails the test.'
      ;;
    constant-restatement:*)
      printf 'Assert the behavior that uses the constant (the input it accepts or rejects) instead of restating its value; a contract constant fixed by a spec records that with a cant-fail-ok: <why> annotation.'
      ;;
    source-text-read:*)
      printf 'Exercise the code (render it, call it, run it) instead of reading its source text; a policy test over many files reads them through a glob or a directory walk.'
      ;;
    conditional-assertion:cs)
      printf 'Make every path assert: assert an expected error with the framework'"'"'s throws or rejects assertion instead of inside a catch, move the assertion out of the if, and assert the length of a result before looping over it, so an empty result fails. Where a return stands in for a skip, skip the test explicitly so the run does not report it as passed: Assert.Skip on xUnit v3, a skip package such as Xunit.SkippableFact on xUnit v2, Assert.Ignore on NUnit, Assert.Inconclusive on MSTest.'
      ;;
    conditional-assertion:*)
      printf 'Make every path assert: assert an expected error with the framework'"'"'s throws or rejects assertion instead of inside a catch, move the assertion out of the if, and assert the length of a result before looping over it, so an empty result fails.'
      ;;
    recomputed-derived:*)
      printf 'State the expected value independently (a literal worked out by hand or taken from the spec) instead of rebuilding it from the same inputs the way the code does; an invariant checked over generated inputs belongs in a property-based test.'
      ;;
    snapshot-only:*)
      printf 'Review the snapshot as code, and beside it assert the one value the test exists for with a literal, so an approved wrong snapshot still fails.'
      ;;
    weak-oracle:*)
      printf 'Assert the value the code should produce (an exact value, or the exception type callers branch on) instead of only that a value exists or that something threw.'
      ;;
    flaky-passes-suite:config-pytest)
      printf 'Add --fail-on-flaky to addopts beside the reruns so a test that passes only on a rerun fails the run (pytest-rerunfailures 15.0 or later), or drop the reruns where the suite is meant to be deterministic. A deliberate flaky tolerance records that with a cant-fail-ok: annotation in the config.'
      ;;
    flaky-passes-suite:config-vitest)
      printf 'Set retry: 0, or remove it, where the suite is meant to be deterministic; Vitest has no switch that fails a run on a retry-earned pass, so a retried test that passes leaves the run green. Where CI keeps retries, run local and agent loops with --retry 0. A deliberate flaky tolerance records that with a cant-fail-ok: annotation in the config.'
      ;;
    flaky-passes-suite:config-jest)
      printf 'Remove the jest.retryTimes call, or pass 0, where the test is meant to be deterministic; Jest has no switch that fails a run on a retry-earned pass, so a retried test that passes leaves the run green. A deliberate flaky tolerance records that with a cant-fail-ok: annotation on the call'"'"'s line or the line above it.'
      ;;
    throw-only-oracle:*)
      printf 'Assert what the constructed value should hold (a property the constructor sets, a result its first call returns) instead of only that it exists. A smoke test kept to prove construction or wiring succeeds records that with a cant-fail-ok: <why> annotation.'
      ;;
    inert-assertion:*) ;;
    zero-assertion:*)
      printf 'Add an assertion on the observable behavior this test exercises.'
      ;;
    recomputed-expectation:*)
      printf 'State the expected value independently (a literal or precomputed constant) instead of recomputing it with the same expression, so the assertion can discriminate. A determinism contract, f(x) == f(x) on purpose, records that with a cant-fail-ok: annotation.'
      ;;
    mock-only-oracle:*)
      printf "Review whether the mock-interaction contract is the intended oracle; if not, assert on a real collaborator's output or state. A deliberate interaction-style test records that with a cant-fail-ok: annotation."
      ;;
    flaky-passes-suite:*)
      printf 'Set failOnFlakyTests: true in the Playwright config so a test that fails and passes on a retry fails the run (config option from Playwright 1.52; the --fail-on-flaky-tests CLI flag covers 1.45 and later), or set retries: 0 where the suite is meant to be deterministic. A deliberate flaky tolerance records that with a cant-fail-ok: annotation.'
      ;;
    only-not-forbidden:*)
      printf 'Set forbidOnly: !!process.env.CI in the Playwright config, the scaffold idiom, so a committed test.only fails CI instead of shrinking the suite to one passing test.'
      ;;
    *) printf 'unknown rule — report this as a detector defect' ;;
  esac
}

confidence_of() {
  case "$1" in
    zero-assertion | recomputed-expectation | inert-assertion) printf 'high' ;;
    *) ;;
  esac
}

tier_of() {
  case "$1" in
    constant-restatement | source-text-read | recomputed-derived | snapshot-only | weak-oracle | throw-only-oracle) printf 'SUGGESTION' ;;
    *) printf 'IMPORTANT' ;;
  esac
}

retry_counts() {
  printf 'pytest configs %d examined of %d enumerated (%d shadowed), vitest configs %d examined of %d enumerated (%d shadowed), jest files naming retryTimes %d examined of %d enumerated, %d unreadable' \
    "$rc_py_exam" "$rc_py_enum" "$rc_py_shadow" "$rc_vt_exam" "$rc_vt_enum" "$rc_vt_shadow" "$rc_js_exam" "${#rc_js_files[@]}" "$rc_unreadable"
}

surfaces_line() {
  printf 'Ran: [testing:audit — %d test file(s) examined (js/ts %d, python %d, csharp %d, bash %d, powershell %d, go %d), %d test block(s) parsed; findings: testing/audit/rule-zero-assertion %d, testing/audit/rule-recomputed-expectation %d, testing/audit/rule-conditional-assertion %d, testing/audit/rule-inert-assertion %d, testing/audit/rule-mock-only-oracle %d; report-only findings (never gate --check): testing/audit/rule-constant-restatement %d, testing/audit/rule-source-text-read %d, testing/audit/rule-recomputed-derived %d, testing/audit/rule-snapshot-only %d, testing/audit/rule-weak-oracle %d, testing/audit/rule-throw-only-oracle %d; declined (examined, rule did not fire): rule-zero-assertion %d, rule-mock-only-oracle %d, rule-recomputed-expectation not tallied (line-scoped rule; v1 does not count candidate assertions); exempted via cant-fail-ok: %d; playwright configs: %d examined of %d enumerated (%d shadowed, %d without a recognizable config object, %d unreadable); config findings: testing/audit/rule-flaky-passes-suite %d, testing/audit/rule-only-not-forbidden %d; config declined (examined, rule did not fire): rule-flaky-passes-suite %d, rule-only-not-forbidden %d; config exempted via cant-fail-ok: rule-flaky-passes-suite %d, rule-only-not-forbidden %d; retry settings: %s; retry-setting findings: testing/audit/rule-flaky-passes-suite %d, declined %d, exempted %d]. Returned no result: [%s].\n' \
    "$examined" "$enum_js" "$enum_py" "$enum_cs" "$enum_sh" "$enum_ps" "$enum_go" "$blocks" \
    "$n_cf1" "$n_cf2" "$n_ca" "$n_ia" "$n_cf3" "$n_cr" "$n_st" "$n_rd" "$n_so" "$n_wo" "$n_to" "$declined_cf1" "$declined_cf3" "$exempted" \
    "$cfg_examined" "$cfg_enum" "$cfg_shadowed" "$cfg_unparsed" "$cfg_unreadable" \
    "$n_cfg1" "$n_cfg2" "$d_cfg1" "$d_cfg2" "$x_cfg1" "$x_cfg2" \
    "$(retry_counts)" "$n_rcfg" "$d_rcfg" "$x_rcfg" \
    "$(if read_gap; then
      printf '%d unreadable test file(s), %d unreadable playwright config(s), %d walk/read error line(s)' "$unreadable" "$cfg_unreadable" "$walk_errors"
    else
      printf 'none — every discovered test file was examined'
    fi)"
}

coverage_block() {
  printf '\nScan coverage (the denominator — what this run actually read):\n'
  printf '  root: %s (resolved from %s)\n' "$ROOT" "$ROOT_SOURCE"
  printf '  test files: %d examined of %d enumerated (js/ts %d, python %d, csharp %d, bash %d, powershell %d, go %d); %d unreadable\n' \
    "$examined" "$enumerated" "$enum_js" "$enum_py" "$enum_cs" "$enum_sh" "$enum_ps" "$enum_go" "$unreadable"
  if [[ -n "$FILE" ]]; then
    if [[ -n "$tc_off_winner" ]]; then
      printf '  adapter: none (%s claims this file and is off in the testing config)\n' "$tc_off_winner"
    else
      printf '  adapter: %s\n' "${file_adapter[$FILE]:-none (no adapter claims this file)}"
    fi
  fi
  printf '  test blocks parsed: %d; blocks that fired a block rule: %d; exempted findings (cant-fail-ok): %d\n' \
    "$blocks" "$fired_blocks" "$exempted"
  if [[ "$cfg_enum" -eq 0 ]]; then
    printf '  playwright configs: 0 enumerated; config rules not applicable\n'
  else
    printf '  playwright configs: %d examined of %d enumerated (%d shadowed, %d without a recognizable config object, %d unreadable)\n' \
      "$cfg_examined" "$cfg_enum" "$cfg_shadowed" "$cfg_unparsed" "$cfg_unreadable"
  fi
  if [[ -n "$SCOPE_LINES" ]]; then
    printf '  retry settings (pytest, vitest, jest): not read in a --lines run\n'
  elif ((rc_py_enum + rc_vt_enum + ${#rc_js_files[@]} == 0)); then
    printf '  retry settings (pytest, vitest, jest): 0 enumerated; not applicable\n'
  else
    printf '  retry settings: %s; findings %d, declined %d, exempted %d\n' "$(retry_counts)" "$n_rcfg" "$d_rcfg" "$x_rcfg"
  fi
  if ((tc_read)); then
    printf '  testing config: %d layer(s); excluded by paths.exclude: %d; included but claimed by no adapter: %d; claimed by a disabled adapter: %d; findings dropped by rules off: %d, kept out of the gate by warn: %d, gated by error: %d\n' \
      "$tc_read" "$tc_excluded" "$tc_unclaimed" "$tc_disabled" "$tc_dropped" "$tc_ungate" "$tc_gate"
    if [[ -z "$FILE" && ${#tc_uncovered[@]} -gt 0 ]]; then
      printf '  test-weaken hook: no shipped hook row matches %s, so the hook skips those files; this audit still scans them\n' \
        "$(printf '%s, ' "${tc_uncovered[@]}" | sed 's/, $//')"
    fi
  fi
  printf '  files whose lexer lost sync (not judged): %d\n' "$lost"
  printf '  walk/read/engine error lines: %d\n' "$walk_errors"
  printf '  never in scope here: skipped/ignored tests, test files of other ecosystems, evals/fixtures corpora, and pruned dependency/build/memory dirs; a skip that vacates a discriminating case in a bash *.test.sh is scripts/check-discriminating-test-skips.sh'"'"'s, not this scan'"'"'s\n'
  if [[ "$examined" -eq 0 ]]; then
    printf '  NOTE: 0 test files examined — this run has no denominator. It is a scan of nothing, not a clean bill.\n'
  fi
}

config_findings_note() {
  if [[ "$cfg_findings" -gt 0 ]]; then
    printf ' (%d config finding(s) were reported; they are not gated or persisted without an examined test file)' "$cfg_findings"
  fi
}

advisory_note() {
  if [[ "$strict" -eq 0 && "$advisory" -gt 0 ]]; then
    local ids
    ids="$(printf '%s\n' "${!a_advisory[@]}" | sort | paste -sd, - | sed 's/,/, /g')"
    printf 'note: %d finding(s) are advisory in --check (use --strict to gate them): mock-only-oracle %d, playwright config rules %d, advisory adapters (%s) %d%s.\n' \
      "$advisory" "$n_cf3" "$((n_cfg1 + n_cfg2))" "$ids" "$n_adv" \
      "$( ((n_rcfg)) && printf ', pytest/vitest/jest retry settings %d' "$n_rcfg")"
  fi
  local pair n=0 list=""
  for pair in "constant-restatement $n_cr" "source-text-read $n_st" \
    "recomputed-derived $n_rd" "snapshot-only $n_so" "weak-oracle $n_wo" "throw-only-oracle $n_to"; do
    [[ "${rule_level[${pair% *}]:-}" != error ]] || continue
    n=$((n + ${pair#* }))
    list+="${list:+, }$pair"
  done
  if [[ "$n" -gt 0 ]]; then
    printf 'note: %d finding(s) are report-only and never gate --check, --strict included: %s.\n' "$n" "$list"
  fi
}

PJ_BASE="${TOP:-$ROOT}"
f_proj=()
f_ci=()
f_kind=()
f_order=()
f_ctx_done=0
wf_loaded=0
wf_files=0
wf_cmds=0
wf_unsure=0
wf_targets=()
declare -A pj_ci=() pj_kind=()

norm_path() {
  local p="${1//\\//}" seg segs out=() IFS=/
  read -r -a segs <<<"$p"
  for seg in ${segs[@]+"${segs[@]}"}; do
    case "$seg" in
      '' | .) ;;
      ..) ((${#out[@]})) && unset 'out[${#out[@]}-1]' ;;
      *) out+=("$seg") ;;
    esac
  done
  NP="${out[*]-}"
}

wf_runs_elsewhere() {
  local body local_uses cmds
  body="$(LC_ALL=C sed -E -e 's/\r$//' -e '/^[[:space:]]*#/d' -e 's/[[:space:]]#.*$//' "$1" 2>/dev/null)"
  local_uses="$(LC_ALL=C grep -E '^[[:space:]]*(-[[:space:]]+)?uses:[[:space:]]*["'\'']?\./' <<<"$body")"
  LC_ALL=C grep -qvE 'uses:[[:space:]]*["'\'']?\./\.github/workflows/|^$' <<<"$local_uses" && return 0
  cmds="$(LC_ALL=C sed -E -e 's/(&&|\|\||;|\|)/\n/g' <<<"$body" |
    LC_ALL=C sed -E 's/^[[:space:]]*((-[[:space:]]+)?run:[[:space:]]*)?["'\'']?//')"
  LC_ALL=C grep -qE '^(\./|\.\\|(bash|sh|pwsh|powershell)([[:space:]]+-[^[:space:]]+)*[[:space:]]+[^-[:space:]]|[^[:space:]]+\.(sh|ps1|cmd|bat)([[:space:]"'\'']|$))' <<<"$cmds"
}

load_workflows() {
  ((wf_loaded)) && return 0
  wf_loaded=1
  local wf seg tok rest found whole
  for wf in "$PJ_BASE"/.github/workflows/*.yml "$PJ_BASE"/.github/workflows/*.yaml; do
    [[ -f "$wf" ]] || continue
    wf_files=$((wf_files + 1))
    if [[ ! -r "$wf" ]] || ! LC_ALL=C grep -q '^jobs:' "$wf" 2>/dev/null || LC_ALL=C grep -q $'^[ ]*\t' "$wf" 2>/dev/null; then
      wf_unsure=1
      continue
    fi
    whole=0
    if LC_ALL=C grep -q 'working-directory:' "$wf" 2>/dev/null; then whole=1; fi
    if wf_runs_elsewhere "$wf"; then wf_unsure=1; fi
    while IFS= read -r seg; do
      wf_cmds=$((wf_cmds + 1))
      found=0
      [[ "$seg" == *\\ ]] && wf_unsure=1
      rest="$(LC_ALL=C sed -E 's/^.*dotnet[[:space:]]+(test|build)//' <<<"$seg")"
      for tok in $rest; do
        tok="${tok//[\"\']/}"
        case "$tok" in
          '' | -*) continue ;;
          *'$'* | *'{{'* | *'*'* | *'%'* | *.slnf)
            wf_unsure=1
            found=1
            ;;
          *.sln | *.slnx | *.csproj)
            norm_path "$tok"
            wf_targets+=("file|$NP")
            found=1
            ;;
          *)
            if [[ -d "$PJ_BASE/$tok" ]]; then
              norm_path "$tok"
              wf_targets+=("dir|$NP")
              found=1
            fi
            ;;
        esac
      done
      if ((! found)); then wf_targets+=("dir|"); fi
      if ((whole)); then wf_unsure=1; fi
    done < <(LC_ALL=C sed -E -e 's/\r$//' -e '/^[[:space:]]*#/d' -e 's/[[:space:]]#.*$//' -e 's/(&&|\|\||;|\|)/\n/g' "$wf" |
      LC_ALL=C grep -E '(^|[^[:alnum:]_.-])dotnet[[:space:]]+(test|build)([[:space:]]|$)' |
      LC_ALL=C grep -vE '^[[:space:]]*(-[[:space:]]+)?(name|if|id|uses|description):')
  done
}

sln_has() {
  local f="$1" proj="$2" d="" m pat='"[^"]+\.csproj"'
  if [[ "$f" == */* ]]; then d="${f%/*}"; fi
  if [[ "$f" == *.slnx ]]; then pat='Path="[^"]+\.csproj"'; fi
  while IFS= read -r m; do
    m="${m#Path=}"
    m="${m//\"/}"
    norm_path "${d:+$d/}$m"
    [[ "$NP" == "$proj" ]] && return 0
  done < <(LC_ALL=C grep -oiE "$pat" "$PJ_BASE/$f" 2>/dev/null | tr -d '\r')
  return 1
}

ci_of() {
  local proj="$1" t kind path f any
  load_workflows
  CI_R=yes
  if ((wf_files == 0)); then
    CI_R=unknown
    return 0
  fi
  for t in ${wf_targets[@]+"${wf_targets[@]}"}; do
    kind="${t%%|*}" path="${t#*|}"
    if [[ "$kind" == file ]]; then
      case "$path" in
        *.csproj) [[ "$path" == "$proj" ]] && return 0 ;;
        *) sln_has "$path" "$proj" && return 0 ;;
      esac
      continue
    fi
    any=0
    for f in "$PJ_BASE${path:+/$path}"/*.sln "$PJ_BASE${path:+/$path}"/*.slnx; do
      [[ -f "$f" ]] || continue
      any=1
      sln_has "${f#"$PJ_BASE/"}" "$proj" && return 0
    done
    if ((! any)); then
      for f in "$PJ_BASE${path:+/$path}"/*.csproj; do
        [[ -f "$f" && "${f#"$PJ_BASE/"}" == "$proj" ]] && return 0
      done
    fi
  done
  if ((wf_unsure)); then
    CI_R=unknown
  elif ((wf_cmds > 0)); then
    CI_R=no
  else
    CI_R=unknown
  fi
}

kind_of_project() {
  local proj="$1" i toks tk ks=() k pf="$PJ_BASE/$1"
  for i in ${tc_pk_re[@]+"${!tc_pk_re[@]}"}; do
    if [[ "$proj" =~ ${tc_pk_re[$i]} ]]; then
      KIND_R="${tc_pk_kind[$i]}"
      return 0
    fi
  done
  toks=" $(sed -E 's/([a-z0-9])([A-Z])/\1.\2/g' <<<"${proj%.csproj}" | tr '[:upper:]' '[:lower:]' | tr -c 'a-z0-9\n' ' ') "
  for tk in unit=unit integration=integration smoke=live functional=functional \
    architecture=architecture provisioning=operational; do
    [[ "$toks" == *" ${tk%=*} "* ]] && ks+=("${tk#*=}")
  done
  if [[ -r "$pf" ]]; then
    if LC_ALL=C grep -qiE 'PackageReference[^>]*Include="(Reqnroll|Microsoft\.Playwright)' "$pf"; then ks+=(functional); fi
    if LC_ALL=C grep -qiE 'PackageReference[^>]*Include="ArchUnitNET' "$pf"; then ks+=(architecture); fi
    if LC_ALL=C grep -qiE 'PackageReference[^>]*Include="Testcontainers' "$pf"; then ks+=(integration); fi
  fi
  KIND_R=unknown
  ((${#ks[@]})) || return 0
  for k in operational live; do
    for i in "${ks[@]}"; do
      if [[ "$i" == "$k" ]]; then
        KIND_R="$k"
        return 0
      fi
    done
  done
  for i in "${ks[@]}"; do
    [[ "$i" == "${ks[0]}" ]] || return 0
  done
  KIND_R="${ks[0]}"
}

resolve_contexts() {
  ((f_ctx_done)) && return 0
  f_ctx_done=1
  local i file d f proj first=() rest=()
  for i in ${f_rule[@]+"${!f_rule[@]}"}; do
    proj=""
    if [[ "${f_lang[$i]}" == cs ]]; then
      file="${f_loc[$i]%:*}"
      d=""
      if [[ "$file" == */* ]]; then d="${file%/*}"; fi
      while :; do
        for f in "$PJ_BASE${d:+/$d}"/*.csproj; do
          if [[ -f "$f" ]]; then
            proj="${f#"$PJ_BASE/"}"
            break
          fi
        done
        [[ -z "$proj" && -n "$d" ]] || break
        if [[ "$d" == */* ]]; then d="${d%/*}"; else d=""; fi
      done
    fi
    if [[ -z "$proj" ]]; then
      f_proj[i]=unknown
      f_ci[i]=unknown
      f_kind[i]=unknown
    else
      if [[ -z "${pj_ci[$proj]:-}" ]]; then
        ci_of "$proj"
        pj_ci[$proj]="$CI_R"
        kind_of_project "$proj"
        pj_kind[$proj]="$KIND_R"
      fi
      f_proj[i]="$proj"
      f_ci[i]="${pj_ci[$proj]}"
      f_kind[i]="${pj_kind[$proj]}"
    fi
    if [[ "${f_ci[$i]}" == yes && "${f_kind[$i]}" == unit ]]; then first+=("$i"); else rest+=("$i"); fi
  done
  f_order=(${first[@]+"${first[@]}"} ${rest[@]+"${rest[@]}"})
}

ctx_text() {
  local i="$1"
  printf '[project: %s; ci: %s; kind: %s]' "${f_proj[$i]}" "${f_ci[$i]}" "${f_kind[$i]}"
  case "${f_kind[$i]}" in
    operational | live) printf ' WARNING: kind %s touches live or shared environments, do not run these tests' "${f_kind[$i]}" ;;
    *) ;;
  esac
}

esc_cell() {
  printf '%s' "${1//|/\\|}"
}

yaml_scalar() {
  local s="$1" needs_quote=0
  case "${s:0:1}" in
    '-' | '?' | ':' | ',' | '[' | ']' | '{' | '}' | '#' | '&' | '*' | '!' | '|' | '>' | '%' | '@' | '`' | '"' | "'")
      needs_quote=1
      ;;
    *) ;;
  esac
  case "$s" in
    *': '* | *' #'*) needs_quote=1 ;;
    *) ;;
  esac
  if [[ -z "$s" || "$s" == *[$' \t'] ]]; then needs_quote=1; fi
  case "$s" in
    true | True | TRUE | false | False | FALSE | yes | Yes | YES | no | No | NO | \
      on | On | ON | off | Off | OFF | null | Null | NULL | '~')
      needs_quote=1
      ;;
    *) ;;
  esac
  if [[ "$s" =~ ^[+-]?[0-9]+$ || "$s" =~ ^[+-]?[0-9]*\.[0-9]+([eE][+-]?[0-9]+)?$ ||
    "$s" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2} || "$s" =~ ^0[xXoObB][0-9a-fA-F_]+$ ]]; then
    needs_quote=1
  fi
  if ((needs_quote)); then
    s="${s//\\/\\\\}"
    s="${s//\"/\\\"}"
    printf '"%s"' "$s"
  else
    printf '%s' "$s"
  fi
}

emit_findings_file() {
  local branch ts i rank conf
  branch="$(git -C "$ROOT" branch --show-current 2>/dev/null)"
  branch="${branch//$'\r'/}"
  if [[ -z "$branch" ]]; then
    printf 'ERROR: --findings needs a checked-out branch at the scan root (the consumer matches files by exact branch): %s\n' "$ROOT" >&2
    exit 2
  fi
  if [[ "$examined" -eq 0 ]]; then
    printf 'ERROR: --findings refused — 0 test files were examined, so there is no coverage to persist and a findings file would assert a scan that never ran.%s\n' "$(config_findings_note)" >&2
    exit 2
  fi
  if [[ "$blocks" -eq 0 && "$walk_errors" -gt 0 ]]; then
    printf 'ERROR: --findings refused — 0 test blocks were parsed and %d error line(s) occurred; the scan did not actually read its inputs.\n' "$walk_errors" >&2
    exit 2
  fi
  ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  printf -- '---\ntype: review-findings\ndate: %s\nbranch: %s\n---\n\n## Findings\n\n' "$ts" "$(yaml_scalar "$branch")"
  printf '| Rank | Tier | Confidence | Location | Surface(s) | Finding | Action |\n'
  printf '|------|------|------------|----------|------------|---------|--------|\n'
  resolve_contexts
  rank=0
  for i in ${f_order[@]+"${f_order[@]}"}; do
    rank=$((rank + 1))
    conf="$(confidence_of "${f_rule[$i]}")"
    printf '| %d | %s | %s | %s | testing:audit | %s: %s (%s) %s | %s |\n' \
      "$rank" "$(tier_of "${f_rule[$i]}")" "$conf" "${f_loc[$i]}" \
      "$(rule_id "${f_rule[$i]}")" "$(esc_cell "${f_detail[$i]}")" "$(threshold_of "${f_rule[$i]}" "${f_lang[$i]}")" \
      "$(esc_cell "$(ctx_text "$i")")" \
      "$(esc_cell "$(action_of "${f_rule[$i]}" "${f_lang[$i]}")")"
  done
  printf '\n## Surfaces\n\n'
  surfaces_line
}

print_findings_lines() {
  local i a
  resolve_contexts
  if ((brief)); then
    local -A seen=()
    for i in ${f_order[@]+"${f_order[@]}"}; do
      printf 'finding [rule-%s] %s: %s%s\n' "${f_rule[$i]}" "${f_loc[$i]}" "${f_detail[$i]}" \
        "$([[ "${f_proj[$i]}" == unknown ]] || printf ' %s' "$(ctx_text "$i")")"
    done
    for i in ${f_order[@]+"${f_order[@]}"}; do
      a="$(action_of "${f_rule[$i]}" "${f_lang[$i]}")"
      [[ -n "$a" && -z "${seen["${f_rule[$i]}|$a"]:-}" ]] || continue
      seen["${f_rule[$i]}|$a"]=1
      printf 'action [rule-%s] %s\n' "${f_rule[$i]}" "$a"
    done
    return 0
  fi
  for i in ${f_order[@]+"${f_order[@]}"}; do
    printf 'finding [%s] %s: %s (%s) %s. Action: %s\n' \
      "$(rule_id "${f_rule[$i]}")" "${f_loc[$i]}" "${f_detail[$i]}" \
      "$(threshold_of "${f_rule[$i]}" "${f_lang[$i]}")" "$(ctx_text "$i")" "$(action_of "${f_rule[$i]}" "${f_lang[$i]}")"
  done
}

emit_json() {
  local rows="$SCRATCH/json-findings.tsv" i loc path line rid tier act
  resolve_contexts
  {
    for i in ${f_order[@]+"${f_order[@]}"}; do
      loc="${f_loc[$i]}"
      path="${loc%:*}"
      line="${loc##*:}"
      rid="$(rule_id "${f_rule[$i]}")"
      tier="$(tier_of "${f_rule[$i]}")"
      act="$(action_of "${f_rule[$i]}" "${f_lang[$i]}")"
      printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "${f_sev[$i]}" "$rid" "${f_rule[$i]}" "$path" "$line" "${f_detail[$i]}" "$tier" "$act"
    done
  } >"$rows"
  awk -F '\t' \
    -v root="$ROOT" -v examined="$examined" -v enumerated="$enumerated" \
    -v blocks="$blocks" -v exempted="$exempted" -v unreadable="$unreadable" \
    -v walk_errors="$walk_errors" '
    function jstr(s,    out, i, n, c, code) {
      out = "\""
      n = length(s)
      for (i = 1; i <= n; i++) {
        c = substr(s, i, 1)
        if (c == "\\") out = out "\\\\"
        else if (c == "\"") out = out "\\\""
        else if (c == "\n") out = out "\\n"
        else if (c == "\r") out = out "\\r"
        else if (c == "\t") out = out "\\t"
        else {
          code = ord[c]
          if (code != "" && code < 32) out = out sprintf("\\u%04x", code)
          else out = out c
        }
      }
      return out "\""
    }
    BEGIN {
      for (i = 1; i < 32; i++) ord[sprintf("%c", i)] = i
      nf = 0; nr = 0
      c_gate = 0; c_adv = 0; c_ro = 0
    }
    {
      if ($2 == "") next
      nf++
      f_s[nf] = $1; f_r[nf] = $2; f_sl[nf] = $3; f_p[nf] = $4
      f_ln[nf] = $5 + 0; f_m[nf] = $6; f_t[nf] = $7; f_a[nf] = $8
      if ($1 == "gating") c_gate++
      else if ($1 == "advisory") c_adv++
      else c_ro++
      rk = $2 SUBSEP $1
      if (!(rk in r_idx)) {
        r_idx[rk] = ++nr
        r_id[nr] = $2; r_slug[nr] = $3; r_sev[nr] = $1; r_tier[nr] = $7; r_cnt[nr] = 0
      }
      r_cnt[r_idx[rk]]++
    }
    END {
      printf "{\"root\":%s,\"counts\":{\"gating\":%d,\"advisory\":%d,\"report-only\":%d,\"total\":%d},\"rules\":[",
        jstr(root), c_gate, c_adv, c_ro, nf
      for (i = 1; i <= nr; i++) {
        if (i > 1) printf ","
        printf "{\"rule\":%s,\"slug\":%s,\"severity\":%s,\"tier\":%s,\"count\":%d}",
          jstr(r_id[i]), jstr(r_slug[i]), jstr(r_sev[i]), jstr(r_tier[i]), r_cnt[i]
      }
      printf "],\"findings\":["
      for (i = 1; i <= nf; i++) {
        if (i > 1) printf ","
        printf "{\"severity\":%s,\"rule\":%s,\"slug\":%s,\"path\":%s,\"line\":%d,\"message\":%s,\"tier\":%s,\"action\":%s}",
          jstr(f_s[i]), jstr(f_r[i]), jstr(f_sl[i]), jstr(f_p[i]),
          f_ln[i], jstr(f_m[i]), jstr(f_t[i]), jstr(f_a[i])
      }
      printf "],\"coverage\":{\"examined\":%d,\"enumerated\":%d,\"blocks\":%d,\"exempted\":%d,\"unreadable\":%d,\"walk_errors\":%d}}\n",
        examined + 0, enumerated + 0, blocks + 0, exempted + 0, unreadable + 0, walk_errors + 0
    }
  ' "$rows"
}

case "$mode" in
  count)
    printf '%d\n' "$total"
    coverage_block >&2
    if read_gap; then exit 2; fi
    exit 0
    ;;
  findings)
    emit_findings_file
    coverage_block >&2
    if read_gap; then exit 2; fi
    exit 0
    ;;
  check)
    if ((json_out)); then
      emit_json
      if [[ "$examined" -eq 0 ]]; then exit 2; fi
      if [[ "$gating" -gt 0 ]]; then exit 1; fi
      if read_gap; then exit 2; fi
      exit 0
    fi
    if [[ "$total" -gt 0 ]]; then
      print_findings_lines
      advisory_note
    fi
    coverage_block
    if [[ "$examined" -eq 0 ]]; then
      printf '\nFAIL (closed): 0 test files were examined — a scan of nothing is not a clean gate. A wrong or empty scan root and a healthy suite must not share an exit code; point the gate at a tree that contains test files.%s\n' "$(config_findings_note)"
      exit 2
    fi
    if [[ "$gating" -gt 0 ]]; then
      printf '\nFAIL: %d gating finding(s).\n' "$gating"
      exit 1
    fi
    if read_gap; then
      printf '\nFAIL (closed): 0 gating findings, but %d unreadable test file(s), %d unreadable playwright config(s), and %d walk/read/engine error line(s) — an input the scan could not fully read is never a clean one.\n' \
        "$unreadable" "$cfg_unreadable" "$walk_errors"
      exit 2
    fi
    printf '\nPASS: no gating findings; %d test file(s) fully read.\n' "$examined"
    exit 0
    ;;
  report)
    if ((json_out)); then
      emit_json
      if read_gap; then exit 2; fi
      exit 0
    fi
    if [[ "$total" -eq 0 ]]; then
      if [[ "$examined" -eq 0 ]]; then
        echo "NOTHING TO AUDIT: 0 test files were examined under this root. That is a scan of nothing, not a clean bill — see the coverage block."
      else
        echo "No can't-fail tests found."
      fi
    else
      print_findings_lines
    fi
    [[ ${#blk_lines[@]} -eq 0 ]] || printf '%s\n' "${blk_lines[@]}"
    coverage_block
    if read_gap; then exit 2; fi
    exit 0
    ;;
  *)
    printf 'ERROR: unhandled mode %s\n' "$mode" >&2
    exit 2
    ;;
esac
