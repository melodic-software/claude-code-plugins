#!/usr/bin/env bash
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/opt-value.sh
source "$SCRIPT_DIR/lib/opt-value.sh"
# shellcheck source=lib/cascade-read.sh
source "$SCRIPT_DIR/lib/cascade-read.sh"
# shellcheck source=lib/config-layers.sh
source "$SCRIPT_DIR/lib/config-layers.sh"
# shellcheck source=lib/resolve-targets.sh
source "$SCRIPT_DIR/lib/resolve-targets.sh"

export LC_ALL=C

EM_DASH=$'\xe2\x80\x94'
EMOJI_ERE=$'(\xf0\x9f|\xe2[\x98-\x9e\xac\xad])'
CURLY_ERE=$'(\xe2\x80[\x98\x99\x9c\x9d\x8b]|\xc2\xa0)'

DEFAULT_VOCAB="delve tapestry testament pivotal crucial underscores boasts intricate intricacies meticulous meticulously garner bolstered fostering showcasing vibrant nestled groundbreaking renowned interplay enduring utilize leverage facilitate pre-existing"

MODEL_PHRASES=("the part most people skip" "(the|my) honest take" "that.s the unlock")

PATTERN_RULES=(
  "rule-em-dash|zero-tolerance|0|0|typography|${EM_DASH}"
  "rule-emoji-formatting|formatting emoji|0|0|typography|^[ ]?[ ]?[ ]?(>[ ]?)*(#+[[:space:]]+|[-*+][[:space:]]+)?${EMOJI_ERE}"
  "rule-curly-artifacts|unicode artifact|0|0|typography|${CURLY_ERE}"
  "rule-significance-inflation|phrase match|1|1|wording|(stands as a testament|testament to|pivotal (moment|role)|underscores (its|the) (importance|significance)|reflects broader|enduring legacy|marks a (significant )?shift|evolving landscape|indelible mark|deeply rooted|setting the stage for|rich tapestry|key turning point|(crucial|vital) role)"
  "rule-negative-parallelism|construction match|1|0|wording|(not (just|only|simply|merely) [^.]{0,80}but|not (just|only|simply|merely) [^.;]{0,80}[,;] it's|isn.t [^.;]{0,60}[;,] it's)"
  "rule-challenges-conclusion|formula match|1|0|wording|(despite [^.]{0,80}(challenge|hurdle)|challenges (remain|ahead|persist)|faces (several|numerous|significant|ongoing) challenges)"
  "rule-knowledge-cutoff-disclaimer|assistant-frame residue|1|1|wording|(knowledge cutoff|as of my last (knowledge )?(update|training)|up to my last training( update)?|i cannot browse|i do not have access to real|as an ai( language)? model|while specific details are (limited|scarce)|not widely (available|documented|disclosed)|(in|from) the (provided|available) (sources|search results)|based on (the )?available information)"
  "rule-llm-citation-artifacts|citation residue|0|0|typography|(oaicite|\[cite:|grok_card|attached_file|contentReference|filecite)"
  "rule-utm-params|tracking parameter|0|0|typography|utm_[a-z]+="
  "rule-chatbot-artifacts|chat-turn residue|1|1|wording|(i hope this helps|let me know if you|feel free to (ask|reach out)|i.d be happy to|happy to help|great question|you.re absolutely right|found the smoking gun)"
  "rule-filler-phrases|filler phrase|1|1|wording|(in order to|due to the fact that|it( is|.s) (important to note|worth noting)|it should be noted)"
  "rule-stacked-hedging|stacked hedge|1|1|wording|((could|may|might) potentially|(could|might) possibly)"
  "rule-model-era-phrases|phrase match|1|1|wording|__PHRASES__"
  "rule-title-case|title-case heading|0|0|heading|^[0-9]"
)
DENSITY_MIN_HITS=3
DENSITY_RULES=(
  "rule-ai-vocabulary|ai_vocabulary|3.0|__VOCAB__"
  "rule-copulative-avoidance|copulative_avoidance|4.0|(serves as|stands as|functions as|operates as|acts as a|represents a|marks a|boasts|features a|offers a|maintains a|refers to)"
)

