# shellcheck shell=bash
# shellcheck disable=SC2034,SC2154 # false-positive: GHPOST_* results are read by the sourcing guard; HOOK_* globals come from hook-bash-parse.sh / hook-shell-words.sh

[[ -n "${_GUARDRAILS_GHPOST_LOADED:-}" ]] && return 0
_GUARDRAILS_GHPOST_LOADED=1

GHPOST_MAX_READ=1048576
_GHPOST_LONG_VALUE_RE='^--((add|remove)-(assignee|blocked-by|blocking|label|project|reviewer|sub-issue)|assignee|attach|base|blocked-by|blocking|body|body-file|cache|category|discussion-category|duplicate-of|field|head|header|hostname|input|jq|label|method|milestone|notes|notes-file|notes-start-tag|parent|preview|project|raw-field|reason|recover|repo|reviewer|tag|target|template|title|type)$'

ghpost::read_to() {
  local -n __ghp_dest="$1"
  local p="$2"
  __ghp_dest=""
  case "$p" in
    - | /dev/stdin | /dev/fd/0) return 1 ;;
    \~) p="$HOME" ;;
    \~/*) p="$HOME/${p#\~/}" ;;
    /* | [A-Za-z]:[\\/]*) ;;
    *) p="$GHPOST_CWD/$p" ;;
  esac
  [[ -f "$p" && -r "$p" ]] || return 1
  IFS= read -r -N "$GHPOST_MAX_READ" __ghp_dest <"$p"
  return 0
}

ghpost::reset() {
  GHPOST_POST=""
  GHPOST_TEXTS=()
  GHPOST_ATTACH=()
  GHPOST_FILES=()
  GHPOST_STDIN=0
  GHPOST_SUBST=0
  GHPOST_WRITES=0
  GHPOST_WTARGETS=()
  GHPOST_AUX_TEXTS=()
  GHPOST_AUX_FILES=()
  GHPOST_BODY=()
  GHPOST_BODY_SRC=()
  GHPOST_BODY_KIND=()
  GHPOST_SEG_FORM=()
  GHPOST_SEG_START=()
  GHPOST_SEG_LEN=()
  GHPOST_SEG_REPO=()
  GHPOST_SEG_HD=()
  GHPOST_HD_SEEN=0
  GHPOST_HD_PREV=""
  GHPOST_HD_CUR=""
  GHPOST_DEPTH=0
  GHPOST_PATHS_READ=0
}

ghpost::_lead_to() {
  local -n __ghp_lead="$1"
  local cmd=0
  shift
  __ghp_lead=0
  while (($#)); do
    if ((cmd)) && [[ "$1" == -[!-]* && "$1" == *[vV]* ]]; then
      __ghp_lead=$((__ghp_lead + $#))
      return 0
    fi
    [[ "$1" == -* ]] || cmd=0
    case "$1" in
      command) cmd=1 ;;
      '{' | '}' | '!' | then | do | else | elif | if | while | until | builtin | time | exec | nohup | sudo | doas | env | nice | timeout | --) ;;
      -u | -g | -C | -D)
        if (($# > 1)); then
          shift
          __ghp_lead=$((__ghp_lead + 1))
        fi
        ;;
      -* | [0-9]*) ;;
      *) [[ "$1" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]] || return 0 ;;
    esac
    shift
    __ghp_lead=$((__ghp_lead + 1))
  done
}

ghpost::_identity_producer() {
  local name w lead
  ghpost::_lead_to lead "$@"
  shift "$lead"
  (($#)) || return 1
  ghpost::_cmd_name_to name "$1"
  shift
  case "$name" in
    cat)
      for w in "$@"; do [[ "$w" == - ]] || return 1; done
      ;;
    envsubst)
      for w in "$@"; do [[ "$w" != -* ]] || return 1; done
      ;;
    tee) ;;
    *) return 1 ;;
  esac
}

ghpost::_heredoc_tie() {
  local j n=0 d="" out=0 in=0 late=0 fd
  for ((j = 0; j < ${#HOOK_SEG_REDIR_OP[@]}; j++)); do
    fd="${HOOK_SEG_REDIR_FD[j]}"
    case "${HOOK_SEG_REDIR_OP[j]}" in
      '<<' | '<<-')
        n=$((n + 1))
        late=0
        d="${HOOK_SEG_REDIR_TARGET[j]}"
        ;;
      '>' | '>>' | '>|') [[ "${fd:-1}" == 1 ]] && out=1 ;;
      '>&') [[ "${fd:-1}" == 1 && "${HOOK_SEG_REDIR_TARGET[j]}" != 1 ]] && out=1 ;;
      '<' | '<<<' | '<>') [[ "${fd:-0}" == 0 ]] && in=1 late=1 ;;
      '<&') [[ "${fd:-0}" == 0 && "${HOOK_SEG_REDIR_TARGET[j]}" != 0 ]] && in=1 late=1 ;;
      *) ;;
    esac
  done
  if ((GHPOST_DEPTH)); then
    ((n)) && GHPOST_HD_CUR="?"
    return 0
  fi
  case "$n" in
    0)
      GHPOST_HD_CUR="$GHPOST_HD_PREV"
      ((in)) && GHPOST_HD_CUR=""
      ;;
    1)
      GHPOST_HD_CUR="$GHPOST_HD_SEEN:$d"
      ((late)) && GHPOST_HD_CUR=""
      ;;
    *) GHPOST_HD_CUR="?" ;;
  esac
  GHPOST_HD_PREV=""
  ((n == 1 && ! out && ! late)) && ghpost::_identity_producer "$@" && GHPOST_HD_PREV="$GHPOST_HD_CUR"
  GHPOST_HD_SEEN=$((GHPOST_HD_SEEN + n))
}

ghpost::file_operand() {
  case "$1" in
    - | /dev/stdin | /dev/fd/0) GHPOST_STDIN=1 ;;
    ?*) GHPOST_FILES+=("$1") ;;
    *) ;;
  esac
}

ghpost::at_operand() {
  [[ "$1" == @* ]] && ghpost::file_operand "${1#@}"
  return 0
}

ghpost::_cmd_name_to() {
  local -n __ghp_name="$1"
  __ghp_name="${2##*/}"
  __ghp_name="${__ghp_name##*\\}"
  __ghp_name="${__ghp_name,,}"
  __ghp_name="${__ghp_name%.exe}"
}

