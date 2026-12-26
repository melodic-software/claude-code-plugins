# shellcheck shell=bash disable=SC2034,SC2154  # false-positive: BUPM_* state and the _bupm_* helpers come from merge-guard.sh, which sources this file

_bupm_method_may() {
  local m="$1" verb
  shift
  _bupm_literal "$m" || return 0
  for verb in "$@"; do [[ "$m" == "$verb" ]] && return 0; done
  return 1
}

_bupm_hold_set() {
  local l
  _bupm_holdset=$'\x1f'needs-human$'\x1f'needs-session$'\x1f'
  while IFS= read -r l; do
    l="${l%$'\r'}"
    [[ -n "$l" ]] && _bupm_holdset+="$l"$'\x1f'
  done < <(jq -r '.[] | strings | ascii_downcase' "$_HOOK_SELF/merge-hold-labels.json" 2>/dev/null)
  [[ "$_bupm_holdset" == *$'\x1f'do-not-merge$'\x1f'* ]] ||
    _bupm_block hold-label-list-unreadable \
      "BLOCKED: this command removes a label, and guardrails could not read its hold-label list $_HOOK_SELF/merge-hold-labels.json to tell whether that label is a hold." \
      'Fix: reinstall the guardrails plugin, then reissue the call.'
}

_bupm_label_checks() {
  _bupm_exempt=("CI Status" ci-status)
  [[ "$1" != needs-human ]] || _bupm_exempt+=("PR Check Contract" "Review Pull Request / Publish Pipeline Verdict")
}

_bupm_checks_jq_to() {
  local -n _cj_out="$1"
  local name
  _bupm_label_checks "$2"
  _cj_out='all(.[]; .bucket=="pass" or .bucket=="skipping"'
  for name in "${_bupm_exempt[@]}"; do _cj_out+=" or .name==\"$name\""; done
  _cj_out+=')'
}

_bupm_checks_jq_ok() {
  local rest="${1#'all(.[]; .bucket=="pass" or .bucket=="skipping"'}" name
  [[ "$rest" != "$1" && "$rest" != ')' ]] || return 1
  _bupm_label_checks "$2"
  for name in "${_bupm_exempt[@]}"; do rest="${rest/" or .name==\"$name\""/}"; done
  [[ "$rest" == ')' ]]
}