PATHS_FILE=""
TARGETS=()
OFFSET=0
LIMIT=0
SHOW_CONFIG=0
LIST_TARGETS=0
REPO_ARG=""
JSON=0
HANDOFF_SCRIPT="skills/audit/scripts/detect.sh"

usage() {
  cat <<'EOF'
detect.sh: emit AI-slop findings for /ai-slop:audit.

Usage:
  detect.sh [file.md ...]
  detect.sh --paths-file <file>
  detect.sh --offset N --limit N   # chunk the sorted target list
  detect.sh --list-targets [...]   # print <key><TAB><path> per file a scan would read, then exit
  detect.sh --show-config          # print effective config per layer, then exit
  detect.sh --help
  Read-only flags (docs/contracts/candidate-handoff/README.md), combinable with a scan:
  --repo <dir>   read root: scan its tracked markdown; relative targets resolve against it
  --json         print one candidate-handoff/v1 envelope instead of the text rows
  --unattended   strictly read-only, never prompts (git optional locks and prompts off)

With no paths, scans the repository's tracked files whose extension the
prose_extensions config key lists (default md: git ls-files '*.md'). A directory
target inside a repository expands by the same list, one outside it to *.md only;
a file named as a target is always scanned. A path that is or passes
through a symlink inside a repository is read only when it resolves to a file
that repository tracks; any other is skipped and named on stderr.
A --paths-file with no non-blank line scans nothing; it also reads --list-targets output.
--list-targets ignores --offset/--limit; --show-config wins over it.
Exit: 0 on audit; 2 on unknown arguments, unreadable --paths-file, or failed
prose extraction. With --json, a missing git, a read root outside git, a skipped
symlinked path, and failed extraction are gaps[] entries in an envelope that
exits 0; --repo naming no directory and --json with --show-config or
--list-targets exit 2.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --paths-file)
      require_opt_value "detect.sh" "$@"
      PATHS_FILE="$2"
      shift 2
      ;;
    --offset)
      require_opt_value "detect.sh" "$@"
      OFFSET="$2"
      shift 2
      ;;
    --limit)
      require_opt_value "detect.sh" "$@"
      LIMIT="$2"
      shift 2
      ;;
    --show-config)
      SHOW_CONFIG=1
      shift
      ;;
    --list-targets)
      LIST_TARGETS=1
      shift
      ;;
    --repo)
      require_opt_value "detect.sh" "$@"
      REPO_ARG="$2"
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
    --help | -h)
      usage
      exit 0
      ;;
    -*)
      echo "detect.sh: unknown option: $1" >&2
      exit 2
      ;;
    *)
      TARGETS+=("$1")
      shift
      ;;
  esac
done

if [[ "$JSON" -eq 1 && ("$SHOW_CONFIG" -eq 1 || "$LIST_TARGETS" -eq 1) ]]; then
  echo "detect.sh: --json prints a scan's envelope; it does not combine with --show-config or --list-targets" >&2
  exit 2
fi

now_ms() {
  local ms
  ms="$(date +%s%3N 2>/dev/null)"
  if [[ "$ms" =~ ^[0-9]+$ ]]; then
    printf '%s' "$ms"
  else
    printf '%s000' "$(date +%s)"
  fi
}
START_MS="$(now_ms)"

json_escape() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\t'/\\t}"
  s="${s//$'\n'/\\n}"
  s="${s//$'\r'/\\r}"
  s="${s//[$'\001'-$'\037']/}"
  printf '%s' "$s"
}

