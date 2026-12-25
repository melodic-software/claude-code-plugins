#!/usr/bin/env bash
set -uo pipefail

export LC_ALL=C

[[ "${CLAUDE_PLUGIN_OPTION_PR_BODY_LINKAGE_GATE_ENABLED:-true}" == "true" ]] || exit 0
HOOK_DIR="${BASH_SOURCE[0]%/*}"
[[ "$HOOK_DIR" == "${BASH_SOURCE[0]}" ]] && HOOK_DIR=.

# shellcheck source=hook-json.sh
source "$HOOK_DIR/hook-json.sh"
# shellcheck source=hook-git.sh
source "$HOOK_DIR/hook-git.sh"
# shellcheck source=hook-shell-words.sh
source "$HOOK_DIR/hook-shell-words.sh"
# shellcheck source=hook-bash-parse.sh
source "$HOOK_DIR/hook-bash-parse.sh"
hook::bps_cap_timeout 10
# shellcheck source=hook-stdin.sh
source "$HOOK_DIR/hook-stdin.sh"
# shellcheck source=hook-output.sh
source "$HOOK_DIR/hook-output.sh"
# shellcheck source=hook-telemetry.sh
source "$HOOK_DIR/hook-telemetry.sh"
start=${EPOCHREALTIME:-}

hook::buffer_stdin_to INPUT || exit 0

hook::require jq "PreToolUse" "source-control" "$INPUT"

hook::jq_fields "$INPUT" '.tool_input.command' '.cwd' || exit 0
COMMAND="${HOOK_JQ_FIELDS[0]}"
HOOK_CWD="${HOOK_JQ_FIELDS[1]}"
while [[ "$HOOK_CWD" == *$'\n' ]]; do HOOK_CWD="${HOOK_CWD%$'\n'}"; done
[[ -n "$COMMAND" ]] || exit 0
[[ "$COMMAND" =~ (^|[^[:alnum:]_.-])[Gg][Hh][^[:alnum:]_-] ]] || exit 0
[[ "$COMMAND" == *"pr"* ]] || exit 0

REPO_ROOT=""
hook::repo_root_to REPO_ROOT "${HOOK_CWD:-${CLAUDE_PROJECT_DIR:-.}}" || :

# shellcheck source=pr-linkage-scope.sh
source "$HOOK_DIR/pr-linkage-scope.sh"
GATE_FILE=""
linkage::gate_file_to GATE_FILE "$REPO_ROOT" "pr-body-linkage-gate"
[[ -n "$GATE_FILE" ]] || exit 0

FORM=""
DIR_CHANGED=0

emit_tel() {
  [[ -n "$start" ]] || return 0
  hook::telemetry_enabled || return 0
  local data
  hook::json_str_object_to data outcome "$1" form "$FORM"
  hook::emit_telemetry "pr-body-linkage-gate" "PreToolUse" "$1" "$start" "$data" "${CLAUDE_PROJECT_DIR:-}"
}

# shellcheck source=pr-linkage-validator.sh
source "$HOOK_DIR/pr-linkage-validator.sh"