# gh -R values: https://github.com/cli/go-gh/blob/v2.17.1/pkg/repository/repository.go (ParseWithHost)
_bupm_gh_repo() {
  local v="$1" path
  _bupm_rhost="" _bupm_rrepo=""
  # https://github.com/cli/go-gh/blob/v2.17.1/internal/git/url.go (IsURL, ParseURL, RepoInfoFromURL)
  if [[ "$v" == git@* || "$v" =~ ^(ssh|git\+ssh|git|http|git\+https|https): ]]; then
    [[ "$v" =~ ^(ssh|git\+ssh|git|http|git\+https|https|ftp|ftps|file): || "$v" != *:* || "$v" == *\\* ]] || v="ssh://${v/:/\/}"
    [[ "$v" != *[%\\]* && "$v" =~ ^[a-z+]+://([^/?#]*)([^?#]*) ]] || return 1
    path="${BASH_REMATCH[2]}"
    [[ "${BASH_REMATCH[1]##*@}" =~ ^([A-Za-z0-9.-]+)(:[0-9]*)?$ ]] || return 1
    _bupm_rhost="${BASH_REMATCH[1]}"
    _bupm_norm_host
    path="${path#"${path%%[!/]*}"}"
    path="${path%"${path##*[!/]}"}"
    [[ "$path" =~ ^([^/]+)/([^/]+)$ ]] || return 1
    v="${BASH_REMATCH[1]}/${BASH_REMATCH[2]%.git}"
  elif [[ "$v" =~ ^([^/]+)/([^/]+/[^/]+)$ ]]; then
    _bupm_rhost="${BASH_REMATCH[1]}" v="${BASH_REMATCH[2]}"
    [[ "$_bupm_rhost" =~ ^[A-Za-z0-9.-]+(:[0-9]+)?$ ]] || return 1
  fi
  # Host names: https://github.com/cli/cli/blob/v2.106.1/internal/ghrepo/repo.go (NewWithHost)
  [[ -z "$_bupm_rhost" ]] || _bupm_norm_host
  [[ "$v" =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ && "/$v/" != */./* && "/$v/" != */../* ]] || return 1
  _bupm_rrepo="$v"
}

# Port in a URL: https://www.rfc-editor.org/rfc/rfc3986#section-3.2.3
_bupm_unport() {
  local l="${1,,}" m
  [[ "$l" =~ api\.github\.com:[0-9]*/ ]] || return 1
  m="${BASH_REMATCH[0]}"
  l="${l%%"$m"*}"
  _bupm_unported="${1:0:${#l}}api.github.com/${1:${#l}+${#m}}"
}

_bupm_curl_url_re='^(--url=)?([a-z][a-z0-9+.-]*://)?([^/?#]*@)?api\.github\.com/'
# curl flags: https://curl.se/docs/manpage.html
_bupm_curl_value_re='^(-[AbcCdDeEFHKmoPQrtuUwxXyYz]|--(ref|user|proxy|data|json|form|cookie|output|write)[a-z-]*)$'
_bupm_curl_switch_re='^--(form-escape|proxytunnel|proxy-(anyauth|basic|ca-native|digest|insecure|negotiate|ntlm|ssl-allow-beast|ssl-auto-client-cert))$'
_bupm_curl_bundle_re='^-([0-9#aBfgGiIjJklLMnNOpqRsSvVZ]+)([AbcCdDeEFHKmoPQrtTuUwxXyYz].*)?$'

_bupm_curl() {
  local -a all=("$@") urls=()
  local a method="" named=0 value next=0 merges=0 gql=0 upload=0 lf=0 data=0 get=0 var=0 seen=$'\x1f'
  while (($#)); do
    [[ "$1" == *'"labels"'* || "$1" == labels=* ]] && lf=1
    _bupm_literal "$1" || var=1
    a="$1" value=$next next=0
    shift
    if ((value == 0)) && [[ "$a" =~ $_bupm_curl_bundle_re ]]; then
      [[ "${BASH_REMATCH[1]}" == *G* ]] && get=1
      [[ -n "${BASH_REMATCH[2]}" ]] && a="-${BASH_REMATCH[2]}"
    fi
    case "$a" in
      -X | --request) method="${1-}" && shift && continue ;;
      --request=*) method="${a#--request=}" && continue ;;
      -X?*) method="${a#-X}" && continue ;;
      -T | --upload-file) upload=1 && shift && continue ;;
      --upload-file=* | -T?*) upload=1 && continue ;;
      -G | --get) get=1 && continue ;;
      -d* | --data | --data=* | --data-* | --json | --json=* | -F* | --form | --form=* | --form-string | --form-string=*)
        data=1
        [[ "$a" =~ ^(-[dF]|--[a-z-]+=)labels= ]] && lf=1
        ;;
      *) ;;
    esac
    [[ "$a" =~ $_bupm_curl_value_re && ! "$a" =~ $_bupm_curl_switch_re ]] && next=1
    [[ "${a,,}" =~ $_bupm_curl_url_re ]] && ((value == 0)) && named=1
    [[ "${a,,}" == *api.github.com/* ]] && urls+=("$a")
    _bupm_unport "$a" && urls+=("$_bupm_unported")
  done
  [[ -z "$method" ]] && ((upload)) && method=PUT
  [[ -z "$method" ]] && ((data && ! get)) && method=POST
  if ((var && ! named)); then
    gql=1
    if _bupm_graphql "${all[@]}"; then
      _bupm_note
      merges=1
    else
      _bupm_method_may "${method^^}" DELETE && BUPM_UNLABEL_PATH_VAR=1
      if _bupm_method_may "${method^^}" PUT && [[ "$_bupm_joined" =~ $_bupm_rest_re ]]; then
        BUPM_FORM="rest-merge" BUPM_UNRESOLVED="a curl argument is not literal, and the command holds a merge route" merges=1
        _bupm_note
      fi
    fi
  fi
  for a in ${urls[@]+"${urls[@]}"}; do
    value="${a,,}"
    value="${value%%api.github.com/*}"
    a="${a:${#value}+14}"
    [[ "$seen" == *$'\x1f'"$a"$'\x1f'* ]] && continue
    seen+="$a"$'\x1f'
    if ((gql == 0)) && [[ "${a%%[?#]*}" =~ ^/graphql/?$ ]]; then
      gql=1
      _bupm_graphql "${all[@]}" && _bupm_note && merges=1 && continue
    fi
    _bupm_rest_path "$a" "$method" "$lf" github.com && _bupm_note && merges=1
  done
  ((merges))
}

_bupm_unlabel_value() {
  local l v
  local -a ls
  if [[ "$2" != graphql ]] && { ! _bupm_literal "$1" || { ((${_bupm_via_xargs:-0})) && [[ -z "$1" ]]; }; }; then
    BUPM_UNLABEL_VAR=1
    return
  fi
  # Label lists: https://github.com/spf13/pflag/blob/v1.0.10/string_slice.go
  v="${1,,}"
  v="${v//\"/}"
  IFS=, read -ra ls <<<"${v//[$'\r\n']/,}"
  for l in ${ls[@]+"${ls[@]}"}; do
    l="${l#"${l%%[![:space:]]*}"}"
    l="${l%"${l##*[![:space:]]}"}"
    [[ -n "$l" ]] || continue
    if [[ "$l" == pr-verify-failed ]]; then
      BUPM_UNLABEL=1
    else
      BUPM_LIFTS+=("$2"$'\x1f'"$l"$'\x1f'"${3-}"$'\x1f'"${4-}"$'\x1f'"${5-}")
    fi
  done
}

_bupm_issue_url_re='^https?://github\.com/([A-Za-z0-9._-]+/[A-Za-z0-9._-]+)/(issues|pull)/([0-9]+)([/?#][A-Za-z0-9._/?#=&%-]*)?$'

_bupm_label_edit() {
  local a k n kind="$1" repo="" pulls=" " host=""
  local -a rm=() nums=()
  shift
  while (($#)); do
    a="$1"
    shift
    case "$a" in
      --remove-label)
        rm+=("${1-}")
        (($#)) && shift
        ;;
      --remove-label=*) rm+=("${a#*=}") ;;
      -R | --repo) [[ "${1-}" == --remove-label* ]] || { repo="${1-}" && (($#)) && shift; } ;;
      --repo=*) repo="${a#--repo=}" ;;
      -R=?*) repo="${a#-R=}" ;;
      -R?*) repo="${a#-R}" ;;
      --add-label | --title | -t | --body | -b | --body-file | -F | --base | -B | --milestone | -m | \
        --add-assignee | -a | --remove-assignee | --add-reviewer | --remove-reviewer | --add-project | --remove-project | --type | \
        --add-blocked-by | --add-blocking | --add-sub-issue | --attach | --parent | --remove-blocked-by | --remove-blocking | --remove-sub-issue)
        (($#)) && [[ "$1" != --remove-label* ]] && shift
        ;;
      -*) ;;
      *) nums+=("$a") ;;
    esac
  done
  ((${#nums[@]})) || nums=("")
  # Issue URLs and -R: https://github.com/cli/cli/blob/v2.106.1/pkg/cmd/issue/shared/lookup.go (ParseIssuesFromArgs)
  for n in "${!nums[@]}"; do
    [[ "$kind" == issue && "${nums[n]}" =~ $_bupm_issue_url_re ]] || continue
    repo="${BASH_REMATCH[1]}" nums[n]="${BASH_REMATCH[3]}" host=github.com
    [[ "${BASH_REMATCH[2]}" == pull ]] && pulls+="${nums[n]} "
  done
  for a in ${rm[@]+"${rm[@]}"}; do
    for n in "${nums[@]}"; do
      k="$kind"
      [[ "$pulls" == *" $n "* ]] && k='pr'
      _bupm_unlabel_value "$a" "$k" "$repo" "$n" "$host"
    done
  done
  return 1
}

_bupm_label_name() {
  local w
  while (($#)); do
    w="$1"
    shift
    case "$w" in
      -R | --repo | -n | --name | -d | --description | -c | --color) (($#)) && shift ;;
      -*) ;;
      *)
        _bupm_unlabel_value "$w" label
        return
        ;;
    esac
  done
}

_bupm_seg() {
  local i o=0
  for ((i = 0; i < $1; i++)); do o=$((o + BUPM_SEG_LEN[i])); done
  _bupm_sw=("${BUPM_SEG_WORDS[@]:o:BUPM_SEG_LEN[$1]}")
}

_bupm_lift_shape() {
  local label="$1" masked="" c i n=${#COMMAND} q=""
  [[ "$label" == do-not-merge || "$label" == needs-human || "$label" == needs-session ]] || return 1
  for ((i = 0; i < n; i++)); do
    c="${COMMAND:i:1}"
    if [[ "$q" == "'" ]]; then
      [[ "$c" == "'" ]] && q=""
      continue
    elif [[ "$q" == '"' ]]; then
      [[ "$c" == [\$\`\\] ]] && return 1
      [[ "$c" == '"' ]] && q=""
      continue
    fi
    case "$c" in
      "'" | '"')
        q="$c"
        masked+=Q
        ;;
      *) masked+="$c" ;;
    esac
  done
  [[ -z "$q" ]] || return 1
  local seg_re='[^];&|<>()$`\\{}#!*?[[:cntrl:]]*'
  local shape_re="^[[:space:]]*gh[[:space:]]$seg_re\\|[[:space:]]*grep[[:space:]]+-(qx|xq)[[:space:]]+true[[:space:]]*&&[[:space:]]*gh[[:space:]]$seg_re\$"
  [[ "$masked" =~ $shape_re ]] || return 1
  ((${#BUPM_SEG_LEN[@]} == 3)) || return 1
  _bupm_seg 1
  [[ "${_bupm_sw[*]}" == "grep -qx true" || "${_bupm_sw[*]}" == "grep -xq true" ]] || return 1

  local gate="" gnum="" grepo="" gjson="" gjq="" a
  _bupm_seg 0
  set -- "${_bupm_sw[@]}"
  [[ "${1-}" == gh && "${2-}" == pr && ("${3-}" == checks || "${3-}" == view) ]] || return 1
  gate="$3"
  shift 3
  while (($#)); do
    a="$1"
    shift
    case "$a" in
      -R | --repo) grepo="${1-}" && (($#)) && shift ;;
      --json) gjson="${1-}" && (($#)) && shift ;;
      --jq | -q) gjq="${1-}" && (($#)) && shift ;;
      -*) return 1 ;;
      *)
        [[ -z "$gnum" && "$a" =~ ^[0-9]+$ ]] || return 1
        gnum="$a"
        ;;
    esac
  done
  [[ -n "$gnum" ]] || return 1
  if [[ "$gate" == checks ]]; then
    [[ "$gjson" == name,bucket ]] && _bupm_checks_jq_ok "$gjq" "$label" || return 1
  else
    [[ "$label" == do-not-merge && "$gjson" == state ]] || return 1
    [[ "$gjq" == '.state=="MERGED"' || "$gjq" == '.state=="MERGED" or .state=="CLOSED"' ]] || return 1
  fi

  local lnum="" lrepo="" lrm="" lmethod="" lpath=""
  _bupm_seg 2
  set -- "${_bupm_sw[@]}"
  [[ "${1-}" == gh ]] || return 1
  if [[ "${2-}" == pr && "${3-}" == edit ]]; then
    shift 3
    while (($#)); do
      a="$1"
      shift
      case "$a" in
        -R | --repo) lrepo="${1-}" && (($#)) && shift ;;
        --remove-label)
          [[ -z "$lrm" ]] || return 1
          lrm="${1-}" && (($#)) && shift
          ;;
        -*) return 1 ;;
        *)
          [[ -z "$lnum" && "$a" =~ ^[0-9]+$ ]] || return 1
          lnum="$a"
          ;;
      esac
    done
  elif [[ "${2-}" == api ]]; then
    shift 2
    while (($#)); do
      a="$1"
      shift
      case "$a" in
        -X | --method) lmethod="${1-}" && (($#)) && shift ;;
        --jq | -q) (($#)) && shift ;;
        --silent) ;;
        -*) return 1 ;;
        *)
          [[ -z "$lpath" ]] || return 1
          lpath="$a"
          ;;
      esac
    done
    [[ "${lmethod^^}" == DELETE ]] || return 1
    lpath="${lpath#/}"
    [[ "$lpath" =~ ^repos/([^/]+/[^/]+)/issues/([0-9]+)/labels/([^/?]+)$ ]] || return 1
    lrepo="${BASH_REMATCH[1]}" lnum="${BASH_REMATCH[2]}" lrm="${BASH_REMATCH[3]}"
    printf -v lrm '%b' "${lrm//%/\\x}"
    [[ -n "$grepo" ]] || return 1
  else
    return 1
  fi
  [[ -n "$lnum" && "${lrm,,}" == "$label" && "${grepo,,}" == "${lrepo,,}" ]] || return 1
  [[ "$gate" == view || "$gnum" == "$lnum" ]]
}

_bupm_hold_lifts() {
  local r kind label repo num rhost l host named
  local -a held=()
  _bupm_hold_set
  if ((BUPM_UNLABEL_VAR || BUPM_UNLABEL_PATH_VAR)); then
    while IFS= read -r -d $'\x1f' l; do
      [[ -n "$l" && "${_bupm_bare-}" == *"$l"* ]] || continue
      ((BUPM_UNLABEL_VAR)) &&
        _bupm_block hold-label-removal-unresolvable \
          "BLOCKED: this command removes a label named by an expansion, in a command that names the hold label $l, so guardrails cannot tell whether it lifts that hold." \
          'Fix: write the label literally.'
      _bupm_block hold-label-removal-unresolvable \
        "BLOCKED: this command sends a REST DELETE, PATCH or POST to a path or URL that an expansion builds, in a command that names the hold label $l, so guardrails cannot tell whether it removes, deletes or renames that hold." \
        'Fix: write the path literally, such as repos/<owner>/<repo>/issues/<N>/labels/<label>.'
    done <<<"$_bupm_holdset"
  fi
  for r in ${BUPM_LIFTS[@]+"${BUPM_LIFTS[@]}"}; do
    IFS=$'\x1f' read -r kind label repo num rhost <<<"$r"
    [[ "$_bupm_holdset" == *$'\x1f'"$label"$'\x1f'* ]] && held+=("$r")
  done
  ((${#held[@]})) || return 0
  if ((${#held[@]} == 1)) && [[ "$TOOL_NAME" != PowerShell ]]; then
    IFS=$'\x1f' read -r kind label repo num rhost <<<"${held[0]}"
    [[ "$kind" == pr || "$kind" == rest ]] && _bupm_lift_shape "$label" && return 0
  fi
  local names="" lifts=0 msg first="" seen=$'\x1f'
  for r in "${held[@]}"; do
    IFS=$'\x1f' read -r kind label repo num rhost <<<"$r"
    if [[ ("$label" == needs-human || "$label" == needs-session) && ("$kind" == issue || "$kind" == rest) && "$num" =~ ^[0-9]+$ ]]; then
      named=1
      [[ -n "$repo" ]] || named=0 repo='{owner}/{repo}'
      [[ "$kind" == rest && -z "$rhost" && ("$repo" == *'{owner}'* || "$repo" == *'{repo}'*) ]] && named=0
      if ((named)); then
        _bupm_literal "$repo" ||
          _bupm_block hold-label-repo-unresolvable \
            "BLOCKED: this command removes $label from #$num in the repository ${repo/#repository-id:/repositories}, which an expansion builds, so guardrails cannot tell which repository's #$num it changes or whether that is a pull request." \
            "Fix: write the repository literally: gh issue edit $num -R <owner>/<repo> --remove-label $label."
        if [[ "$repo" == repository-id:/* ]]; then
          BUPM_HOST="$rhost" _bupm_api "repositories/${repo#*/}" --jq .full_name ||
            _bupm_block hold-label-kind-unreadable \
              "BLOCKED: guardrails could not read which repository has the id ${repo#*/} ($BUPM_ERR), so it cannot tell whether #$num is a pull request whose hold $label this REST or curl removal lifts." \
              "Fix: name the repository: gh issue edit $num -R <owner>/<repo> --remove-label $label."
          repo="$BUPM_OUT"
        fi
        _bupm_gh_repo "$repo" ||
          _bupm_block hold-label-repo-unresolvable \
            "BLOCKED: this command removes $label from #$num in the repository $repo, which guardrails cannot read the way gh does, so it cannot tell whether #$num is a pull request." \
            "Fix: name the repository as <owner>/<repo>, <host>/<owner>/<repo> or https://<host>/<owner>/<repo>: gh issue edit $num -R <owner>/<repo> --remove-label $label."
        repo="$_bupm_rrepo" host="${rhost:-$_bupm_rhost}"
      else
        ((BUPM_CD_ANY || BUPM_GHREPO)) &&
          _bupm_block hold-label-repo-unresolvable \
            "BLOCKED: this command removes $label from #$num without naming the repository, and it changes directory or names GH_REPO or GH_HOST, so guardrails cannot tell which repository's #$num it changes or whether that is a pull request." \
            "Fix: on an issue, name the repository: gh issue edit $num -R <owner>/<repo> --remove-label $label; on a pull request, remove it only as one command that first passes its checks guard."
        host=""
      fi
      [[ -z "$host" ]] && ((BUPM_HOSTNAMED)) &&
        _bupm_block hold-label-host-unresolvable \
          "BLOCKED: this command removes $label from #$num and names GH_HOST or --hostname, but its repository $repo names no host, so guardrails cannot tell which host's #$num it changes or whether that is a pull request." \
          "Fix: name the host in the repository instead: gh issue edit $num -R <host>/<owner>/<repo> --remove-label $label."
      if BUPM_HOST="$host" _bupm_api "repos/$repo/issues/$num" --jq '.pull_request != null'; then
        [[ "$BUPM_OUT" == false ]] && continue
      else
        ((MG_RATE_LIMITED)) &&
          _bupm_block rate-limited "BLOCKED: guardrails could not read whether #$num is a pull request ($BUPM_ERR), so it cannot tell whether removing $label lifts a pull-request hold." \
            'Fix: retry after the GitHub rate-limit cool-down ends.'
        [[ "$kind" == rest ]] &&
          _bupm_block hold-label-kind-unreadable \
            "BLOCKED: guardrails could not read whether #$num is a pull request ($BUPM_ERR), so it cannot tell whether this REST or curl removal of $label lifts a pull-request hold." \
            "Fix: on an issue, remove it with gh issue edit $num -R <owner>/<repo> --remove-label $label; on a pull request, only as one command that first passes its checks guard."
        ((named)) &&
          _bupm_block hold-label-kind-unreadable \
            "BLOCKED: guardrails could not read whether ${host:+$host/}$repo#$num is a pull request ($BUPM_ERR), so it cannot tell whether removing $label lifts a pull-request hold." \
            "Fix: check that ${host:+$host/}$repo#$num exists and that gh can read it, then reissue the call; on a pull request, remove $label only as one command that first passes its checks guard."
        msg="guardrails merge-guard: could not read whether #$num is a pull request ($BUPM_ERR), so the removal of $label runs unchecked. On a pull request that hold lifts only as one command that first passes its checks guard."
        hook::emit_channels PreToolUse "$msg" "$msg"
        continue
      fi
    fi
    [[ ("$kind" == pr || "$kind" == issue || "$kind" == rest) && ("$label" == do-not-merge || "$label" == needs-human || "$label" == needs-session) ]] && lifts=1 && first="${first:-$r}"
    [[ "$seen" == *$'\x1f'"$label"$'\x1f'* ]] && continue
    seen+="$label"$'\x1f'
    names+="${names:+, }$label"
  done
  [[ -n "$names" ]] || return 0
  local pr_num="<N>" rp="<owner>/<repo>" and='&&' checks_jq
  IFS=$'\x1f' read -r kind label repo num rhost <<<"$first"
  [[ "$num" =~ ^[0-9]+$ ]] && pr_num="$num"
  [[ -n "$repo" && "$repo" != repository-id:/* ]] && _bupm_literal "$repo" && rp="$repo"
  if ((lifts)) && [[ "$label" == do-not-merge ]]; then
    _bupm_block hold-label-removal \
      "BLOCKED: this command removes the hold label $names. Only the owner lifts a do-not-merge hold." \
      "Ask the owner to remove it. An agent lifts it in one case, when it waited on another pull request <M>, as ONE command that checks <M> first: gh pr view <M> -R $rp --json state --jq '.state==\"MERGED\"' | grep -qx true $and gh pr edit $pr_num -R $rp --remove-label do-not-merge"
  fi
  if ((lifts)); then
    _bupm_checks_jq_to checks_jq "$label"
    _bupm_block hold-label-removal \
      "BLOCKED: this command removes the hold label $names without first passing a check in the same command." \
      "A hold lifts only once the owner has decided it, and only as ONE command that removes that one label after its checks guard passes: gh pr checks $pr_num -R $rp --json name,bucket --jq '$checks_jq' | grep -qx true $and gh pr edit $pr_num -R $rp --remove-label $label"
  fi
  _bupm_block hold-label-removal \
    "BLOCKED: this command removes, deletes or renames the hold label $names, which no agent command lifts this way." \
    'Only the owner lifts that hold. An agent lifts only a do-not-merge, needs-human or needs-session label of one pull request, as one gh pr edit or gh api DELETE after its checks guard. Report the hold to the user.'
}
