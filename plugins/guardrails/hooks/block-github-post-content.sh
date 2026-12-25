#!/usr/bin/env bash
set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_BLOCK_GITHUB_POST_CONTENT_ENABLED:-true}" == "true" ]] || exit 0

_HOOK_SELF="${BASH_SOURCE[0]%/*}"
[[ "$_HOOK_SELF" == "${BASH_SOURCE[0]}" ]] && _HOOK_SELF=.
# shellcheck source=abort-boundary.sh
[[ -n "${_GUARDRAILS_ABORT_BOUNDARY_LOADED:-}" ]] || source "$_HOOK_SELF/abort-boundary.sh"
guard::abort_boundary block-github-post-content PreToolUse open 0 2
# shellcheck source=hook-json.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-json.sh" || exit 70
# shellcheck source=hook-path.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-path.sh" || exit 70
# shellcheck source=hook-git.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-git.sh" || exit 70
# shellcheck source=hook-shell-words.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-shell-words.sh" || exit 70
# shellcheck source=hook-bash-parse.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-bash-parse.sh" || exit 70
# shellcheck source=hook-stdin.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-stdin.sh" || exit 70
# shellcheck source=hook-output.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-output.sh" || exit 70
# shellcheck source=hook-telemetry.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-telemetry.sh" || exit 70
_bgpc_lib="${CLAUDE_PLUGIN_ROOT:-$_HOOK_SELF/..}/lib"
# shellcheck source=../lib/github-post/github-post-body.sh
source "$_bgpc_lib/github-post/github-post-body.sh" || exit 70
# shellcheck source=../lib/github-post/github-post-paths.sh
source "$_bgpc_lib/github-post/github-post-paths.sh" || exit 70
# shellcheck source=../lib/secret-detection/secret-patterns.sh
source "$_bgpc_lib/secret-detection/secret-patterns.sh" || exit 70

start=${EPOCHREALTIME:-}
_bgpc_secrets=0
_bgpc_paths=0
_bgpc_rc=0
_bgpc_failed=0
[[ "${CLAUDE_PLUGIN_OPTION_SECRET_PATTERN_DETECTION_ENABLED:-true}" == true ]] && _bgpc_secrets=1
[[ "${CLAUDE_PLUGIN_OPTION_HARDCODED_PATH_CHECK_ENABLED:-true}" == true ]] && _bgpc_paths=1