# shellcheck disable=SC2329  # false-positive: hook::bash_parse_segments calls check_segment by name, which reaches this
sole_heredoc_body_to() {
  local __pbl_dest="$1" text="$2" line delim="" in_hd=0 t out="" count=0 li=0
  local start_re='(^|[^<])<<-?[[:space:]]*([^[:space:]<>]+)'
  printf -v "$__pbl_dest" '%s' ""
  linkage::split_lines "$text"
  for ((li = 0; li < ${#LINKAGE_LINES[@]}; li++)); do
    line="${LINKAGE_LINES[li]}"
    if ((in_hd)); then
      t="${line%$'\r'}"
      t="${t#"${t%%[![:space:]]*}"}"
      t="${t%"${t##*[![:space:]]}"}"
      [[ "$t" == "$delim" ]] && {
        in_hd=0
        continue
      }
      out+="${line%$'\r'}"$'\n'
      continue
    fi
    if [[ "$line" =~ $start_re ]]; then
      ((count++))
      ((count > 1)) && return 1
      delim="${BASH_REMATCH[2]}"
      delim="${delim#\\}"
      delim="${delim#\'}"
      delim="${delim%\'}"
      delim="${delim#\"}"
      delim="${delim%\"}"
      in_hd=1
    fi
  done
  ((count == 1 && in_hd == 0)) || return 1
  linkage::chomp_to "$__pbl_dest" "$out"
}

# shellcheck disable=SC2329  # false-positive: hook::bash_parse_segments calls check_segment by name, which reaches this
is_dynamic() {
  [[ "$1" == *'$'* || "$1" == *'`'* ]]
}

# shellcheck disable=SC2329  # false-positive: hook::bash_parse_segments calls check_segment by name, which reaches this
is_safe_abs_dir() {
  local p="${1//\\//}"
  [[ -n "$p" ]] || return 1
  [[ "$p" == /* || "$p" =~ ^[A-Za-z]:/ ]] || return 1
  [[ "/$p/" != *"/../"* ]] || return 1
  return 0
}

# shellcheck disable=SC2329  # false-positive: hook::bash_parse_segments calls check_segment by name, which reaches this
resolve_git_common_dir_to() {
  local __pblgd_dest="$1" __pblgd_root="$2" __pblgd_line="" __pblgd_gitdir="" __pblgd_cdir=""
  printf -v "$__pblgd_dest" '%s' ""
  [[ -n "$__pblgd_root" ]] || return 1
  if [[ -d "$__pblgd_root/.git" ]]; then
    printf -v "$__pblgd_dest" '%s' "$__pblgd_root/.git"
    return 0
  fi
  if [[ -f "$__pblgd_root/.git" ]]; then
    IFS= read -r __pblgd_line <"$__pblgd_root/.git" 2>/dev/null || return 1
    __pblgd_line="${__pblgd_line%$'\r'}"
    [[ "$__pblgd_line" == "gitdir: "* ]] || return 1
    __pblgd_gitdir="${__pblgd_line#gitdir: }"
    [[ "$__pblgd_gitdir" == /* || "$__pblgd_gitdir" =~ ^[A-Za-z]:[\\/] ]] || __pblgd_gitdir="$__pblgd_root/$__pblgd_gitdir"
    if [[ -f "$__pblgd_gitdir/commondir" ]]; then
      IFS= read -r __pblgd_cdir <"$__pblgd_gitdir/commondir" 2>/dev/null || __pblgd_cdir=""
      __pblgd_cdir="${__pblgd_cdir%$'\r'}"
      if [[ -n "$__pblgd_cdir" ]]; then
        [[ "$__pblgd_cdir" == /* || "$__pblgd_cdir" =~ ^[A-Za-z]:[\\/] ]] || __pblgd_cdir="$__pblgd_gitdir/$__pblgd_cdir"
        printf -v "$__pblgd_dest" '%s' "$__pblgd_cdir"
        return 0
      fi
    fi
    printf -v "$__pblgd_dest" '%s' "$__pblgd_gitdir"
    return 0
  fi
  return 1
}

# shellcheck disable=SC2329  # false-positive: hook::bash_parse_segments calls check_segment by name, which reaches this
resolve_origin_owner_to() {
  local __pblo_dest="$1" __pblo_cdir="$2" __pblo_cfg="" __pblo_line="" __pblo_in=0 __pblo_url="" __pblo_rest="" __pblo_owner=""
  local __pblo_sec_re='^[[:space:]]*\[remote[[:space:]]+"origin"\][[:space:]]*$'
  local __pblo_hdr_re='^[[:space:]]*\['
  local __pblo_url_re='^[[:space:]]*url[[:space:]]*=[[:space:]]*(.+)$'
  printf -v "$__pblo_dest" '%s' ""
  __pblo_cfg="${__pblo_cdir%/}/config"
  [[ -f "$__pblo_cfg" && -r "$__pblo_cfg" ]] || return 1
  while IFS= read -r __pblo_line; do
    __pblo_line="${__pblo_line%$'\r'}"
    if [[ "$__pblo_line" =~ $__pblo_sec_re ]]; then
      __pblo_in=1
      continue
    fi
    if ((__pblo_in)) && [[ "$__pblo_line" =~ $__pblo_hdr_re ]]; then
      break
    fi
    if ((__pblo_in)) && [[ "$__pblo_line" =~ $__pblo_url_re ]]; then
      __pblo_url="${BASH_REMATCH[1]}"
      __pblo_url="${__pblo_url%"${__pblo_url##*[![:space:]]}"}"
      break
    fi
  done <"$__pblo_cfg"
  [[ -n "$__pblo_url" ]] || return 1
  case "$__pblo_url" in
    *github.com/*) __pblo_rest="${__pblo_url#*github.com/}" ;;
    *github.com:*) __pblo_rest="${__pblo_url#*github.com:}" ;;
    *) return 1 ;;
  esac
  __pblo_owner="${__pblo_rest%%/*}"
  [[ "$__pblo_owner" =~ ^[A-Za-z0-9][A-Za-z0-9_.-]*$ && "$__pblo_owner" != "." && "$__pblo_owner" != ".." ]] || return 1
  printf -v "$__pblo_dest" '%s' "$__pblo_owner"
  return 0
}

# shellcheck disable=SC2329  # false-positive: hook::bash_parse_segments calls check_segment by name, which reaches this
resolve_standards_slug_to() {
  local __pbls_dest="$1" __pbls_cdir="$2" __pbls_slug="${PR_PREFLIGHT_STANDARDS_REPO:-}" __pbls_owner=""
  printf -v "$__pbls_dest" '%s' ""
  if [[ -n "$__pbls_slug" ]]; then
    if [[ "$__pbls_slug" =~ ^[A-Za-z0-9][A-Za-z0-9_.-]*/[A-Za-z0-9][A-Za-z0-9_.-]*$ && "$__pbls_slug" != *".."* ]]; then
      printf -v "$__pbls_dest" '%s' "$__pbls_slug"
      return 0
    fi
    return 1
  fi
  if [[ -n "$__pbls_cdir" ]] && resolve_origin_owner_to __pbls_owner "$__pbls_cdir"; then
    printf -v "$__pbls_dest" '%s' "$__pbls_owner/standards"
    return 0
  fi
  return 1
}

# shellcheck disable=SC2329  # false-positive: hook::bash_parse_segments calls check_segment by name, which reaches this
user_git_config_mentions_ghq() {
  local cfg text=""
  local -a configs=()
  if [[ -n "${GIT_CONFIG_GLOBAL+x}" ]]; then
    [[ -n "$GIT_CONFIG_GLOBAL" ]] && configs+=("$GIT_CONFIG_GLOBAL")
  else
    configs+=("${XDG_CONFIG_HOME:-$HOME/.config}/git/config" "$HOME/.gitconfig")
  fi
  if [[ -z "${GIT_CONFIG_NOSYSTEM:-}" || "${GIT_CONFIG_NOSYSTEM:-}" == "0" ]]; then
    configs+=("/etc/gitconfig")
  fi
  for cfg in "${configs[@]}"; do
    [[ -f "$cfg" && -s "$cfg" ]] || continue
    text=""
    IFS= read -r -d '' text <"$cfg" || :
    if [[ "$text" == *ghq* || "$text" == *include* ]]; then
      return 0
    fi
  done
  return 1
}

# shellcheck disable=SC2329  # false-positive: hook::bash_parse_segments calls check_segment by name, which reaches this
resolve_user_ghq_root_to() {
  local __pblg_dest="$1" __pblg_val=""
  printf -v "$__pblg_dest" '%s' ""
  if [[ -n "${GHQ_ROOT:-}" ]]; then
    if is_safe_abs_dir "$GHQ_ROOT"; then
      printf -v "$__pblg_dest" '%s' "$GHQ_ROOT"
      return 0
    fi
    return 1
  fi
  user_git_config_mentions_ghq || return 1
  { __pblg_val=$(hook::git_untrusted config --global --path --get ghq.root); } 2>/dev/null || __pblg_val=""
  if [[ -z "$__pblg_val" ]] && [[ -z "${GIT_CONFIG_NOSYSTEM:-}" || "${GIT_CONFIG_NOSYSTEM:-}" == "0" ]]; then
    { __pblg_val=$(hook::git_untrusted config --system --path --get ghq.root); } 2>/dev/null || __pblg_val=""
  fi
  __pblg_val="${__pblg_val%$'\r'}"
  is_safe_abs_dir "$__pblg_val" || return 1
  printf -v "$__pblg_dest" '%s' "$__pblg_val"
  return 0
}

# shellcheck disable=SC2329  # false-positive: hook::bash_parse_segments calls check_segment by name, which reaches this
resolve_standards_cli_to() {
  local __pblc_dest="$1" __pblc_rel="components/repo-preflight/cli.mjs" __pblc_cand="" __pblc_cdir="" __pblc_ghq="" __pblc_slug=""
  printf -v "$__pblc_dest" '%s' ""

  if [[ -n "${STANDARDS_DIR:-}" ]] && is_safe_abs_dir "$STANDARDS_DIR"; then
    __pblc_cand="${STANDARDS_DIR%/}/$__pblc_rel"
    if [[ -f "$__pblc_cand" ]]; then
      printf -v "$__pblc_dest" '%s' "$__pblc_cand"
      return 0
    fi
  fi

  resolve_git_common_dir_to __pblc_cdir "$REPO_ROOT" || __pblc_cdir=""

  if [[ "${PR_PREFLIGHT_ALLOW_LEFTHOOK_REMOTE:-0}" == "1" ]] && [[ -n "$__pblc_cdir" ]]; then
    __pblc_cand="${__pblc_cdir%/}/info/lefthook-remotes/standards-main/$__pblc_rel"
    if [[ -f "$__pblc_cand" ]]; then
      printf -v "$__pblc_dest" '%s' "$__pblc_cand"
      return 0
    fi
  fi

  if resolve_user_ghq_root_to __pblc_ghq && resolve_standards_slug_to __pblc_slug "$__pblc_cdir"; then
    __pblc_cand="${__pblc_ghq%/}/github.com/$__pblc_slug/$__pblc_rel"
    if [[ -f "$__pblc_cand" ]]; then
      printf -v "$__pblc_dest" '%s' "$__pblc_cand"
      return 0
    fi
  fi

  return 1
}

# shellcheck disable=SC2329  # false-positive: hook::bash_parse_segments calls check_segment by name, which reaches this
delegate_preflight_pr() {
  local cli="$1" has_title="$2" title="$3" body="$4" body_file="$5"
  local eff_title="$title" use_file="$body_file" tmp_file="" out="" rc=0 jq_filter="" msgs="" line=""
  local -a runner=(node)
  if command -v timeout >/dev/null 2>&1; then
    runner=(timeout 3 node)
  fi
  if ((has_title == 0)); then
    eff_title="chore(pr): body-only check"
  fi
  if [[ -z "$use_file" || ! -f "$use_file" ]]; then
    tmp_file=$(mktemp "${TMPDIR:-/tmp}/pr-preflight-body.XXXXXX") || return 2
    printf '%s' "$body" >"$tmp_file"
    use_file="$tmp_file"
  fi
  { out=$("${runner[@]}" "$cli" pr --repo "$REPO_ROOT" --title "$eff_title" --body-file "$use_file" --json); } 2>/dev/null || rc=$?
  [[ -n "$tmp_file" ]] && rm -f "$tmp_file"

  if ((rc == 0)); then
    jq -e '.ok == true' >/dev/null 2>&1 <<<"$out" && return 0
    return 2
  fi
  if ((rc != 1)); then
    return 2
  fi

  jq -e '.ok == false and (.diagnostics | type == "array") and ([.diagnostics[]? | select(.severity == "error")] | length > 0)' \
    >/dev/null 2>&1 <<<"$out" || return 2

  if ((has_title)); then
    jq_filter='.diagnostics[]? | select(.severity == "error") | .message'
  else
    jq_filter='.diagnostics[]? | select(.severity == "error" and (.message | startswith("[title-") | not)) | .message'
  fi
  msgs=$(jq -r "$jq_filter" 2>/dev/null <<<"$out") || return 2
  if [[ -z "$msgs" ]]; then
    return 0
  fi

  echo "BLOCKED: PR fails the repository's PR contract via repo-preflight (${GATE_FILE#"$REPO_ROOT/"})." >&2
  while IFS= read -r line; do
    [[ -n "$line" ]] && echo "  - $line" >&2
  done <<<"$msgs"
  return 1
}

# shellcheck disable=SC2329  # false-positive: hook::bash_parse_segments calls check_segment by name, which reaches this
validate_body() {
  local body="$1" has_title="${2:-0}" title="${3:-}" body_file="${4:-}" cli="" delegate_rc=0
  if resolve_standards_cli_to cli && command -v node >/dev/null 2>&1; then
    delegate_preflight_pr "$cli" "$has_title" "$title" "$body" "$body_file" || delegate_rc=$?
    if ((delegate_rc == 0)); then
      return 0
    fi
    if ((delegate_rc == 1)); then
      emit_tel "blocked"
      exit 2
    fi
  fi
  linkage::blocking_problems "$body" && return 0
  linkage::block_message "${GATE_FILE#"$REPO_ROOT/"}"
  emit_tel "blocked"
  exit 2
}

# shellcheck disable=SC2329  # false-positive: hook::bash_parse_segments calls check_segment by name, which reaches this
takes_value() {
  case "$1" in
    --assignee | --base | --body | --body-file | --head | --label | --milestone | \
      --project | --reviewer | --template | --title | --repo | --recover | \
      --add-assignee | --add-label | --add-project | --add-reviewer | \
      --remove-assignee | --remove-label | --remove-project | --remove-reviewer)
      return 0
      ;;
    *) return 1 ;;
  esac
}

# shellcheck disable=SC2329  # false-positive: hook::bash_parse_segments calls check_segment by name, which reaches this
parse_short_cluster() {
  local word="$1" next="$2" have_next="$3"
  local rest="${word#-}" c
  SHORT_KIND="other"
  SHORT_VAL=""
  SHORT_ATE_NEXT=0
  while [[ -n "$rest" ]]; do
    c="${rest:0:1}"
    rest="${rest:1}"
    case "$c" in
      b | F | R | a | B | H | l | m | p | r | T | t)
        if [[ -n "$rest" ]]; then
          SHORT_VAL="$rest"
        elif ((have_next)); then
          SHORT_VAL="$next"
          SHORT_ATE_NEXT=1
        else
          SHORT_KIND="unknown"
          return 0
        fi
        case "$c" in
          b) SHORT_KIND="body" ;;
          F) SHORT_KIND="file" ;;
          R) SHORT_KIND="repo" ;;
          t) SHORT_KIND="title" ;;
          *) SHORT_KIND="other" ;;
        esac
        return 0
        ;;
      d | e | f | w) ;;
      *)
        SHORT_KIND="unknown"
        return 0
        ;;
    esac
  done
  return 0
}

