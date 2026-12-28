# shellcheck shell=bash
# shellcheck disable=SC2034,SC2154 # false-positive: GHPOST_* results are read by the sourcing guard; HOOK_* globals come from hook-bash-parse.sh / hook-shell-words.sh

[[ -n "${_GUARDRAILS_GHPOST_LOADED:-}" ]] && return 0
_GUARDRAILS_GHPOST_LOADED=1

GHPOST_MAX_READ=1048576
_GHPOST_LONG_VALUE_RE='^--((add|remove)-(assignee|blocked-by|blocking|label|project|reviewer|sub-issue)|after|app|assignee|attach|author|author-email|base|blocked-by|blocking|body|body-file|cache|category|commit|desc|discussion-category|duplicate-of|field|head|header|hostname|input|issue|jq|json|label|limit|match-head-commit|mention|method|milestone|name|notes|notes-file|notes-start-tag|order|parent|pr|preview|project|raw-field|reason|recover|repo|restore-version|reviewer|search|sort|state|subject|tag|target|template|title|type)$'
_GHPOST_SHORT_VALUES='^gh-(pr|issue|discussion|release)-(list|ls)$:ABFHLORSaclmqst ^gh-release-:FRnt ^gh-discussion-:FRbclt ^gh-(issue-artifact$|pr-artifact-):FRb ^gh-(pr|issue)-(create|new)$:BFHRTablmprt ^gh-(pr|issue)-edit$:BFRbmt ^gh-(pr|issue)-(close|reopen)$:Rcr ^gh-(pr|issue)-(comment|review)$:FRb ^gh-pr-(merge|revert)$:AFRbt ^gh-api$:FHXfpqt'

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
  GHPOST_TEXT_ROLE=()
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

# Invariant: GHPOST_ARG_ROLE names each GHPOST_ARGV entry opt, val or pos, and no short opt entry carries its value.
ghpost::_split_shorts() {
  local form="$1" values="" w entry run lead takes
  shift
  GHPOST_ARGV=()
  GHPOST_ARG_ROLE=()
  for entry in $_GHPOST_SHORT_VALUES; do
    [[ "$form" =~ ${entry%:*} ]] && values="${entry##*:}" && break
  done
  if [[ -z "$values" ]]; then
    GHPOST_ARGV=("$@")
    return 0
  fi
  while (($#)); do
    w="$1"
    shift
    takes=0
    case "$w" in
      --)
        ghpost::_arg opt "$w"
        for w in "$@"; do ghpost::_arg pos "$w"; done
        return 0
        ;;
      --*)
        ghpost::_arg opt "$w"
        [[ "$w" =~ $_GHPOST_LONG_VALUE_RE || ("$w" == --comment && "$form" =~ -(close|reopen)$) ]] && takes=1
        ;;
      -?*)
        run=""
        [[ "$w" =~ ^-([A-Za-z]+) ]] && run="${BASH_REMATCH[1]}"
        lead="${run%%["$values"]*}"
        if [[ "$lead" == "$run" ]]; then
          ghpost::_arg opt "$w"
          continue
        fi
        [[ -n "$lead" ]] && ghpost::_arg opt "-$lead"
        w="${w:${#lead}+1}"
        ghpost::_arg opt "-${w:0:1}"
        w="${w:1}"
        [[ "$w" == =?* ]] && w="${w#=}"
        if [[ -n "$w" ]]; then ghpost::_arg val "$w"; else takes=1; fi
        ;;
      *) ghpost::_arg pos "$w" ;;
    esac
    ((takes && $#)) && ghpost::_arg val "$1" && shift
  done
  return 0
}

ghpost::_arg() {
  GHPOST_ARG_ROLE+=("$1")
  GHPOST_ARGV+=("$2")
}

ghpost::gh_body() {
  local i
  for i in "${!GHPOST_ARGV[@]}"; do
    [[ "${GHPOST_ARG_ROLE[i]}" == opt ]] || continue
    case "${GHPOST_ARGV[i]}" in
      -F | --body-file) ghpost::file_operand "${GHPOST_ARGV[i + 1]-}" ;;
      --body-file=*) ghpost::file_operand "${GHPOST_ARGV[i]#--body-file=}" ;;
      *) ;;
    esac
  done
}

ghpost::gh_has_comment() {
  local i
  for i in "${!GHPOST_ARGV[@]}"; do
    [[ "${GHPOST_ARG_ROLE[i]}" == opt && "${GHPOST_ARGV[i]}" =~ ^(-c|--comment(=.*)?)$ ]] && return 0
  done
  return 1
}

ghpost::gh_release() {
  local i a role pos=0 text=0
  GHPOST_WORDS=()
  GHPOST_WORD_ROLE=()
  for i in "${!GHPOST_ARGV[@]}"; do
    a="${GHPOST_ARGV[i]}"
    role="${GHPOST_ARG_ROLE[i]}"
    if [[ "$role" == opt ]]; then
      case "$a" in
        -F | --notes-file) ghpost::file_operand "${GHPOST_ARGV[i + 1]-}" && text=1 ;;
        --notes-file=*) ghpost::file_operand "${a#--notes-file=}" && text=1 ;;
        -n | -t | --notes | --notes=* | --title | --title=*) text=1 ;;
        *) ;;
      esac
    elif [[ "$role" == pos ]] && ((pos++)); then
      text=1
      if [[ "$GHPOST_TOOL" != PowerShell ]] && ghpost::_literal_operand "$a"; then
        GHPOST_ATTACH+=("$a")
        continue
      fi
    fi
    GHPOST_WORDS+=("$a")
    GHPOST_WORD_ROLE+=("$role")
  done
  ((text))
}