ghpost::is_mutation() {
  local mark="$1" t f c
  shift
  for t in "$@"; do
    [[ "${t,,}" == *mutation* ]] && return 0
  done
  for f in ${GHPOST_FILES[@]+"${GHPOST_FILES[@]:mark}"}; do
    ghpost::read_to c "$f" && [[ "${c,,}" == *mutation* ]] && return 0
  done
  ((GHPOST_STDIN)) && [[ "${GHPOST_COMMAND,,}" == *mutation* ]]
}

# Invariant: after this, every word before "--" carries at most one value-taking short flag, and it leads the word.
ghpost::_split_shorts() {
  local form="$1" values w run lead
  shift
  GHPOST_ARGV=()
  GHPOST_OPTC=$#
  case "$form" in
    gh-release-*) values=FRnt ;;
    gh-discussion-*) values=FRbclt ;;
    gh-*-create | gh-*-new) values=BFHRTablmprt ;;
    gh-*-edit) values=BFRbmt ;;
    gh-*-close | gh-*-reopen) values=Rcr ;;
    gh-*-comment | gh-*-review) values=FRb ;;
    gh-api) values=FHXfpqt ;;
    *)
      GHPOST_ARGV=("$@")
      return 0
      ;;
  esac
  while (($#)); do
    w="$1"
    shift
    if [[ "$w" == -- ]]; then
      GHPOST_OPTC=${#GHPOST_ARGV[@]}
      GHPOST_ARGV+=("$w" "$@")
      return 0
    fi
    if [[ "$w" =~ ^-([A-Za-z]+) ]]; then
      run="${BASH_REMATCH[1]}"
      lead="${run%%["$values"]*}"
      if [[ -n "$lead" && "$lead" != "$run" ]]; then
        GHPOST_ARGV+=("-$lead")
        w="-${w:${#lead}+1}"
      fi
      [[ "$w" == -F=?* ]] && w="-F${w#-F=}"
      GHPOST_ARGV+=("$w")
      [[ "$lead" != "$run" && ${#w} -eq 2 ]] || continue
    else
      GHPOST_ARGV+=("$w")
      [[ "$w" =~ $_GHPOST_LONG_VALUE_RE || ("$w" == --comment && "$form" =~ -(close|reopen)$) ]] || continue
    fi
    (($#)) && GHPOST_ARGV+=("$1") && shift
  done
  GHPOST_OPTC=${#GHPOST_ARGV[@]}
}

ghpost::gh_body() {
  local a
  while (($#)); do
    a="$1"
    shift
    case "$a" in
      -F | --body-file) ghpost::file_operand "${1-}" && shift ;;
      --body-file=*) ghpost::file_operand "${a#--body-file=}" ;;
      -F?*) ghpost::file_operand "${a#-F}" ;;
      *) ;;
    esac
  done
}

ghpost::gh_has_comment() {
  local a
  for a in "$@"; do
    [[ "$a" == --comment || "$a" == --comment=* || "$a" == -c* ]] && return 0
  done
  return 1
}

ghpost::gh_release() {
  local a pos=0 text=0 flags=1
  GHPOST_WORDS=()
  while (($#)); do
    a="$1"
    shift
    if ((flags)); then
      case "$a" in
        --) flags=0 ;;
        -F | --notes-file) ghpost::file_operand "${1-}" && text=1 ;;
        --notes-file=*) ghpost::file_operand "${a#--notes-file=}" && text=1 ;;
        -F?*) ghpost::file_operand "${a#-F}" && text=1 ;;
        -n* | -t* | --notes | --notes=* | --title | --title=*) text=1 ;;
        *) ;;
      esac
      if [[ "$a" == -* ]]; then
        GHPOST_WORDS+=("$a")
        case "$a" in
          -F | --notes-file | -n | --notes | -t | --title | -R | --repo | --target | --discussion-category | --notes-start-tag)
            (($#)) && GHPOST_WORDS+=("$1") && shift
            ;;
          *) ;;
        esac
        continue
      fi
    fi
    if ((pos++)); then
      text=1
      if [[ "$GHPOST_TOOL" != PowerShell ]] && ghpost::_literal_operand "$a"; then
        GHPOST_ATTACH+=("$a")
      else
        GHPOST_WORDS+=("$a")
      fi
    else
      GHPOST_WORDS+=("$a")
    fi
  done
  ((text))
}

ghpost::gh_artifact_body() {
  local a pos=0 flags=1
  while (($#)); do
    a="$1"
    shift
    if ((flags)); then
      case "$a" in
        --) flags=0 && continue ;;
        -F | --body-file) ghpost::file_operand "${1-}" && shift && continue ;;
        --body-file=*) ghpost::file_operand "${a#--body-file=}" && continue ;;
        -F?*) ghpost::file_operand "${a#-F}" && continue ;;
        -R | --repo | -b | --body | --name | --commit | --type | --restore-version | --attach | --pr | --issue)
          (($#)) && shift
          continue
          ;;
        -*) continue ;;
        *) ;;
      esac
    fi
    if ((pos >= 1)) && [[ ! "$a" =~ ^[0-9]+$ && ! "$a" =~ ^https?:// ]]; then
      ghpost::file_operand "${a%%#*}"
    fi
    ((++pos))
  done
}

ghpost::gh_api() {
  local a v method="" endpoint="" writes=0 mark=${#GHPOST_FILES[@]} stdin0=$GHPOST_STDIN
  local -a vals=()
  while (($#)); do
    a="$1"
    shift
    v=""
    case "$a" in
      -X | --method) method="${1-}" && shift && continue ;;
      --method=*) method="${a#--method=}" && continue ;;
      -X?*) method="${a#-X}" && continue ;;
      -F | --field) v="${1-}" && shift ;;
      --field=*) v="${a#--field=}" ;;
      -F?*) v="${a#-F}" ;;
      -f | --raw-field)
        vals+=("${1-}")
        shift
        writes=1
        continue
        ;;
      --raw-field=*) vals+=("${a#--raw-field=}") && writes=1 && continue ;;
      -f?*) vals+=("${a#-f}") && writes=1 && continue ;;
      --input)
        ghpost::file_operand "${1-}"
        shift
        writes=1
        continue
        ;;
      --input=*) ghpost::file_operand "${a#--input=}" && writes=1 && continue ;;
      -H | --header | -q | --jq | -t | --template | --hostname | --cache | -p | --preview) shift && continue ;;
      -*) continue ;;
      *)
        [[ -z "$endpoint" ]] && endpoint="$a"
        continue
        ;;
    esac
    writes=1
    vals+=("$v")
    ghpost::at_operand "${v#*=}"
  done
  case "${method^^}" in
    "") ;;
    GET | HEAD) writes=0 ;;
    *) writes=1 ;;
  esac
  if ((writes)) && [[ "${endpoint#/}" == graphql ]]; then
    ghpost::is_mutation "$mark" ${vals[@]+"${vals[@]}"} || writes=0
  fi
  ((writes)) && return 0
  GHPOST_FILES=("${GHPOST_FILES[@]:0:mark}")
  GHPOST_STDIN=$stdin0
  return 1
}