_bgpc_terms=()
_bgpc_raw_terms="${CLAUDE_PLUGIN_OPTION_BLOCK_GITHUB_POST_CONTENT_BLOCKED_TERMS:-}"
[[ -n "${GUARDRAILS_PRIVATE_REPO_NAMES:-}" ]] && _bgpc_raw_terms+="${_bgpc_raw_terms:+,}${GUARDRAILS_PRIVATE_REPO_NAMES}"
if [[ -n "$_bgpc_raw_terms" ]]; then
  IFS=',' read -ra _bgpc_split_terms <<<"$_bgpc_raw_terms"
  for _bgpc_term in "${_bgpc_split_terms[@]}"; do
    _bgpc_term="${_bgpc_term#"${_bgpc_term%%[![:space:]]*}"}"
    _bgpc_term="${_bgpc_term%"${_bgpc_term##*[![:space:]]}"}"
    [[ -n "$_bgpc_term" ]] && _bgpc_terms+=("${_bgpc_term,,}")
  done
fi

hook::buffer_stdin_to INPUT || {
  rc=$?
  ((rc == 2)) && exit 2
  exit 0
}
hook::require_jq_blocking "guardrails-block-github-post-content" "block_github_post_content_enabled"

jq_rc=0
hook::jq_fields "$INPUT" '.tool_input.command' '.tool_name' '.cwd' || jq_rc=$?
guard::payload_verdict "$jq_rc" || exit $(($? == 3 ? 0 : 2))
COMMAND="${HOOK_JQ_FIELDS[0]}"
TOOL_NAME="${HOOK_JQ_FIELDS[1]:-Bash}"
_BGPC_CWD="${HOOK_JQ_FIELDS[2]:-$PWD}"
[[ -n "$COMMAND" ]] || exit 0

_bgpc_re_cli='(^|[^a-z0-9_.-])(gh|curl|gh_pr_artifact_publish|gh_issue_artifact_publish)(\.exe)?([^a-z0-9_-]|$)'
[[ "${COMMAND,,}" =~ $_bgpc_re_cli ]] || exit 0

emit_tel() {
  [[ -n "$start" ]] || return 0
  hook::telemetry_enabled || return 0
  local data
  hook::json_str_object_to data tool "$TOOL_NAME" form "$2" check "$3"
  hook::emit_telemetry "block-github-post-content" "PreToolUse" "$1" "$start" "$data" "${CLAUDE_PROJECT_DIR:-}"
}

block_secret() {
  printf '%s\n' \
    "BLOCKED: this command would post a secret/credential pattern to GitHub ($1): $2." \
    "GitHub bodies are public and cannot be unposted cleanly. Remove the value from the body; never paste a token into a comment, PR or API call." >&2
  emit_tel blocked "$1" secret
  exit 2
}

block_triage() {
  printf '%s\n' \
    "BLOCKED: this command would post an internal debug/triage heading or field to GitHub ($1): $2." \
    "Remove internal triage sections (such as suspectedBugs or internal debug notes) before posting to a PR or issue." >&2
  emit_tel blocked "$1" internal-triage
  exit 2
}

block_term() {
  printf '%s\n' \
    "BLOCKED: this command would post a configured blocked term to GitHub ($1) (from block_github_post_content_blocked_terms / GUARDRAILS_PRIVATE_REPO_NAMES)." \
    "Remove private repository or internal references before posting to a public PR or issue." >&2
  emit_tel blocked "$1" blocked-term
  exit 2
}

_bgpc_escape_re() {
  local s="$1" out="" i ch
  for ((i = 0; i < ${#s}; i++)); do
    ch="${s:i:1}"
    case "$ch" in
      "\\" | '.' | '[' | ']' | '*' | '+' | '?' | '(' | ')' | '{' | '}' | '^' | '$' | '|') out+="\\$ch" ;;
      *) out+="$ch" ;;
    esac
  done
  _bgpc_escaped="$out"
}

_bgpc_match_triage() {
  local low="${1,,}"
  low="${low//\\n/$'\n'}"
  local re_hdr='(^|['$'\n''"'\''])[[:space:]]*#{1,6}[[:space:]]+(suspected[[:space:]_-]*bugs|internal[[:space:]_-]+(triage|debug|notes|scratchpad)|agent[[:space:]_-]+(triage|scratchpad|internal)|triage[[:space:]_-]+notes)([^a-z0-9_-]|$)'
  local re_key='(^|'$'\n'')[[:space:]]*([-*][[:space:]]+)?(\*\*|__|["'"'"'])?(suspectedbugs|suspected_bugs|internaltriage|internal_triage|internaldebug|internal_debug)(\*\*|__|["'"'"'])?[[:space:]]*:'
  local re_json='["'"'"'](suspectedbugs|suspected_bugs|internaltriage|internal_triage)["'"'"'][[:space:]]*:'
  local re_tag='<(suspectedbugs|suspected_bugs|internaltriage|internal_triage)([[:space:]>]|$)'
  _bgpc_triage_hit=""
  if [[ "$low" =~ $re_hdr ]]; then
    _bgpc_triage_hit="${BASH_REMATCH[2]}"
    return 0
  fi
  if [[ "$low" =~ $re_key ]]; then
    _bgpc_triage_hit="${BASH_REMATCH[4]}"
    return 0
  fi
  if [[ "$low" =~ $re_json ]]; then
    _bgpc_triage_hit="${BASH_REMATCH[1]}"
    return 0
  fi
  if [[ "$low" =~ $re_tag ]]; then
    _bgpc_triage_hit="${BASH_REMATCH[1]}"
    return 0
  fi
  return 1
}

