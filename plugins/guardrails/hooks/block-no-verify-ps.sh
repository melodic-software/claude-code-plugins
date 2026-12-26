# shellcheck shell=bash
# shellcheck disable=SC2154 # false-positive: PS_BLANKED comes from guard-requires.sh loaded by block-no-verify.sh

[[ -n "${_BNV_PS_LOADED:-}" ]] && return 0
_BNV_PS_LOADED=1

ps_tokens() {
  local s="$1"
  PS_TOK=()
  while :; do
    s="${s#"${s%%[![:space:]]*}"}"
    [[ -n "$s" ]] || break
    if [[ "$s" =~ ^(\'[^\']*\'|\"[^\"]*\")(.*)$ ]] || [[ "$s" =~ ^([\;\|\{\}\(\)])(.*)$ ]] ||
      [[ "$s" =~ ^([^[:space:]\;\|\{\}\(\)]+)(.*)$ ]]; then
      PS_TOK+=("${BASH_REMATCH[1]}")
      s="${BASH_REMATCH[2]}"
    else
      break
    fi
  done
}

ps_write_check() {
  local text="${1//$'\r'/ }" t
  local -a st=()
  text="${text//$'\n'/ ; }"
  ps_tokens "$text"
  for t in ${PS_TOK[@]+"${PS_TOK[@]}"} ';'; do
    case "$t" in
      ';' | '|' | '{' | '}' | '(' | ')' | '&&' | '||')
        ((${#st[@]})) && ps_statement "${st[@]}"
        st=()
        ;;
      *) st+=("$t") ;;
    esac
  done
  return 0
}

ps_statement() {
  local -a a=("$@") pos=() paths=() names=() values=()
  local i t n cmd want="" dest="" p blanket=""
  local redir_re='^[0-9*]?[>][>]?$' redir_to_re='^[0-9*]?[>][>]?([^&].*)$' redir_any_re='^[0-9*]?[>]'
  for ((i = 0; i < ${#a[@]}; i++)); do
    t="${a[i]}"
    if [[ "$t" =~ $redir_re ]]; then
      p="${a[i + 1]-}"
      write_target "${p//[\'\"]/}"
    elif [[ "$t" =~ $redir_to_re ]]; then
      p="${BASH_REMATCH[1]}"
      write_target "${p//[\'\"]/}"
    fi
  done
  [[ "${a[0]}" == '&' || "${a[0]}" == '.' ]] && a=("${a[@]:1}")
  ((${#a[@]})) || return 0
  cmd="${a[0]//[\'\"]/}"
  cmd="${cmd##*[\\/]}"
  cmd="${cmd,,}"
  cmd="${cmd%.exe}"
  opaque_writer_check "$cmd"
  for ((i = 1; i < ${#a[@]}; i++)); do
    t="${a[i]//[\'\"]/}"
    [[ "$t" =~ $redir_any_re ]] && {
      [[ "$t" =~ $redir_re ]] && ((i++))
      continue
    }
    if [[ -z "$want" ]]; then
      if ! [[ "$t" =~ ^-([A-Za-z]+)(:(.*))?$ ]]; then
        pos+=("$t")
        continue
      fi
      n="${BASH_REMATCH[1],,}"
      case "$n" in
        pa* | li* | lp | ps* | fi | fil | filep*) want=path ;;
        des*) want=dest ;;
        na*) want=name ;;
        ta* | va*) want=value ;;
        en* | it* | ty* | del* | wi* | st* | filt* | inc* | exc* | cr*) want=skip ;;
        rec*) blanket=--blanket ;;
        *) ;;
      esac
      [[ -n "$want" && -n "${BASH_REMATCH[2]}" ]] || continue
      t="${BASH_REMATCH[3]}"
    fi
    case "$want" in
      path) paths+=("$t") ;;
      dest) dest="$t" ;;
      name) names+=("$t") ;;
      value) values+=("$t") ;;
      *) ;;
    esac
    want=""
  done
  case "$cmd" in
    set-location | sl | cd | chdir | push-location | pushd)
      p="${paths[0]:-${pos[0]:-}}"
      [[ -n "$p" ]] && cd_track "$p"
      ;;
    set-content | sc | add-content | ac | out-file | tee-object | tee)
      for p in ${paths[@]+"${paths[@]}"} "${pos[0]:-}"; do write_target "$p"; done
      ;;
    new-item | ni | mkdir | md)
      for p in ${paths[@]+"${paths[@]}"} ${pos[@]+"${pos[@]}"} ${values[@]+"${values[@]}"}; do write_target "$p"; done
      for t in ${names[@]+"${names[@]}"}; do
        write_target "$t"
        for p in ${paths[@]+"${paths[@]}"}; do write_target "$p/$t"; done
      done
      ;;
    copy-item | copy | cp | cpi | move-item | move | mv | mi)
      p="${paths[0]:-${pos[0]:-}}"
      [[ -n "$dest" ]] || { ((${#paths[@]})) && dest="${pos[0]:-}" || dest="${pos[1]:-}"; }
      [[ -n "$dest" ]] && write_dir_target ${blanket:+"$blanket"} "$dest" ${p:+"$p"}
      ;;
    *) ;;
  esac
  return 0
}

ps_env_sets_hook_config() {
  local lc="${1,,}" scan head q=$'[\'"]?' sev
  [[ "$lc" == *git_config_* || "$lc" == *git_template_dir* || "$lc" == *env:*home* ]] || return 1
  ps::blank_herestrings "$1"
  ps::blank_quoted_spans_to scan "$PS_BLANKED"
  scan="${scan,,}"
  local runs_git=0
  [[ "$scan" =~ (^|[^[:alnum:]_.-])git(\.exe)?([[:space:]]|$) ]] && runs_git=1
  head='\$(\{env:|env:)(home|xdg_config_home|git_template_dir)\}?[[:space:]]*='
  [[ "$scan" =~ $head ]] && ((runs_git)) && return 0
  ps_env_config_values_judge "$scan" "$lc" && return 0
  head='\$(\{env:|env:)git_config_(global|system)\}?[[:space:]]*='
  if ((runs_git)) && [[ "$scan" =~ $head && "$lc" =~ ${head}[[:space:]]*${q}([^\'\"\;[:space:]]*) ]]; then
    [[ "${BASH_REMATCH[3]}" != /dev/null ]] && return 0
  fi
  [[ "$scan" == *setenvironmentvariable* ]] || return 1
  sev=$'setenvironmentvariable\\([[:space:]]*[\'"]git_'
  if [[ "$lc" =~ ${sev}config_key_[0-9]+[\'\"][[:space:]]*,[[:space:]]*[\'\"]([^\'\"]*)[\'\"] ]]; then
    [[ "${BASH_REMATCH[1]}" == *[\$\`]* ]] && return 0
    hook_config_pair "${BASH_REMATCH[1]}" "?" && return 0
  fi
  if [[ "$lc" =~ ${sev}config_parameters[\'\"][[:space:]]*,[[:space:]]*\"([^\"]*)\" ]]; then
    config_params_judge "${BASH_REMATCH[1]}" && return 0
  fi
  ((runs_git)) && [[ "$lc" =~ ${sev}(config_global|config_system|template_dir)[\'\"] ]]
}

ps_env_config_values_judge() {
  local scan="$1" rest="$2" n v k
  local -A ps_keys=() ps_vals=()
  local re=$'\\$(\\{env:|env:)git_config_(key|value)_([0-9]+)\\}?[[:space:]]*=[[:space:]]*(\'([^\']*)\'|"([^"]*)"|([^;[:space:]]*))'
  local pre=$'\\$(\\{env:|env:)git_config_parameters\\}?[[:space:]]*=[[:space:]]*("([^"]*)"|\'(([^\']|\'\')*)\'|([^;[:space:]]*))'
  if [[ "$scan" =~ \$(\{env:|env:)git_config_parameters && "$rest" =~ $pre ]]; then
    v="${BASH_REMATCH[3]}${BASH_REMATCH[4]//\'\'/\'}${BASH_REMATCH[6]}"
    config_params_judge "$v" && return 0
  fi
  [[ "$scan" =~ \$(\{env:|env:)git_config_key_ ]] || return 1
  while [[ "$rest" =~ $re ]]; do
    v="${BASH_REMATCH[5]}${BASH_REMATCH[6]}${BASH_REMATCH[7]}"
    if [[ "${BASH_REMATCH[2]}" == key ]]; then
      ps_keys[${BASH_REMATCH[3]}]="$v"
    else
      ps_vals[${BASH_REMATCH[3]}]="$v"
    fi
    rest="${rest#*"${BASH_REMATCH[0]}"}"
  done
  for n in "${!ps_keys[@]}"; do
    k="${ps_keys[$n]}"
    [[ "$k" == *[\$\`]* ]] && return 0
    hook_config_pair "$k" "${ps_vals[$n]-?}" && return 0
  done
  return 1
}