# shellcheck disable=SC2329  # false-positive: hook::bash_parse_segments calls check_segment by name, which reaches this
parse_wrapper_flag() {
  local wrapper="$1" word="$2" next="$3" have_next="$4"
  local rest c
  WRAP_KIND="none"
  WRAP_VAL=""
  WRAP_ATE_NEXT=0

  case "$word" in
    --*)
      case "$wrapper:${word%%=*}" in
        env:--chdir | sudo:--chdir | sudo:--chroot | sudo:--login)
          WRAP_KIND="chdir"
          return 0
          ;;
        env:--split-string) WRAP_KIND="split" ;;
        env:--unset | sudo:--user | sudo:--group | sudo:--host | sudo:--prompt | \
          sudo:--close-from | sudo:--command-timeout | sudo:--other-user | \
          sudo:--role | sudo:--type)
          WRAP_KIND="value"
          ;;
        env:--help | env:--version | sudo:--help | sudo:--version)
          WRAP_KIND="terminal"
          return 0
          ;;
        env:--ignore-environment | env:--null | env:--debug | env:--list-signal-handling | \
          env:--block-signal | env:--default-signal | env:--ignore-signal | \
          sudo:--askpass | sudo:--background | sudo:--bell | sudo:--preserve-env | \
          sudo:--set-home | sudo:--remove-timestamp | sudo:--reset-timestamp | \
          sudo:--non-interactive | sudo:--preserve-groups | sudo:--stdin | \
          sudo:--shell | sudo:--validate)
          return 0
          ;;
        *)
          WRAP_KIND="unknown"
          return 0
          ;;
      esac
      case "$word" in
        *=*) WRAP_VAL="${word#*=}" ;;
        *)
          if ((have_next)); then
            WRAP_VAL="$next"
            WRAP_ATE_NEXT=1
          else
            WRAP_KIND="none"
          fi
          ;;
      esac
      return 0
      ;;
    *) ;;
  esac

  rest="${word#-}"
  while [[ -n "$rest" ]]; do
    c="${rest:0:1}"
    rest="${rest:1}"
    case "$wrapper:$c" in
      env:C | sudo:D | sudo:R | sudo:i)
        WRAP_KIND="chdir"
        return 0
        ;;
      env:S) WRAP_KIND="split" ;;
      env:u | sudo:u | sudo:g | sudo:h | sudo:p | sudo:C | sudo:T | sudo:U | sudo:r | sudo:t)
        WRAP_KIND="value"
        ;;
      sudo:V)
        WRAP_KIND="terminal"
        return 0
        ;;
      command:p | \
        env:i | env:0 | env:v | sudo:A | sudo:B | sudo:b | sudo:E | sudo:H | sudo:K | \
        sudo:k | sudo:n | sudo:P | sudo:S | sudo:s | sudo:v)
        continue
        ;;
      *)
        WRAP_KIND="unknown"
        return 0
        ;;
    esac
    if [[ -n "$rest" ]]; then
      WRAP_VAL="$rest"
    elif ((have_next)); then
      WRAP_VAL="$next"
      WRAP_ATE_NEXT=1
    else
      WRAP_KIND="none"
    fi
    return 0
  done
  return 0
}