_bgpc_match_blocked_term() {
  ((${#_bgpc_terms[@]} > 0)) || return 1
  local low="${1,,}" term _bgpc_escaped="" re
  for term in "${_bgpc_terms[@]}"; do
    _bgpc_escape_re "$term"
    re="(^|[^a-z0-9_-])${_bgpc_escaped}([^a-z0-9_-]|\$)"
    [[ "$low" =~ $re ]] && return 0
  done
  return 1
}

_bgpc_extract_repo_slug_to() {
  local -n __bgpc_slug_out="$1"
  local raw="$2" s=""
  __bgpc_slug_out=""
  case "$raw" in
    --repo=*) raw="${raw#--repo=}" ;;
    -R=*) raw="${raw#-R=}" ;;
    -R?*) raw="${raw#-R}" ;;
    *) ;;
  esac
  [[ "$raw" == *[\$\`]* || "$raw" == *'/..'* || "$raw" == *'../'* || "$raw" == *'/./'* ]] && return 0
  local re_url='^https?://[^/[:space:]]+/(repos/)?([^/[:space:]]+/[^/[:space:]#?]+)'
  local re_ssh='^[^@[:space:]]+@[^:[:space:]]+:([^/[:space:]]+/[^/[:space:]#?]+)'
  local re_ep='^/?repos/([^/[:space:]]+/[^/[:space:]#?]+)'
  local re_host_slug='^[A-Za-z0-9.-]+\.[A-Za-z]{2,}/([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)$'
  local re_slug='^([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)$'
  if [[ "$raw" =~ $re_url ]]; then
    s="${BASH_REMATCH[2]}"
  elif [[ "$raw" =~ $re_ssh ]]; then
    s="${BASH_REMATCH[1]}"
  elif [[ "$raw" =~ $re_ep ]]; then
    s="${BASH_REMATCH[1]}"
  elif [[ "$raw" =~ $re_host_slug ]]; then
    s="${BASH_REMATCH[1]}"
  elif [[ "$raw" =~ $re_slug ]]; then
    s="${BASH_REMATCH[1]}"
  fi
  s="${s%.git}"
  __bgpc_slug_out="${s,,}"
}

_bgpc_target_is_private() {
  local slug="${1,,}" repo term
  [[ -n "$slug" ]] || return 1
  repo="${slug#*/}"
  for term in "${_bgpc_terms[@]}"; do
    if [[ "$term" == */* ]]; then
      [[ "$slug" == "$term" ]] && return 0
    else
      [[ "$repo" == "$term" ]] && return 0
    fi
  done
  return 1
}

_bgpc_cwd_origin_checked=0
_bgpc_cwd_origin_private=0
_bgpc_resolve_cwd_origin() {
  ((_bgpc_cwd_origin_checked)) && return 0
  _bgpc_cwd_origin_checked=1
  _bgpc_cwd_origin_private=0
  local remotes="" r="" url="" slug="" seen=0
  remotes=$(git --no-pager -c core.fsmonitor=false -c core.hooksPath=/dev/null \
    -C "$_BGPC_CWD" remote 2>/dev/null) || return 0
  remotes="${remotes//$'\r'/}"
  while IFS= read -r r; do
    [[ -n "$r" ]] || continue
    seen=1
    url=$(git --no-pager -c core.fsmonitor=false -c core.hooksPath=/dev/null \
      -C "$_BGPC_CWD" config --get "remote.${r}.url" 2>/dev/null) || return 0
    url="${url//$'\r'/}"
    slug=""
    _bgpc_extract_repo_slug_to slug "$url"
    _bgpc_target_is_private "$slug" || return 0
  done <<<"$remotes"
  ((seen)) && _bgpc_cwd_origin_private=1
}

MAX_COMMAND_LEN=16384
if ((${#COMMAND} > 8 * MAX_COMMAND_LEN)); then
  if ((_bgpc_secrets)); then
    secrets::any_match "$COMMAND" || _bgpc_rc=$?
    ((_bgpc_rc == 0)) && block_secret "too-long" "a secret pattern"
    ((_bgpc_rc == 1)) || exit 70
  fi
  _bgpc_match_triage "$COMMAND" && block_triage "too-long" "$_bgpc_triage_hit"
  _bgpc_match_blocked_term "$COMMAND" && block_term "too-long"
  exit 0
fi

ghpost::collect "$COMMAND" "$_BGPC_CWD" "$TOOL_NAME"
if [[ -z "$GHPOST_POST" ]]; then
  emit_tel ok "" ""
  exit 0
fi
ghpost::bodies
ghpost::heredocs

if ((_bgpc_secrets)); then
  _bgpc_labels=""
  _bgpc_hit=0
  for _bgpc_t in ${GHPOST_BODY[@]+"${GHPOST_BODY[@]}"} ${GHPOST_HEREDOCS[@]+"${GHPOST_HEREDOCS[@]}"}; do
    _bgpc_rc=0
    secrets::any_match "$_bgpc_t" || _bgpc_rc=$?
    ((_bgpc_rc <= 1)) || _bgpc_failed=1
    ((_bgpc_rc == 0)) || continue
    _bgpc_hit=1
    while IFS= read -r _bgpc_l; do
      _bgpc_l="${_bgpc_l%% (line *}"
      [[ -n "$_bgpc_l" && ", $_bgpc_labels, " != *", $_bgpc_l, "* ]] && _bgpc_labels+="${_bgpc_labels:+, }$_bgpc_l"
    done < <(secrets::scan_text "$_bgpc_t")
  done
  ((_bgpc_hit)) && block_secret "$GHPOST_POST" "${_bgpc_labels:-a secret pattern}"
fi

_bgpc_strip_to() {
  local -n __bgpc_o="$1"
  local t="$2" f="$3" out="" pre q
  local re_target='(open\([[:space:]]*|>>?[[:space:]]*)(["'"'"']?)$'
  while [[ "$t" == *"$f"* ]]; do
    pre="${t%%"$f"*}"
    t="${t#*"$f"}"
    q=""
    if [[ "$pre" =~ $re_target ]]; then
      q="${BASH_REMATCH[2]}"
    else
      out+="$pre$f"
      continue
    fi
    if [[ -n "$q" && "${t:0:1}" == "$q" ]] || [[ -z "$q" && "${t:0:1}" != [A-Za-z0-9._/~-] ]]; then
      out+="$pre<body-file>"
    else
      out+="$pre$f"
    fi
  done
  __bgpc_o="$out$t"
}

_bgpc_texts=()
_bgpc_srcs=()
_bgpc_term_texts=()
_bgpc_nonseg_term_texts=()
_bgpc_seg_term_buf=()
_bgpc_seg_targets=()
_bgpc_seg_had_target=0
_bgpc_seg_unparsable_target=0
_bgpc_seg_cur_form=""
_bgpc_seg_active=0
_bgpc_any_public_seg=0
_bgpc_stdin_texts=()
_bgpc_skip_repo_val=0
_bgpc_expect_content_val=0
_bgpc_skip_noncontent_val=0
_bgpc_pos_target_seen=0
_bgpc_widx=0
_bgpc_seg=0
_bgpc_re_gh_url='^https?://([^/[:space:]]*\.)?github\.com/[^[:space:]]+$|^https?://[^/[:space:]]+/api/(v3|graphql)(/[^[:space:]]*)?$'
_bgpc_re_gh_ep='^/?(repos/[^/[:space:]]+/[^/[:space:]]+/|orgs/[^/[:space:]]+/)[^=[:space:]]*$'
_bgpc_re_ctx_override_ci='(^|[^a-z0-9_-])(cd|chdir|pushd|popd|set-location|sl|push-location|pop-location|gh_repo|git_dir|git_work_tree)([^a-z0-9_-]|$)|--chdir([[:space:]=]|$)|(^|[^a-z0-9_-])(env|sudo)[[:space:]]'

_bgpc_record_seg_target() {
  _bgpc_seg_had_target=1
  local cand=""
  _bgpc_extract_repo_slug_to cand "$1"
  if [[ -n "$cand" ]]; then
    _bgpc_seg_targets+=("$cand")
  else
    _bgpc_seg_unparsable_target=1
  fi
}

_bgpc_flush_seg_terms() {
  ((_bgpc_seg_active)) || return 0
  local is_priv=0 s="" env_slug=""
  if ((${#_bgpc_terms[@]} > 0)); then
    if ((_bgpc_seg_had_target)); then
      if ((! _bgpc_seg_unparsable_target && ${#_bgpc_seg_targets[@]} > 0)); then
        is_priv=1
        for s in "${_bgpc_seg_targets[@]}"; do
          if ! _bgpc_target_is_private "$s"; then
            is_priv=0
            break
          fi
        done
      fi
    elif [[ "$_bgpc_seg_cur_form" == gh-pr-* || "$_bgpc_seg_cur_form" == gh-issue-* || "$_bgpc_seg_cur_form" == gh-discussion-* || "$_bgpc_seg_cur_form" == gh-release-* ]]; then
      if [[ ! "${COMMAND,,}" =~ $_bgpc_re_ctx_override_ci ]]; then
        if [[ -n "${GH_REPO:-}" ]]; then
          _bgpc_extract_repo_slug_to env_slug "$GH_REPO"
          _bgpc_target_is_private "$env_slug" && is_priv=1
        else
          _bgpc_resolve_cwd_origin
          ((_bgpc_cwd_origin_private)) && is_priv=1
        fi
      fi
    fi
    if ((! is_priv)); then
      _bgpc_any_public_seg=1
      _bgpc_term_texts+=(${_bgpc_seg_term_buf[@]+"${_bgpc_seg_term_buf[@]}"})
    fi
  fi
  _bgpc_seg_term_buf=()
  _bgpc_seg_targets=()
  _bgpc_seg_had_target=0
  _bgpc_seg_unparsable_target=0
  _bgpc_seg_cur_form=""
  _bgpc_seg_active=0
}

for _bgpc_i in "${!GHPOST_BODY[@]}"; do
  _bgpc_t="${GHPOST_BODY[_bgpc_i]}"
  _bgpc_is_target_arg=0
  _bgpc_kind="${GHPOST_BODY_KIND[_bgpc_i]}"
  case "$_bgpc_kind" in
    command)
      _bgpc_flush_seg_terms
      _bgpc_skip_repo_val=0
      _bgpc_expect_content_val=0
      _bgpc_skip_noncontent_val=0
      if ((GHPOST_STDIN)) && [[ "$_bgpc_t" == *'|'* ]]; then
        _bgpc_rem="$_bgpc_t"
        _bgpc_prod=""
        while [[ "$_bgpc_rem" == *'|'* ]]; do
          _bgpc_part="${_bgpc_rem%%'|'*}"
          _bgpc_rem="${_bgpc_rem#*'|'}"
          if [[ "${_bgpc_part,,}" =~ $_bgpc_re_cli ]]; then
            break
          fi
          _bgpc_prod+="${_bgpc_prod:+|}$_bgpc_part"
        done
        [[ -n "$_bgpc_prod" ]] && _bgpc_stdin_texts+=("$_bgpc_prod")
      fi
      continue
      ;;
    word)
      while ((_bgpc_seg < ${#GHPOST_SEG_FORM[@]})) &&
        ((_bgpc_widx >= GHPOST_SEG_START[_bgpc_seg] + GHPOST_SEG_LEN[_bgpc_seg])); do
        _bgpc_flush_seg_terms
        ((_bgpc_seg++))
      done
      if ((_bgpc_seg < ${#GHPOST_SEG_FORM[@]})) &&
        ((_bgpc_widx == GHPOST_SEG_START[_bgpc_seg])); then
        _bgpc_flush_seg_terms
        _bgpc_seg_active=1
        _bgpc_seg_cur_form="${GHPOST_SEG_FORM[_bgpc_seg]:-$GHPOST_POST}"
        _bgpc_seg_targets=()
        _bgpc_seg_had_target=0
        _bgpc_seg_unparsable_target=0
        if [[ "$_bgpc_seg_cur_form" == curl || "$_bgpc_seg_cur_form" == gh-api ]]; then
          _bgpc_seg_had_target=1
        fi
        if [[ -n "${GHPOST_SEG_REPO[_bgpc_seg]:-}" ]]; then
          _bgpc_record_seg_target "${GHPOST_SEG_REPO[_bgpc_seg]}"
        fi
        _bgpc_skip_repo_val=0
        _bgpc_expect_content_val=0
        _bgpc_skip_noncontent_val=0
        _bgpc_pos_target_seen=0
      fi
      _bgpc_form="${GHPOST_SEG_FORM[_bgpc_seg]:-$GHPOST_POST}"
      ((_bgpc_widx++))
      for _bgpc_f in ${GHPOST_FILES[@]+"${GHPOST_FILES[@]}"}; do
        case "$_bgpc_t" in
          "$_bgpc_f" | "-"*"=$_bgpc_f" | "@$_bgpc_f" | "-"?"$_bgpc_f" | "-"?"@$_bgpc_f" | \
            [!=[:space:]]*"=@$_bgpc_f" | [!=[:space:]]*"=@$_bgpc_f;"* | \
            [!=[:space:]]*"=<$_bgpc_f" | [!=[:space:]]*"=<$_bgpc_f;"* | [!@[:space:]]*"@$_bgpc_f" | \
            "\$(cat $_bgpc_f)" | "\$(<$_bgpc_f)" | "\$(< $_bgpc_f)" | "\`cat $_bgpc_f\`")
            _bgpc_t=""
            break
            ;;
          *) ;;
        esac
      done
      if ((_bgpc_skip_repo_val)); then
        _bgpc_skip_repo_val=0
        _bgpc_is_target_arg=1
        _bgpc_record_seg_target "$_bgpc_t"
      elif ((_bgpc_expect_content_val)); then
        _bgpc_expect_content_val=0
      elif ((_bgpc_skip_noncontent_val)); then
        _bgpc_skip_noncontent_val=0
        if [[ "$_bgpc_t" == -R || "$_bgpc_t" == -R?* || "$_bgpc_t" == --repo || "$_bgpc_t" == --repo=* || "$_bgpc_t" =~ ^-[dfwace]+R ]]; then
          _bgpc_seg_had_target=1
          _bgpc_seg_unparsable_target=1
        fi
      else
        case "$_bgpc_form" in
          curl)
            case "$_bgpc_t" in
              -d | --data | --data-raw | --data-ascii | --data-binary | --json | --data-urlencode | --expand-data | --form-string | -F | --form)
                _bgpc_expect_content_val=1
                ;;
              -X | --request | -H | --header | -o | --output | -u | --user | -A | --user-agent | -T | --upload-file | -e | --referer)
                _bgpc_skip_noncontent_val=1
                ;;
              -*) ;;
              *)
                if [[ "$_bgpc_t" =~ $_bgpc_re_gh_url ]]; then
                  _bgpc_is_target_arg=1
                  _bgpc_record_seg_target "$_bgpc_t"
                elif [[ "$_bgpc_t" == *[\$\`]* || "$_bgpc_t" == *://* ]]; then
                  _bgpc_seg_unparsable_target=1
                fi
                ;;
            esac
            ;;
          gh-api)
            case "$_bgpc_t" in
              -f | --raw-field | -F | --field)
                _bgpc_expect_content_val=1
                ;;
              -X | --method | -H | --header | -q | --jq | -t | --template | --hostname | --cache | -p | --preview | --input)
                _bgpc_skip_noncontent_val=1
                ;;
              -*) ;;
              *)
                if ((! _bgpc_pos_target_seen)) && [[ "$_bgpc_t" =~ $_bgpc_re_gh_ep || "$_bgpc_t" =~ $_bgpc_re_gh_url ]]; then
                  _bgpc_is_target_arg=1
                  _bgpc_pos_target_seen=1
                  _bgpc_record_seg_target "$_bgpc_t"
                elif ((! _bgpc_pos_target_seen)) && [[ "$_bgpc_t" != api ]]; then
                  _bgpc_pos_target_seen=1
                  _bgpc_record_seg_target "$_bgpc_t"
                fi
                ;;
            esac
            ;;
          *)
            _bgpc_opt="$_bgpc_t"
            if [[ "$_bgpc_form" == gh-release-* && "$_bgpc_opt" =~ ^-[dp]+([nFtR].*)$ ]]; then
              _bgpc_opt="-${BASH_REMATCH[1]}"
            fi
            case "$_bgpc_opt" in
              -b | --body | -t | --title | -n | --notes)
                _bgpc_expect_content_val=1
                ;;
              --comment)
                [[ "$_bgpc_form" =~ -(close|reopen)$ ]] && _bgpc_expect_content_val=1
                ;;
              -b?* | --body=* | -t?* | --title=* | -n?* | --notes=* | --comment=*) ;;
              -R | --repo)
                _bgpc_skip_repo_val=1
                _bgpc_is_target_arg=1
                _bgpc_seg_had_target=1
                ;;
              -R?* | --repo=*)
                _bgpc_is_target_arg=1
                _bgpc_record_seg_target "$_bgpc_opt"
                ;;
              -F | --body-file | --notes-file | --notes-start-tag | --target | --discussion-category | -B | --base | -H | --head | -l | --label | -m | --milestone | --project | --template)
                _bgpc_skip_noncontent_val=1
                ;;
              -p)
                [[ "$_bgpc_form" == gh-release-* ]] || _bgpc_skip_noncontent_val=1
                ;;
              -a | --assignee | -r | --reviewer)
                [[ "$_bgpc_form" == gh-pr-review ]] || _bgpc_skip_noncontent_val=1
                ;;
              -*)
                if [[ "$_bgpc_form" =~ -(close|reopen)$ && "$_bgpc_t" =~ ^-[a-z]*c(.*)$ ]]; then
                  [[ -z "${BASH_REMATCH[1]}" ]] && _bgpc_expect_content_val=1
                elif [[ "$_bgpc_t" =~ ^-[dfwace]+R(.*)$ ]]; then
                  _bgpc_is_target_arg=1
                  if [[ -z "${BASH_REMATCH[1]}" ]]; then
                    _bgpc_skip_repo_val=1
                    _bgpc_seg_had_target=1
                  else
                    _bgpc_record_seg_target "-R${BASH_REMATCH[1]}"
                  fi
                fi
                ;;
              *)
                if [[ "$_bgpc_form" != gh-release-* ]]; then
                  if [[ "$_bgpc_t" =~ $_bgpc_re_gh_url ]]; then
                    if ((! _bgpc_pos_target_seen)); then
                      _bgpc_is_target_arg=1
                      _bgpc_pos_target_seen=1
                    fi
                    _bgpc_record_seg_target "$_bgpc_t"
                  elif [[ "$_bgpc_t" == *[\$\`]* || "$_bgpc_t" == *://* ]]; then
                    _bgpc_pos_target_seen=1
                    _bgpc_seg_had_target=1
                    _bgpc_seg_unparsable_target=1
                  fi
                fi
                ;;
            esac
            ;;
        esac
      fi
      ;;
    attach)
      _bgpc_flush_seg_terms
      _bgpc_skip_repo_val=0
      _bgpc_expect_content_val=0
      _bgpc_b="${_bgpc_t##*/}"
      if [[ "$_bgpc_t" == *'#'* ]]; then
        if [[ "${_bgpc_t#*#}" == *[/\\]* ]]; then
          _bgpc_t+=$'\n'"${_bgpc_t#*#}"
        else
          _bgpc_t="${_bgpc_t#*#}"$'\n'"$_bgpc_b"
        fi
      else
        _bgpc_t="$_bgpc_b"
      fi
      ;;
    *)
      _bgpc_flush_seg_terms
      _bgpc_skip_repo_val=0
      _bgpc_expect_content_val=0
      ;;
  esac
  _bgpc_texts+=("$_bgpc_t")
  [[ "$_bgpc_kind" == aux ]] && _bgpc_srcs+=("${GHPOST_BODY_SRC[_bgpc_i]}") || _bgpc_srcs+=("")
  if [[ "$_bgpc_kind" == word ]]; then
    ((_bgpc_is_target_arg)) || _bgpc_seg_term_buf+=("$_bgpc_t")
  else
    _bgpc_nonseg_term_texts+=("$_bgpc_t")
  fi
done
_bgpc_flush_seg_terms
_bgpc_fsp=()
for _bgpc_f in ${GHPOST_FILES[@]+"${GHPOST_FILES[@]}"}; do
  [[ "$_bgpc_f" == */* ]] || continue
  _bgpc_fsp+=("$_bgpc_f")
  _bgpc_r=""
  case "$_bgpc_f" in
    \~/*) _bgpc_r="${_bgpc_f#\~/}" ;;
    "\$HOME/"*) _bgpc_r="${_bgpc_f#\$HOME/}" ;;
    "\${HOME}/"*) _bgpc_r="${_bgpc_f#\$\{HOME\}/}" ;;
    *) [[ -n "${HOME:-}" && "$HOME" != / && "$_bgpc_f" == "$HOME/"* ]] && _bgpc_r="${_bgpc_f#"$HOME"/}" ;;
  esac
  [[ -n "$_bgpc_r" ]] || continue
  _bgpc_fsp+=(\~/"$_bgpc_r" "\$HOME/$_bgpc_r" "\${HOME}/$_bgpc_r")
  [[ -n "${HOME:-}" && "$HOME" != / ]] && _bgpc_fsp+=("$HOME/$_bgpc_r")
done
((GHPOST_STDIN)) && _bgpc_fsp=()
_bgpc_hds=()
for _bgpc_t in ${GHPOST_HEREDOCS[@]+"${GHPOST_HEREDOCS[@]}"}; do
  for _bgpc_f in ${_bgpc_fsp[@]+"${_bgpc_fsp[@]}"}; do
    _bgpc_strip_to _bgpc_t "$_bgpc_t" "$_bgpc_f"
  done
  _bgpc_hds+=("$_bgpc_t")
done

if ((_bgpc_paths)); then
  _bgpc_hpp="$_bgpc_lib/path-detection/hardcoded-path-patterns.sh"
  _bgpc_hpp_ok=0
  if [[ -s "$_bgpc_hpp" ]]; then
    # shellcheck source=../lib/path-detection/hardcoded-path-patterns.sh
    source "$_bgpc_hpp" && declare -F hpp::resolve_scan_root hpp::prefilter hpp::scan_text >/dev/null && _bgpc_hpp_ok=1
  fi
  if ((_bgpc_hpp_ok)); then
    hpp::resolve_scan_root "${CLAUDE_PROJECT_DIR:-}"
    _bgpc_viol=""
    _bgpc_scan_paths() {
      local _bgpc_t="$1" _bgpc_out _bgpc_b
      _bgpc_found=""
      _bgpc_t="${_bgpc_t//\/home\/runner\//<runner>/}"
      _bgpc_t="${_bgpc_t//\/Users\/runner\//<runner>/}"
      _bgpc_t="${_bgpc_t//Users\\runneradmin\\/<runner>\\}"
      _bgpc_t="${_bgpc_t//Users\/runneradmin\//<runner>/}"
      hpp::prefilter "$_bgpc_t" "$SCAN_ROOT"
      [[ "$HPP_GATE" == clean ]] && return 0
      _bgpc_out=$(
        hpp::scan_text "$_bgpc_t" "$SCAN_ROOT" ""
        printf x
      )
      _bgpc_out="${_bgpc_out%x}"
      while [[ -n "$_bgpc_out" ]]; do
        _bgpc_b="${_bgpc_out%%$'\n\n'*}"
        if [[ "$_bgpc_b" == "$_bgpc_out" ]]; then _bgpc_out=""; else _bgpc_out="${_bgpc_out#*$'\n\n'}"; fi
        case "$_bgpc_b" in
          "Windows repo path detected:"* | "Escaped Windows repo path detected:"*) ;;
          *) _bgpc_found+="$_bgpc_b"$'\n\n' ;;
        esac
      done
    }
    for _bgpc_i in "${!_bgpc_texts[@]}"; do
      _bgpc_scan_paths "${_bgpc_texts[_bgpc_i]}"
      [[ -n "$_bgpc_found" && -n "${_bgpc_srcs[_bgpc_i]}" ]] && ghpost::only_shown "${_bgpc_srcs[_bgpc_i]}" && continue
      _bgpc_viol+="$_bgpc_found"
    done
    for _bgpc_i in "${!_bgpc_hds[@]}"; do
      _bgpc_scan_paths "${_bgpc_hds[_bgpc_i]}"
      if [[ -n "$_bgpc_found" ]] && ghpost::code_to _bgpc_t "$_bgpc_i"; then
        for _bgpc_f in ${_bgpc_fsp[@]+"${_bgpc_fsp[@]}"}; do
          _bgpc_strip_to _bgpc_t "$_bgpc_t" "$_bgpc_f"
        done
        _bgpc_scan_paths "$_bgpc_t"
      fi
      _bgpc_viol+="$_bgpc_found"
    done
    if [[ -n "$_bgpc_viol" ]]; then
      {
        printf 'BLOCKED: this command would post hardcoded machine-specific path(s) to GitHub (%s):\n\n' "$GHPOST_POST"
        while IFS= read -r _bgpc_l || [[ -n "$_bgpc_l" ]]; do
          ((${#_bgpc_l} > 160)) && _bgpc_l="${_bgpc_l:0:157}..."
          printf '%s\n' "$_bgpc_l"
        done < <(printf '%s' "$_bgpc_viol")
        printf 'Use portable alternatives: ~/, $HOME, a repo-relative path, or <placeholder> notation.\n'
      } >&2
      emit_tel blocked "$GHPOST_POST" path
      exit 2
    fi
  else
    _bgpc_failed=1
  fi
fi

for _bgpc_t in ${_bgpc_texts[@]+"${_bgpc_texts[@]}"} ${_bgpc_hds[@]+"${_bgpc_hds[@]}"} ${_bgpc_stdin_texts[@]+"${_bgpc_stdin_texts[@]}"}; do
  _bgpc_match_triage "$_bgpc_t" && block_triage "$GHPOST_POST" "$_bgpc_triage_hit"
done

if ((${#_bgpc_terms[@]} > 0)); then
  if ((_bgpc_any_public_seg || ${#GHPOST_SEG_FORM[@]} == 0)); then
    _bgpc_term_texts+=(${_bgpc_nonseg_term_texts[@]+"${_bgpc_nonseg_term_texts[@]}"})
    _bgpc_term_texts+=(${_bgpc_hds[@]+"${_bgpc_hds[@]}"})
    _bgpc_term_texts+=(${_bgpc_stdin_texts[@]+"${_bgpc_stdin_texts[@]}"})
  fi
  for _bgpc_t in ${_bgpc_term_texts[@]+"${_bgpc_term_texts[@]}"}; do
    _bgpc_match_blocked_term "$_bgpc_t" && block_term "$GHPOST_POST"
  done
fi

((_bgpc_failed)) && exit 70
emit_tel ok "$GHPOST_POST" ""
exit 0