ghpost::curl() {
  local a v github=0 graphql=0 data=0 get=0 mark=${#GHPOST_FILES[@]} stdin0=$GHPOST_STDIN
  local -a vals=()
  local re_gh='(^|[/.@])api\.github\.com|/api/v3(/|$)|/api/graphql'
  while (($#)); do
    a="$1"
    shift
    v=""
    if [[ "$a" =~ ^-[A-Za-z]{2,}$ ]]; then
      local k
      for ((k = 1; k < ${#a}; k++)); do
        case "${a:k:1}" in
          G) get=1 ;;
          d | F | T)
            a="-${a:k}"
            break
            ;;
          *) ;;
        esac
      done
    fi
    case "$a" in
      -d | --data | --data-ascii | --data-binary | --json | --data-urlencode | --expand-data) v="${1-}" && shift ;;
      --data=* | --data-ascii=* | --data-binary=* | --json=* | --data-urlencode=* | --expand-data=*) v="${a#*=}" ;;
      -d?*) v="${a#-d}" ;;
      --data-raw | --form-string) vals+=("${1-}") && shift && data=1 && continue ;;
      --data-raw=* | --form-string=*) vals+=("${a#*=}") && data=1 && continue ;;
      -F | --form)
        v="${1-}"
        shift
        vals+=("$v")
        data=1
        v="${v#*=}"
        [[ "$v" == '<'* ]] && v="@${v#<}"
        ghpost::at_operand "${v%%;*}"
        continue
        ;;
      -T | --upload-file) ghpost::file_operand "${1-}" && shift && data=1 && continue ;;
      --upload-file=*) ghpost::file_operand "${a#*=}" && data=1 && continue ;;
      -G | --get) get=1 && continue ;;
      *)
        [[ "$a" =~ $re_gh ]] && github=1
        [[ "$a" == */graphql* ]] && graphql=1
        continue
        ;;
    esac
    data=1
    vals+=("$v")
    [[ "$v" != @* && "$v" =~ ^[^=@]*@ ]] && v="@${v#*@}"
    ghpost::at_operand "$v"
  done
  if ((github && data && ! get)) && { ((! graphql)) || ghpost::is_mutation "$mark" ${vals[@]+"${vals[@]}"}; }; then
    return 0
  fi
  GHPOST_FILES=("${GHPOST_FILES[@]:0:mark}")
  GHPOST_STDIN=$stdin0
  return 1
}