# shellcheck disable=SC2329  # false-positive: hook::bash_parse_segments calls this by name
check_segment() {
  local -a w=("$@")
  local n=$# i=0 d k word next have_next bin wrapper split_from reparse qword
  local body_flag="" body_val="" body="" body_file_path=""
  local has_title=0 title_val=""

  if hook::shell_c_operand "$@"; then
    hook::bash_parse_segments "$HOOK_SHELL_C_OPERAND" check_segment
    return 0
  fi

  while ((i < n)) && [[ "${w[i]}" == *=* && "${w[i]}" != -* ]]; do ((i++)); done

  d=$i
  while ((d < n)); do
    case "${w[d]}" in
      command | builtin | eval | -p) ((d++)) ;;
      *) break ;;
    esac
  done
  case "${w[d]:-}" in
    cd | pushd | popd)
      DIR_CHANGED=1
      return 0
      ;;
    *) ;;
  esac
  ((DIR_CHANGED)) && return 0

  while ((i < n)); do
    word="${w[i]}"
    if [[ "$word" == *=* && "$word" != -* ]]; then
      ((i++))
      continue
    fi
    case "${word##*/}" in
      env | command | sudo)
        wrapper="${word##*/}"
        ((i++))
        while ((i < n)); do
          case "${w[i]}" in
            --)
              ((i++))
              break
              ;;
            -*)
              parse_wrapper_flag "$wrapper" "${w[i]}" "${w[i + 1]:-}" "$((i + 1 < n))"
              case "$WRAP_KIND" in
                chdir | terminal) return 0 ;;
                split)
                  split_from=$((i + 1))
                  ((WRAP_ATE_NEXT)) && split_from=$((i + 2))
                  reparse="$WRAP_VAL"
                  for ((k = split_from; k < n; k++)); do
                    printf -v qword '%q' "${w[k]}"
                    reparse+=" $qword"
                  done
                  hook::bash_parse_segments "$reparse" check_segment
                  return 0
                  ;;
                value) ((WRAP_ATE_NEXT)) && ((i++)) ;;
                unknown) return 0 ;;
                *) ;;
              esac
              ((i++))
              ;;
            *=*) ((i++)) ;;
            *) break ;;
          esac
        done
        continue
        ;;
      *) break ;;
    esac
  done

  bin="${w[i]:-}"
  bin="${bin//\\//}"
  bin="${bin##*/}"
  bin="${bin,,}"
  bin="${bin%.exe}"
  [[ "$bin" == "gh" && "${w[i + 1]:-}" == "pr" ]] || return 0
  case "${w[i + 2]:-}" in
    create | new | edit) ;;
    *) return 0 ;;
  esac

  for ((i = i + 3; i < n; i++)); do
    word="${w[i]}"
    next=""
    have_next=0
    ((i + 1 < n)) && {
      next="${w[i + 1]}"
      have_next=1
    }
    case "$word" in
      --) break ;;
      --repo | --repo=*) return 0 ;;
      --body)
        ((have_next)) || return 0
        body_flag="body"
        body_val="$next"
        ((i++))
        ;;
      --body=*)
        body_flag="body"
        body_val="${word#--body=}"
        ;;
      --body-file)
        ((have_next)) || return 0
        body_flag="file"
        body_val="$next"
        ((i++))
        ;;
      --body-file=*)
        body_flag="file"
        body_val="${word#--body-file=}"
        ;;
      --title)
        ((have_next)) || return 0
        has_title=1
        title_val="$next"
        ((i++))
        ;;
      --title=*)
        has_title=1
        title_val="${word#--title=}"
        ;;
      --*)
        if takes_value "$word"; then ((i++)); fi
        ;;
      -?*)
        parse_short_cluster "$word" "$next" "$have_next"
        case "$SHORT_KIND" in
          repo) return 0 ;;
          body | file)
            body_flag="$SHORT_KIND"
            body_val="$SHORT_VAL"
            ;;
          title)
            has_title=1
            title_val="$SHORT_VAL"
            ;;
          *) ;;
        esac
        ((SHORT_ATE_NEXT)) && ((i++))
        ;;
      *) ;;
    esac
  done

  [[ -n "$body_flag" ]] || return 0

  if [[ "$body_flag" == "file" ]]; then
    if [[ "$body_val" == "-" ]]; then
      sole_heredoc_body_to body "$COMMAND" || return 0
      FORM="stdin-heredoc"
    else
      local path="$body_val"
      [[ "$path" == /* || "$path" =~ ^[A-Za-z]:[\\/] ]] || path="${HOOK_CWD:-$REPO_ROOT}/$path"
      [[ -r "$path" && -f "$path" ]] || return 0
      body=$(<"$path") || return 0
      body_file_path="$path"
      FORM="body-file"
    fi
  else
    if is_dynamic "$body_val"; then
      sole_heredoc_body_to body "$body_val" || return 0
      FORM="body-substitution"
    else
      body="$body_val"
      FORM="body-literal"
    fi
  fi

  if ((has_title)) && is_dynamic "$title_val"; then
    has_title=0
    title_val=""
  fi

  validate_body "$body" "$has_title" "$title_val" "$body_file_path"
  return 0
}

hook::bps_user_shell_runs "$COMMAND"
hook::bash_parse_segments "$COMMAND" check_segment

emit_tel "ok"
exit 0