repo_identity() {
  local url
  url="$(git -c core.fsmonitor= -C "$1" remote get-url origin 2>/dev/null | tr -d '\r')"
  url="${url%.git}"
  if [[ "$url" =~ ^(https?|ssh)://[^/]+/(.+)$ ]]; then
    printf '%s' "${BASH_REMATCH[2]}"
  elif [[ "$url" =~ ^[^@/]+@[^:]+:(.+)$ ]]; then
    printf '%s' "${BASH_REMATCH[1]}"
  elif [[ -n "$url" ]]; then
    printf '%s' "$url"
  else
    (cd "$1" 2>/dev/null && pwd -P) || printf '%s' "$1"
  fi
}

print_envelope() {
  local e=$(($(now_ms) - START_MS))
  ((e >= 0)) || e=0
  printf '{"schema_version":"candidate-handoff/v1","producer":{"plugin":"ai-slop","skill":"audit","script":"%s"},"repo":"%s","status":"%s","elapsed_ms":%s,"candidates":[%s],"gaps":[%s]}\n' \
    "$HANDOFF_SCRIPT" "$(json_escape "$(repo_identity "$REPO_ROOT")")" "$1" "$e" "$2" "$3" |
    if command -v iconv >/dev/null 2>&1; then iconv -f UTF-8 -t UTF-8 -c; else cat; fi
}

gap_json() {
  printf '{"code":"%s","surface":"%s","detail":"%s"}' "$1" "$(json_escape "$2")" "$(json_escape "$3")"
}

scan_fails() {
  if [[ "$JSON" -eq 1 ]]; then
    echo "detect.sh: $3" >&2
    print_envelope gap "" "$(gap_json "$1" "$2" "$3")"
    exit 0
  fi
  echo "detect.sh: $3" >&2
  exit 2
}

if [[ -n "$REPO_ARG" ]]; then
  if [[ ! -d "$REPO_ARG" ]]; then
    echo "detect.sh: --repo is not a directory: $REPO_ARG" >&2
    exit 2
  fi
  [[ -n "$PATHS_FILE" && "$PATHS_FILE" != /* ]] && PATHS_FILE="$PWD/$PATHS_FILE"
  if ! REPO_ROOT="$(cd "$REPO_ARG" && pwd -P)" || ! cd "$REPO_ROOT"; then
    echo "detect.sh: --repo cannot be entered: $REPO_ARG" >&2
    exit 2
  fi
else
  REPO_ROOT="${CLAUDE_PROJECT_DIR:-}"
  if [[ -z "$REPO_ROOT" ]]; then
    REPO_ROOT="$(git -c core.fsmonitor= -c core.hooksPath=/dev/null rev-parse --show-toplevel 2>/dev/null || pwd)"
  fi
fi

if [[ "$JSON" -eq 1 && -z "$PATHS_FILE" && "${#TARGETS[@]}" -eq 0 ]]; then
  command -v git >/dev/null 2>&1 ||
    scan_fails tool-missing git "git is not on PATH, so the tracked markdown under $REPO_ROOT cannot be listed"
  [[ "$(git -c core.fsmonitor= -c core.hooksPath=/dev/null -C "$REPO_ROOT" rev-parse --is-inside-work-tree 2>/dev/null)" == true ]] ||
    scan_fails not-a-repository git "$REPO_ROOT is not inside a git work tree, so no tracked markdown can be listed"
fi

resolve_config_layers "$REPO_ROOT"

VOCAB="$DEFAULT_VOCAB"
PHRASE_ADD=()
PHRASE_REMOVE=()
PHRASE_ADD_LAYER=""
PHRASE_REMOVE_LAYER=""
PROSE_EXTENSIONS_LAYER=""
DEFAULT_EXCLUDED_GLOBS=("**/evals/**" "**/fixtures/**")
EXCLUDED_GLOBS=("${DEFAULT_EXCLUDED_GLOBS[@]}")
EXCLUDED_PATHS_LAYER=""
EM_DASH_ALLOWED_GLOBS=()
DISABLED_RULES=""
declare -A RULE_ALLOWED_GLOBS

threshold_for() {
  local key="$1" default="$2" v
  cascade::scalar v ".thresholds.${key}" ${CFG_LAYERS[@]+"${CFG_LAYERS[@]}"}
  v="${v:-$default}"
  if [[ ! "$v" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
    v="$default"
  fi
  printf '%s' "$v"
}

if [[ "${#CFG_LAYERS[@]}" -gt 0 ]]; then
  cascade::list EXCLUDED_GLOBS excluded_paths "${CFG_LAYERS[@]}"
  EXCLUDED_PATHS_LAYER="$cascade_list_layer"
  cascade::list EM_DASH_ALLOWED_GLOBS em_dash_allowed_paths "${CFG_LAYERS[@]}"
  _disabled=()
  cascade::list _disabled disabled_rules "${CFG_LAYERS[@]}"
  DISABLED_RULES="${_disabled[*]-}"
  cascade::slug_map RULE_ALLOWED_GLOBS rule_allowed_paths "${CFG_LAYERS[@]}"
  _add=()
  _remove=()
  cascade::list _add vocab_add "${CFG_LAYERS[@]}"
  cascade::list _remove vocab_remove "${CFG_LAYERS[@]}"
  add="${_add[*]-}"
  remove="${_remove[*]-}"
  [[ -n "${add// /}" ]] && VOCAB="$VOCAB $add"
  if [[ -n "${remove// /}" ]]; then
    filtered=""
    for w in $VOCAB; do
      case " $remove " in
        *" $w "*) ;;
        *) filtered="$filtered $w" ;;
      esac
    done
    VOCAB="${filtered# }"
  fi
  cascade::list PHRASE_ADD phrase_add "${CFG_LAYERS[@]}"
  PHRASE_ADD_LAYER="$cascade_list_layer"
  cascade::list PHRASE_REMOVE phrase_remove "${CFG_LAYERS[@]}"
  PHRASE_REMOVE_LAYER="$cascade_list_layer"
  _exts=()
  _bare_exts=()
  cascade::list _exts prose_extensions "${CFG_LAYERS[@]}"
  for _ext in ${_exts[@]+"${_exts[@]}"}; do
    if [[ "$_ext" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]]; then
      _bare_exts+=("$_ext")
    else
      echo "Note: prose_extensions entry is not a bare extension, skipped: '$_ext' ($cascade_list_layer)" >&2
    fi
  done
  if [[ "${#_bare_exts[@]}" -gt 0 ]]; then
    PROSE_EXTENSIONS=("${_bare_exts[@]}")
    PROSE_EXTENSIONS_LAYER="$cascade_list_layer"
  fi
fi

VOCAB_ERE="($(printf '%s' "$VOCAB" | tr ' ' '|'))"

phrase_fragment_ok() {
  grep -E -- "($1)" /dev/null >/dev/null 2>&1
  [[ $? -ne 2 ]]
}
EFFECTIVE_PHRASES=()
for frag in "${MODEL_PHRASES[@]}"; do
  for r in ${PHRASE_REMOVE[@]+"${PHRASE_REMOVE[@]}"}; do
    [[ "$frag" == "$r" ]] && continue 2
  done
  EFFECTIVE_PHRASES+=("$frag")
done
for frag in ${PHRASE_ADD[@]+"${PHRASE_ADD[@]}"}; do
  [[ -z "${frag//[[:space:]]/}" ]] && continue
  if ! phrase_fragment_ok "$frag"; then
    echo "Note: phrase_add fragment is not a valid ERE, skipped: '$frag' (${PHRASE_ADD_LAYER})" >&2
    continue
  fi
  EFFECTIVE_PHRASES+=("$frag")
done
PHRASES_ERE=""
if [[ "${#EFFECTIVE_PHRASES[@]}" -gt 0 ]]; then
  PHRASES_ERE="($(
    IFS='|'
    printf '%s' "${EFFECTIVE_PHRASES[*]}"
  ))"
fi

if [[ "${#EM_DASH_ALLOWED_GLOBS[@]}" -gt 0 ]]; then
  RULE_ALLOWED_GLOBS["rule-em-dash"]="${RULE_ALLOWED_GLOBS["rule-em-dash"]:-} ${EM_DASH_ALLOWED_GLOBS[*]}"
fi

if [[ "$SHOW_CONFIG" -eq 1 ]]; then
  echo "Config layers (later refines earlier):"
  if [[ "${#CFG_LAYERS[@]}" -eq 0 ]]; then
    echo "  (none; bundled defaults)"
  else
    for layer in "${CFG_LAYERS[@]}"; do echo "  $layer"; done
  fi
  for entry in "${DENSITY_RULES[@]}"; do
    IFS='|' read -r slug key default _ <<<"$entry"
    _val=""
    cascade::scalar _val ".thresholds.${key}" ${CFG_LAYERS[@]+"${CFG_LAYERS[@]}"}
    echo "Effective: threshold_${key}=${_val:-$default} (rule $slug) [layer: ${cascade_scalar_layer:-default}]"
  done
  _scratch=()
  cascade::list _scratch vocab_add ${CFG_LAYERS[@]+"${CFG_LAYERS[@]}"}
  _vocab_add_layer="$cascade_list_layer"
  cascade::list _scratch vocab_remove ${CFG_LAYERS[@]+"${CFG_LAYERS[@]}"}
  _vocab_remove_layer="$cascade_list_layer"
  echo "Effective: vocab=$VOCAB [layer: add ${_vocab_add_layer:-default}, remove ${_vocab_remove_layer:-default}]"
  echo "Effective: model_phrases=${PHRASES_ERE:-"(empty roster; rule inert)"} [layer: add ${PHRASE_ADD_LAYER:-default}, remove ${PHRASE_REMOVE_LAYER:-default}]"
  echo "Effective: excluded_paths=${EXCLUDED_GLOBS[*]:-} [layer: ${EXCLUDED_PATHS_LAYER:-default}]"
  echo "Effective: prose_extensions=${PROSE_EXTENSIONS[*]} [layer: ${PROSE_EXTENSIONS_LAYER:-default}]"
  cascade::list _scratch em_dash_allowed_paths ${CFG_LAYERS[@]+"${CFG_LAYERS[@]}"}
  _em_dash_layer="${cascade_list_layer:-default}"
  echo "Effective: em_dash_allowed_paths=${EM_DASH_ALLOWED_GLOBS[*]:-} [layer: $_em_dash_layer]"
  declare -A _slug_scratch=()
  cascade::slug_map _slug_scratch rule_allowed_paths ${CFG_LAYERS[@]+"${CFG_LAYERS[@]}"}
  for slug in "${!RULE_ALLOWED_GLOBS[@]}"; do
    _slug_layer="${cascade_slug_layer[$slug]:-}"
    if [[ "$slug" == rule-em-dash ]]; then
      _slug_layer="${_slug_layer:+$_slug_layer, }$_em_dash_layer"
      _slug_layer="${_slug_layer%, default}"
    fi
    echo "Effective: rule_allowed_paths[$slug]=${RULE_ALLOWED_GLOBS[$slug]# } [layer: ${_slug_layer:-default}]"
  done
  cascade::list _scratch disabled_rules ${CFG_LAYERS[@]+"${CFG_LAYERS[@]}"}
  echo "Effective: disabled_rules=${DISABLED_RULES:-} [layer: ${cascade_list_layer:-default}]"
  exit 0
fi

matches_glob() {
  local path="$1" rel="${1#"$REPO_ROOT"/}" g
  shift
  for g in "$@"; do
    if [[ "$g" == /* ]]; then
      # shellcheck disable=SC2254
      case "$path" in $g) return 0 ;; *) ;; esac
    fi
    # shellcheck disable=SC2254
    case "$rel" in $g) return 0 ;; *) ;; esac
    if [[ "$g" == '**/'* ]]; then
      # shellcheck disable=SC2254
      case "$rel" in ${g#\*\*/}) return 0 ;; *) ;; esac
    fi
  done
  return 1
}

target_excluded() {
  [[ "${#EXCLUDED_GLOBS[@]}" -gt 0 ]] && matches_glob "$1" "${EXCLUDED_GLOBS[@]}"
}

resolve_targets TARGETS "$REPO_ROOT" "$PATHS_FILE" "$OFFSET" "$LIMIT" "$LIST_TARGETS" ${TARGETS[@]+"${TARGETS[@]}"} || exit $?

if [[ "$LIST_TARGETS" -eq 1 ]]; then
  for file in ${TARGETS[@]+"${TARGETS[@]}"}; do
    target_excluded "$file" && continue
    printf '%s\t%s\n' "${file#"$REPO_ROOT"/}" "$file"
  done
  exit 0
fi

N_TARGETS="${#TARGETS[@]}"

feed_scan_input() {
  local g slug entry label ci word class ere key default threshold
  local -a glob_arr=()
  printf 'REPO_ROOT\t%s\n' "$REPO_ROOT"
  for g in ${EXCLUDED_GLOBS[@]+"${EXCLUDED_GLOBS[@]}"}; do
    printf 'EXCL_GLOB\t%s\n' "$g"
  done
  for slug in $DISABLED_RULES; do
    printf 'DISABLED\t%s\n' "$slug"
  done
  for slug in "${!RULE_ALLOWED_GLOBS[@]}"; do
    read -r -a glob_arr <<<"${RULE_ALLOWED_GLOBS[$slug]}"
    for g in ${glob_arr[@]+"${glob_arr[@]}"}; do
      printf 'ALLOW\t%s\t%s\n' "$slug" "$g"
    done
  done
  for entry in "${PATTERN_RULES[@]}"; do
    IFS='|' read -r slug label ci word class ere <<<"$entry"
    if [[ "$ere" == "__PHRASES__" ]]; then
      ere="$PHRASES_ERE"
    fi
    printf 'PRULE\t%s\t%s\t%s\t%s\t%s\t%s\n' "$slug" "$label" "$ci" "$word" "$class" "$ere"
  done
  for entry in "${DENSITY_RULES[@]}"; do
    IFS='|' read -r slug key default ere <<<"$entry"
    [[ "$ere" == "__VOCAB__" ]] && ere="$VOCAB_ERE"
    threshold="$(threshold_for "$key" "$default")"
    printf 'DRULE\t%s\t%s\t%s\n' "$slug" "$threshold" "$ere"
  done
  if [[ "$N_TARGETS" -gt 0 ]]; then
    printf 'FILE\t%s\n' "${TARGETS[@]}"
  fi
}

run_scan() {
  feed_scan_input | awk -v json_mode="$JSON" -v density_min_hits="$DENSITY_MIN_HITS" -f "$SCRIPT_DIR/lib/scan.awk"
}

scan_out="$(run_scan)"
scan_status=$?
if [[ "$scan_status" -eq 134 ]]; then
  echo "detect.sh: prose extraction aborted (awk exit 134); retrying once" >&2
  scan_out="$(run_scan)"
  scan_status=$?
fi
if [[ "$scan_status" -ne 0 ]]; then
  scan_fails extraction-failed awk "prose extraction failed; nothing was scanned"
fi

meta="${scan_out##*$'\n'}"
if [[ "$meta" != META$'\t'* ]]; then
  scan_fails extraction-failed awk "prose extraction returned fewer files than it was given; nothing was scanned"
fi
IFS=$'\t' read -r _ TOTAL_FILES DECLINED_FILES PROCESSED_TARGETS <<<"$meta"
if [[ "${PROCESSED_TARGETS:-}" != "$N_TARGETS" ]]; then
  scan_fails extraction-failed awk "prose extraction returned fewer files than it was given; nothing was scanned"
fi

scan_body="${scan_out%"$meta"}"
scan_body="${scan_body%$'\n'}"

if [[ "$JSON" -eq 1 ]]; then
  gaps=""
  for file in ${SKIPPED_PATHS[@]+"${SKIPPED_PATHS[@]}"}; do
    gaps+="${gaps:+,}$(gap_json symlink-skipped "${file#"$REPO_ROOT"/}" "not read: a symlinked path that does not resolve to a file its repository tracks, or that could not be checked")"
  done
  if [[ -n "$gaps" && "$TOTAL_FILES" -eq 0 ]]; then
    print_envelope gap "" "$gaps"
  elif [[ -n "$gaps" ]]; then
    print_envelope partial "$scan_body" "$gaps"
  elif [[ "$TOTAL_FILES" -eq 0 ]]; then
    print_envelope gap "" "$(gap_json no-markdown "$REPO_ROOT" "no markdown file to scan ($N_TARGETS target(s), $DECLINED_FILES matched excluded_paths); this is an empty target set, not a clean tree")"
  else
    print_envelope ok "$scan_body" ""
  fi
  exit 0
fi

printf '%s\n' "$scan_body"
exit 0