ghpost::gh_artifact_body() {
  local i a pos=0
  for ((i = ${1:-0}; i < ${#GHPOST_ARGV[@]}; i++)); do
    a="${GHPOST_ARGV[i]}"
    case "${GHPOST_ARG_ROLE[i]}:$a" in
      opt:-F | opt:--body-file) ghpost::file_operand "${GHPOST_ARGV[i + 1]-}" ;;
      opt:--body-file=*) ghpost::file_operand "${a#--body-file=}" ;;
      pos:*)
        if ((pos >= 1)) && [[ ! "$a" =~ ^[0-9]+$ && ! "$a" =~ ^https?:// ]]; then
          ghpost::file_operand "${a%%#*}"
        fi
        ((++pos))
        ;;
      *) ;;
    esac
  done
}

ghpost::gh_api() {
  local i a v method="" endpoint="" writes=0 mark=${#GHPOST_FILES[@]} stdin0=$GHPOST_STDIN
  local -a vals=()
  for i in "${!GHPOST_ARGV[@]}"; do
    a="${GHPOST_ARGV[i]}"
    if [[ "${GHPOST_ARG_ROLE[i]}" == pos && -z "$endpoint" ]]; then endpoint="$a"; fi
    [[ "${GHPOST_ARG_ROLE[i]}" == opt ]] || continue
    v="${GHPOST_ARGV[i + 1]-}"
    [[ "$a" == --*=* ]] && v="${a#*=}"
    case "$a" in
      -X | --method | --method=*) method="$v" ;;
      -F | --field | --field=*)
        writes=1
        vals+=("$v")
        ghpost::at_operand "${v#*=}"
        ;;
      -f | --raw-field | --raw-field=*)
        writes=1
        vals+=("$v")
        ;;
      --input | --input=*)
        writes=1
        ghpost::file_operand "$v"
        ;;
      *) ;;
    esac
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
  local j cmd form="" seg_repo=""
  local -a roles=()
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
            -R?*)
              seg_repo="${1#-R}"
              seg_repo="${seg_repo#=}"
              shift
              ;;
            *) ;;
          esac
          if (($#)); then
            ghpost::_split_shorts "gh-$group-$1" "${@:2}"
            set -- "$1" ${GHPOST_ARGV[@]+"${GHPOST_ARGV[@]}"}
            roles=(pos ${GHPOST_ARG_ROLE[@]+"${GHPOST_ARG_ROLE[@]}"})
          fi
          case "$group:${1-}" in
            pr:comment | pr:review | pr:create | pr:new | pr:edit | issue:comment | issue:create | issue:new | issue:edit | discussion:comment | discussion:create | discussion:edit)
              form="gh-$group-$1"
              ghpost::gh_body
              ;;
            pr:close | pr:reopen | issue:close | issue:reopen)
              ghpost::gh_has_comment && form="gh-$group-$1"
              ;;
            release:create | release:new | release:edit)
              if ghpost::gh_release; then
                form="gh-release-$1"
                set -- "$1" ${GHPOST_WORDS[@]+"${GHPOST_WORDS[@]}"}
                roles=(pos ${GHPOST_WORD_ROLE[@]+"${GHPOST_WORD_ROLE[@]}"})
              fi
              ;;
            issue:artifact)
              case "${2-}" in
                create | new | edit)
                  form="gh-issue-artifact-$2"
                  ghpost::gh_artifact_body 1
                  ;;
                *) ;;
              esac
              ;;
            pr-artifact:publish | pr-artifact:edit)
              form="gh-pr-artifact-$1"
              ghpost::gh_artifact_body
              ;;
            *) ;;
          esac
          ;;
        api)
          ghpost::_split_shorts gh-api "${@:2}"
          set -- "$1" ${GHPOST_ARGV[@]+"${GHPOST_ARGV[@]}"}
          roles=(pos ${GHPOST_ARG_ROLE[@]+"${GHPOST_ARG_ROLE[@]}"})
          ghpost::gh_api && form="gh-api"
          ;;
        *) ;;
      esac
      ;;
    gh_pr_artifact_publish | gh_issue_artifact_publish)
      form="gh-pr-artifact-publish"
      ghpost::_split_shorts "$form" "$@"
      set -- ${GHPOST_ARGV[@]+"${GHPOST_ARGV[@]}"}
      roles=(${GHPOST_ARG_ROLE[@]+"${GHPOST_ARG_ROLE[@]}"})
      ghpost::gh_artifact_body
      [[ "$cmd" == gh_issue_artifact_publish ]] && form="gh-issue-artifact-create"
      ;;
    curl) ghpost::curl "$@" && form="curl" ;;
    *) ;;
  esac
  [[ -n "$form" ]] || return 0
  [[ -n "$GHPOST_POST" ]] || GHPOST_POST="$form"
  local w role rest skip=0 attach=0 prev="" prev_role="" before before_role i=0 cap=0 seg_start=${#GHPOST_TEXTS[@]}
  local re_sub='(\$\(|`)(cat[[:space:]]+|<[[:space:]]*)([^)`]*)'
  [[ "$GHPOST_TOOL" != PowerShell ]] && [[ "$form" == gh-pr-* || "$form" == gh-issue-* || "$form" == gh-discussion-* ]] && cap=1
  for w in "$@"; do
    role="${roles[i]-opt}"
    i=$((i + 1))
    before="$prev"
    before_role="$prev_role"
    prev="$w"
    prev_role="$role"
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
    if [[ "$role" == opt && ("$form" == curl || "$form" == gh-api) ]]; then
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
      elif [[ "$role" == opt && ("$before_role" != opt || "$before" == *=*) ]]; then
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
    GHPOST_TEXT_ROLE+=("$role")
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