ghpost::_wrapper() {
  local -a w=("$@")
  local i=0 b
  ghpost::_cmd_name_to b "$1"
  case "$b" in
    bash | sh | zsh | dash | ksh | mksh)
      i=1
      while [[ "${w[i]-}" == -* ]]; do ((i++)); done
      [[ "${w[i]-}" == *.sh ]] || return 1
      ;;
    *.sh) ;;
    *) return 1 ;;
  esac
  for ((i++; i < ${#w[@]}; i++)); do
    if [[ "${w[i]}" == -- ]]; then
      GHPOST_WRAP_AT=$((i + 1))
      return 0
    fi
  done
  return 1
}

ghpost::_literal_operand() {
  [[ "$1" != *[\$\`\{*?[]* ]]
}

ghpost::segment() {
  local j cmd form="" seg_repo="" words=0
  ghpost::_heredoc_tie "$@"
  for ((j = 0; j < ${#HOOK_SEG_REDIR_OP[@]}; j++)); do
    ((${HOOK_SEG_REDIR_OPAQUE[j]:-0})) && continue
    case "${HOOK_SEG_REDIR_OP[j]}" in
      '<') GHPOST_AUX_FILES+=("${HOOK_SEG_REDIR_TARGET[j]}") ;;
      '>' | '>>' | '>|' | '<>')
        [[ "${HOOK_SEG_REDIR_TARGET[j]}" =~ ^/dev/(null|stdout|stderr|tty|fd/[0-9]+)$ ]] ||
          GHPOST_WTARGETS+=("${HOOK_SEG_REDIR_TARGET[j]}")
        ;;
      '<<<') GHPOST_AUX_TEXTS+=("${HOOK_SEG_REDIR_TARGET[j]}") ;;
      *) ;;
    esac
  done
  if hook::shell_c_operand "$@"; then
    GHPOST_DEPTH=$((GHPOST_DEPTH + 1))
    hook::bash_parse_segments "$HOOK_SHELL_C_OPERAND" ghpost::segment
    GHPOST_DEPTH=$((GHPOST_DEPTH - 1))
    return 0
  fi
  ghpost::_lead_to j "$@"
  shift "$j"
  (($#)) || return 0
  if ghpost::_wrapper "$@"; then
    shift "$GHPOST_WRAP_AT"
    local -a inner=() HOOK_SEG_REDIR_OP=() HOOK_SEG_REDIR_FD=() HOOK_SEG_REDIR_TARGET=()
    local -a HOOK_SEG_REDIR_QUOTED=() HOOK_SEG_REDIR_OPAQUE=()
    for j in "$@" +++; do
      if [[ "$j" != +++ ]]; then
        inner+=("$j")
        continue
      fi
      if ((${#inner[@]})); then
        GHPOST_DEPTH=$((GHPOST_DEPTH + 1))
        ghpost::segment "${inner[@]}"
        GHPOST_DEPTH=$((GHPOST_DEPTH - 1))
      fi
      inner=()
    done
    return 0
  fi
  ghpost::_cmd_name_to cmd "$1"
  shift
  case "$cmd" in
    eval)
      GHPOST_DEPTH=$((GHPOST_DEPTH + 1))
      hook::bash_parse_segments "$*" ghpost::segment
      GHPOST_DEPTH=$((GHPOST_DEPTH - 1))
      return 0
      ;;
    cp | mv | ln | install | rsync | tee)
      GHPOST_WTARGETS+=("$cmd")
      for j in "$@"; do
        [[ "$j" == -* ]] || GHPOST_AUX_FILES+=("$j")
      done
      return 0
      ;;
    cat | type | get-content | gc)
      for j in "$@"; do
        [[ "$j" == -* ]] || GHPOST_AUX_FILES+=("$j")
      done
      return 0
      ;;
    gh)
      case "${1-}" in
        pr | issue | pr-artifact | discussion | release)
          local group="$1"
          shift
          while [[ "${1-}" == -R || "${1-}" == --repo ]]; do
            shift
            seg_repo="${1-}"
            (($#)) && shift
          done
          case "${1-}" in
            --repo=*) seg_repo="${1#--repo=}" && shift ;;
            -R?*) seg_repo="${1#-R}" && shift ;;
            *) ;;
          esac
          if (($#)); then
            ghpost::_split_shorts "gh-$group-$1" "${@:2}"
            set -- "$1" ${GHPOST_ARGV[@]+"${GHPOST_ARGV[@]}"}
          fi
          case "$group:${1-}" in
            pr:comment | pr:review | pr:create | pr:new | pr:edit | issue:comment | issue:create | issue:new | issue:edit | discussion:comment | discussion:create | discussion:edit)
              form="gh-$group-$1"
              ghpost::gh_body "${@:2:GHPOST_OPTC}"
              ;;
            pr:close | pr:reopen | issue:close | issue:reopen)
              ghpost::gh_has_comment "${@:2:GHPOST_OPTC}" && form="gh-$group-$1"
              ;;
            release:create | release:new | release:edit)
              ghpost::gh_release "${@:2}" && form="gh-release-$1" words=1
              ;;
            issue:artifact)
              case "${2-}" in
                create | new | edit)
                  form="gh-issue-artifact-$2"
                  ghpost::gh_artifact_body "${@:3}"
                  ;;
                *) ;;
              esac
              ;;
            pr-artifact:publish | pr-artifact:edit)
              form="gh-pr-artifact-$1"
              ghpost::gh_artifact_body "${@:2}"
              ;;
            *) ;;
          esac
          ;;
        api)
          ghpost::_split_shorts gh-api "${@:2}"
          set -- "$1" ${GHPOST_ARGV[@]+"${GHPOST_ARGV[@]}"}
          ghpost::gh_api "${@:2}" && form="gh-api"
          ;;
        *) ;;
      esac
      ;;
    gh_pr_artifact_publish)
      form="gh-pr-artifact-publish"
      ghpost::gh_artifact_body "$@"
      ;;
    gh_issue_artifact_publish)
      form="gh-issue-artifact-create"
      ghpost::gh_artifact_body "$@"
      ;;
    curl) ghpost::curl "$@" && form="curl" ;;
    *) ;;
  esac
  [[ -n "$form" ]] || return 0
  ((words)) && set -- "$1" ${GHPOST_WORDS[@]+"${GHPOST_WORDS[@]}"}
  [[ -n "$GHPOST_POST" ]] || GHPOST_POST="$form"
  local w rest skip=0 attach=0 prev="" before cap=0 seg_start=${#GHPOST_TEXTS[@]}
  local re_sub='(\$\(|`)(cat[[:space:]]+|<[[:space:]]*)([^)`]*)'
  [[ "$GHPOST_TOOL" != PowerShell ]] && [[ "$form" == gh-pr-* || "$form" == gh-issue-* || "$form" == gh-discussion-* ]] && cap=1
  for w in "$@"; do
    before="$prev"
    prev="$w"
    [[ "$w" == *'$'* ]] && GHPOST_SUBST=1
    rest="$w"
    while [[ "$rest" =~ $re_sub ]]; do
      rest="${rest#*"${BASH_REMATCH[0]}"}"
      for j in ${BASH_REMATCH[3]}; do
        [[ "$j" == -* ]] || GHPOST_FILES+=("${j//[\"\']/}")
      done
    done
    if ((skip)); then
      skip=0
      continue
    fi
    if [[ "$form" == curl || "$form" == gh-api ]]; then
      case "$w" in
        -H | --header)
          skip=1
          continue
          ;;
        --header=*) continue ;;
        *) ;;
      esac
    fi
    if ((cap)); then
      if ((attach)); then
        attach=0
        if ghpost::_literal_operand "$w"; then
          GHPOST_ATTACH+=("$w")
          continue
        fi
      elif [[ "$before" != -* || "$before" == - || "$before" == *=* ]]; then
        case "$w" in
          --attach) attach=1 ;;
          --attach=*)
            if ghpost::_literal_operand "$before" && ghpost::_literal_operand "${w#--attach=}"; then
              GHPOST_ATTACH+=("${w#--attach=}")
              continue
            fi
            ;;
          *) ;;
        esac
      fi
    fi
    GHPOST_TEXTS+=("$w")
  done
  GHPOST_SEG_FORM+=("$form")
  GHPOST_SEG_START+=("$seg_start")
  GHPOST_SEG_LEN+=($((${#GHPOST_TEXTS[@]} - seg_start)))
  GHPOST_SEG_REPO+=("$seg_repo")
  GHPOST_SEG_HD+=("$GHPOST_HD_CUR")
  return 0
}

ghpost::collect() {
  ghpost::reset
  GHPOST_COMMAND="$1"
  GHPOST_CWD="${2:-$PWD}"
  GHPOST_TOOL="${3:-Bash}"
  if [[ "$GHPOST_TOOL" == PowerShell ]]; then
    guard::ps_parse_segments "$1" "$1" ghpost::segment
  else
    hook::bash_parse_segments "$1" ghpost::segment
  fi
}

ghpost::_add() {
  GHPOST_BODY_KIND+=("$1")
  GHPOST_BODY_SRC+=("$2")
  GHPOST_BODY+=("$3")
}

ghpost::bodies() {
  local f c
  GHPOST_BODY=()
  GHPOST_BODY_SRC=()
  GHPOST_BODY_KIND=()
  ((${#GHPOST_FILES[@]} && ${#GHPOST_WTARGETS[@]})) && GHPOST_WRITES=1
  for f in ${GHPOST_FILES[@]+"${GHPOST_FILES[@]}"}; do
    if ghpost::read_to c "$f"; then
      ghpost::_add file "$f" "$c"
    else
      GHPOST_WRITES=1
    fi
  done
  local -a files=()
  GHPOST_WHOLE=0
  if ((GHPOST_STDIN || GHPOST_SUBST || GHPOST_WRITES)) || [[ "$GHPOST_TOOL" == PowerShell ]]; then
    GHPOST_WHOLE=1
    ghpost::_add command "" "$GHPOST_COMMAND"
  fi
  for c in ${GHPOST_TEXTS[@]+"${GHPOST_TEXTS[@]}"}; do ghpost::_add word "" "$c"; done
  for c in ${GHPOST_ATTACH[@]+"${GHPOST_ATTACH[@]}"}; do ghpost::_add attach "" "$c"; done
  if ((GHPOST_WHOLE)); then
    for c in ${GHPOST_AUX_TEXTS[@]+"${GHPOST_AUX_TEXTS[@]}"}; do ghpost::_add aux "" "$c"; done
  fi
  if ((GHPOST_WHOLE)) || [[ "$GHPOST_COMMAND" == *'`'* ]]; then
    files=(${GHPOST_AUX_FILES[@]+"${GHPOST_AUX_FILES[@]}"})
  fi
  for f in ${files[@]+"${files[@]}"}; do
    ghpost::read_to c "$f" && ghpost::_add aux "$f" "$c"
  done
  return 0
}

ghpost::heredocs() {
  GHPOST_HEREDOCS=()
  ((${GHPOST_WHOLE:-0})) || return 0
  hook::_c_locale ghpost::_heredocs_c
}
ghpost::_heredocs_c() {
  local e s t
  for e in ${HOOK_HEREDOC_BODIES[@]+"${HOOK_HEREDOC_BODIES[@]}"}; do
    s="${e%% *}"
    e="${e#* }"
    t="${e%% *}"
    GHPOST_HEREDOCS+=("${GHPOST_COMMAND:s:t-s}")
  done
}
