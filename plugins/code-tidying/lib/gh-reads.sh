#!/usr/bin/env bash
# GENERATED from lib/gh-reads.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# A 304 replay costs no rate limit:
# https://docs.github.com/en/rest/using-the-rest-api/best-practices-for-using-the-rest-api#use-conditional-requests-if-appropriate

# Plugin copies of different ages share <state_dir>/cooldown-<pool>[-<host>][-<token key>], one line "<until epoch> <tag>" (GHX_SE_PASS=1 passes a tag ending in _server-error), with one file per pool so a search limit never stops core reads. Keep the epoch first: a copy that cannot parse the line refuses that pool's calls (exit 75) until the file is cooldown_cap_s old, while fields after the tag are ignored.
# The rule, which gh-reads.test.sh runs: https://github.com/melodic-software/claude-code-plugins/blob/main/.github/actions/log-api-budget/rate-guard.vectors.json
# shellcheck disable=SC2292 # [ ] on purpose: sh and bash 3 must parse this line to reach the plain-gh fallback
[ "${BASH_VERSINFO:-0}" -ge 4 ] 2>/dev/null || { case ${1:-} in --gate | --record | --config) exit 0 ;; --budget) echo 'remaining=unknown (bash older than 4)' && exit 0 ;; *) exec "${GHX_BIN:-gh}" "$@" ;; esac }
set -u

reads_version=9
max_reset=$((1000000000000 - 1))
all_pools='core graphql search code_search'

fieldq() { [[ $1 == query=* ]] && q=${1#query=} && [[ $q == @* && -r ${q#@} ]] && q=$(head -c 400 -- "${q#@}"); }
inputq() { [[ -r $1 && $(head -c 400 -- "$1") =~ \"query\"[[:space:]]*:[[:space:]]*\"(.*) ]] && q=${BASH_REMATCH[1]}; }

urlpool() {
  if [[ $1 =~ (^|/)graphql(\?|$) ]]; then
    up=graphql
  elif [[ $1 =~ (^|/)search/code([/?]|$) ]]; then
    up=code_search
  elif [[ $1 =~ (^|/)search/ ]]; then
    up=search
  else up=core; fi
}

classify() {
  local xm='' fields=0 skip='' w d c pos=()
  kind=other ep="${1:-} ${2:-}" url='' read=0 paginate=0 slurp=0 filt=0 inc=0 q='' pools='core graphql'
  pa=(api) kp=(api) pc=(api)
  if [[ ${1:-} == api ]]; then
    for w in "${@:2}"; do
      if [[ -n $skip ]]; then
        case $skip in
          -X) xm=${w^^} ;;
          -f) fieldq "$w" ;;
          -i) inputq "$w" ;;
          *) ;;
        esac
        pa+=("$w")
        [[ $skip == -[fi] ]] || kp+=("$w")
        if [[ $skip == -f && $w == endCursor=* ]]; then unset 'pc[-1]'; else pc+=("$w"); fi
        skip=''
        continue
      fi
      d=0 c=0
      case $w in
        -X | --method) skip=-X ;;
        -f | --raw-field | -F | --field) skip=-f fields=1 d=1 ;;
        --input) skip=-i fields=1 d=1 ;;
        -q | --jq | -t | --template) skip=x filt=1 ;;
        -H | --header | --cache | -p | --preview | --hostname) skip=x ;;
        --jq=* | --template=* | -q?* | -t?* | --silent) filt=1 ;;
        --method=*) xm=${w#--method=} xm=${xm^^} ;;
        -X?*) xm=${w#-X} xm=${xm^^} ;;
        --raw-field=* | --field=*)
          fields=1 d=1
          fieldq "${w#*=}"
          [[ ${w#*=} == endCursor=* ]] && c=1
          ;;
        -f?* | -F?*)
          fields=1 d=1
          fieldq "${w:2}"
          [[ ${w:2} == endCursor=* ]] && c=1
          ;;
        --input=*) fields=1 d=1 && inputq "${w#--input=}" ;;
        --paginate) paginate=1 d=2 ;;
        --slurp) slurp=1 d=2 ;;
        -i | --include) inc=1 ;;
        -*) ;;
        *) pos+=("$w") d=1 ;;
      esac
      ((d < 2)) && pa+=("$w")
      ((d < 2 && ! c)) && pc+=("$w")
      ((d == 0)) && kp+=("$w")
    done
    ep=${pos[0]:-?} url=${pos[0]:-}
    urlpool "$url"
    pools=$up
    [[ -z $xm ]] && ((fields)) && xm=POST
    if [[ $ep == graphql ]]; then
      kind=graphql
      [[ $q =~ ^[[:space:]]*(query([^A-Za-z0-9_]|$)|\{) ]] && read=1
      [[ $q =~ query[[:space:]]+([A-Za-z_][A-Za-z0-9_]*) ]] && ep="graphql:${BASH_REMATCH[1]}"
    else
      kind=rest
      [[ ${xm:-GET} == GET ]] && read=1
    fi
  else
    case "${1:-} ${2:-}" in search\ * | *\ view | *\ list | *\ status | *\ checks | *\ diff) read=1 ;; *) ;; esac
    case "${1:-}" in pr | issue | search | project | label | repo) kind=graphql url=graphql ;; run | workflow | release | variable | secret | cache) kind=rest ;; *) ;; esac
    if [[ ${1:-} == search ]]; then
      url=search/${2:-}
      urlpool "$url"
      pools=$up
    fi
  fi
}

hdrs() {
  IFS=$'\t' read -r status newtag res used reset ra remaining limit nexturl < <(tr -d '\r' | awk '
    NR==1 {st=$2}
    tolower($1)=="etag:" {sub(/^[^:]*: */, ""); et=$0}
    tolower($1)=="x-ratelimit-resource:" {rs=$2}
    tolower($1)=="x-ratelimit-used:" {us=$2}
    tolower($1)=="x-ratelimit-reset:" {rt=$2}
    tolower($1)=="retry-after:" {ra=$2}
    tolower($1)=="x-ratelimit-remaining:" {rm=$2}
    tolower($1)=="x-ratelimit-limit:" {lm=$2}
    tolower($1)=="link:" && match($0, /<[^<>]*>; *rel="next"/) {nx=substr($0, RSTART + 1); sub(/>.*/, "", nx)}
    END {printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n", d(st), d(et), d(rs), d(us), d(rt), d(ra), d(rm), d(lm), d(nx)}
    function d(v) {return v == "" ? "-" : v}')
  [[ $status =~ ^[0-9]{3}$ ]] || status=''
  [[ $newtag =~ ^(W/)?\"[!#-~]+\"$ ]] || newtag=''
  [[ $res =~ ^[a-z_]+$ ]] || res=''
  [[ $used =~ ^[0-9]+$ ]] || used=''
  [[ $nexturl =~ ^https?://[^/[:space:]]+/[!-~]+$ ]] || nexturl=''
  local v
  for v in reset ra remaining limit; do
    if [[ ${!v} =~ ^[0-9]{1,12}$ ]]; then printf -v "$v" '%d' "$((10#${!v}))"; else printf -v "$v" ''; fi
  done
}

# shellcheck disable=SC2016 # a jq program, expanded by jq
jqprog='def t: if type == "string" then . elif . == null then "" else tostring end;
def lim(r): any(.[]; t | test(r; "i"));
(if type == "object" then . else {} end) as $b
| [($b.errors | if type == "array" then .[] else empty end) | objects] as $e
| ([$b.message] + (if $g == 1 then [$e[].message] else [] end)) as $m
| [($m | lim("rate limit|abuse detection")), ($m | lim("secondary rate limit|abuse detection")),
   any($e[]; .type == "RATE_LIMITED"), ([$b.message, $e[].message] | lim("rate limit|abuse detection"))]
| map(if . then 1 else 0 end) | join(" ")'

words() {
  local w
  w=$(grep -oiE 'secondary rate limit|rate limit|abuse detection|RATE_LIMITED' "$1" | tr '\n' ' ')
  [[ ${w,,} =~ rate\ limit|abuse ]] && msg=1 any=1
  [[ ${w,,} =~ secondary|abuse ]] && sec=1
  [[ $w == *RATE_LIMITED* ]] && gql=1 any=1
  return 0
}

decide() {
  local url=$1 bf=$2 ef=$3 now=$4 fb=$5 pfb=$6 sfb=${7:-} gq=0 sig=0 msg=0 gql=0 any=0 too=0 f t=-1 tp=-1 ts='' w
  latched=0 low=0 sec=0 server=0 pool='' until='' src=''
  [[ $url =~ (^|/)graphql(\?|$) ]] && gq=1
  [[ -z $status || $status == 403 || $status == 429 ]] || ((gq)) && sig=1
  [[ $status == 429 ]] && too=1
  if [[ -s $bf ]] && grep -qiE 'rate limit|abuse detection|RATE_LIMITED' "$bf"; then
    f=$(jq -r --argjson g "$gq" "$jqprog" "$bf" 2>/dev/null) && [[ $f =~ ^[01]\ [01]\ [01]\ [01]$ ]] &&
      read -r msg sec gql any <<<"$f"
  fi
  [[ -n $ef && -s $ef ]] && words "$ef"
  ((sig)) || msg=0 sec=0
  # shellcheck disable=SC2034 # low is the vectors' headroom flag; gh-reads.test.sh reads it
  [[ -n $limit && -n $remaining ]] && ((limit > 0 && remaining * 10 < limit)) && low=1
  [[ $remaining == 0 || -n $ra ]] || ((msg || gql || too)) || return 0
  latched=1
  if [[ -n $ra ]] || ((sec)) || { ((msg || too)) && [[ $remaining != 0 ]]; }; then
    pool='*'
  elif [[ -n $res ]]; then
    pool=$res
  else urlpool "$url" && pool=$up; fi
  [[ -n $ra ]] && t=$((now + ra)) tp=1 ts=retry-after
  [[ $remaining == 0 && -n $reset ]] && ((tp < 0 || reset > t)) && t=$reset tp=0 ts=x-ratelimit-reset
  if ((tp >= 0 && t > now)); then
    until=$t src=$ts
  else
    if [[ -n $sfb && ($pool == search || $pool == code_search) ]]; then
      w=$sfb
    elif ((tp >= 0 || sec)); then
      w=$fb
    else w=$pfb; fi
    until=$((now + w)) src=fallback
  fi
  ((until > max_reset)) && until=$max_reset
  [[ $status == 5[0-9][0-9] && -n $ra && $remaining != 0 ]] && ((! any && ! gql)) && server=1
  return 0
}
[[ ${BASH_SOURCE[0]} == "$0" ]] || return 0
umask 077

if command -v sha1sum >/dev/null 2>&1; then
  key() { sha1sum | cut -c1-40; }
elif command -v shasum >/dev/null 2>&1; then
  key() { shasum -a 1 | cut -c1-40; }
else key() { return 1; }; fi
self=${BASH_SOURCE[0]%/*}
[[ $self == "${BASH_SOURCE[0]}" ]] && self=.
self=$(cd "$self" 2>/dev/null && pwd)/${BASH_SOURCE[0]##*/}

cfg_keys='bin state_dir cooldown_file cooldown_default_s cooldown_search_s cooldown_cap_s cooldown_server_floor_s cooldown_server_cap_s page_cap log_max_lines log_keep_lines etag_max_age_min etag_max_mib'
st=${XDG_STATE_HOME:-${HOME:+$HOME/.local/state}}
declare -A cv cl cs cfd=([bin]=gh [state_dir]=${st:+$st/source-control} [cooldown_file]=''
  [cooldown_default_s]=900 [cooldown_search_s]=61 [cooldown_cap_s]=3600 [cooldown_server_floor_s]=60
  [cooldown_server_cap_s]=900 [page_cap]=100 [log_max_lines]=20000
  [log_keep_lines]=10000 [etag_max_age_min]=1440 [etag_max_mib]=128)
cfg_ok() {
  case $1 in
    bin) [[ -n $2 && $2 != *[$'\t\n']* ]] && type -P "$2" >/dev/null ;;
    state_dir) [[ $2 == /* ]] ;;
    cooldown_file) [[ -z $2 || $2 == /* ]] ;;
    page_cap) [[ $2 =~ ^[1-9][0-9]{0,5}$ ]] ;;
    cooldown_*) [[ $2 =~ ^[1-9][0-9]{0,8}$ ]] && { [[ ${3:-} == env ]] || ((10#$2 >= cfd[$1])); } ;;
    *) [[ $2 =~ ^[1-9][0-9]{0,8}$ ]] ;;
  esac
}
cfg_set() { cv[$1]=$2 cl[$1]=$3 cs[$1]=$4; }
cfg_warn() {
  printf 'gh-reads: %s\n' "$1" >&2
  cw+="!$1"$'\n'
}
cfg_file() {
  local recs k v
  [[ -f $2 && -n $awkp ]] || return 0
  if ! recs=$(LC_ALL=C awk -v STRICT=1 -f "$awkp" <"$2" 2>/dev/null); then
    cfg_warn "$2 does not parse as YAML; its settings are ignored"
    return 0
  fi
  while IFS=$'\t' read -r k v; do
    [[ -n $v && " $cfg_keys " == *" $k "* ]] || continue
    if [[ " bin state_dir cooldown_file " == *" $k "* ]]; then
      cfg_warn "$2: $k names a path or command, so only GHX_${k^^} in the environment sets it; ignored"
    elif cfg_ok "$k" "$v" "$1"; then
      cfg_set "$k" "$v" "$1" "$2"
    else
      cfg_warn "$2: $k: $v is not valid; using the default"
      cfg_set "$k" "${cfd[$k]}" default ''
    fi
  done <<<"$recs"
}
cfg_bits() {
  local f fs=("$1/AGENTS.md" "$1/CLAUDE.md")
  [[ $2 == - ]] || fs+=("$1/$2/github-access.yaml" "$1/$2/github-access.local.yaml")
  cb=''
  for f in "${fs[@]}"; do
    if [[ -e $f ]]; then
      cb+='1'
      [[ -n $3 && $f -nt $3 ]] && return 1
    else cb+='0'; fi
  done
  return 0
}
cfg_load() {
  local root c='' sig bits home k v l s resolver=${self%/*}/resolve-convention-home.sh
  cw=''
  for k in $cfg_keys; do cfg_set "$k" "${cfd[$k]}" default ''; done
  awkp=${self%/*}/yaml-subset.awk
  [[ -r $awkp ]] || awkp=''
  [[ -r $resolver ]] || resolver=''
  root=${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null)}
  if [[ -n $root && -d $root ]]; then
    s=${GHX_STATE_DIR:-${cfd[state_dir]}}
    [[ -n $s ]] && k=$(printf '%s' "$root" | key) && c=$s/gh-reads.config/$k
    if [[ -n $c && -f $c && ! $self -nt $c ]] && { read -r sig bits home <"$c"; } 2>/dev/null &&
      [[ $sig == "#v$reads_version" ]] && cfg_bits "$root" "$home" "$c" && [[ $cb == "$bits" ]]; then
      while IFS=$'\x1f' read -r k v l s; do
        if [[ $k == '!'* ]]; then printf 'gh-reads: %s\n' "${k#!}" >&2; else cfg_set "$k" "$v" "$l" "$s"; fi
      done < <(tail -n +2 "$c")
    else
      home=docs/conventions
      if [[ -n $resolver ]]; then
        s=$("$BASH" "$resolver" --root "$root" 2>/dev/null)
        case $? in 0) home=$s ;; 4 | 5) home=- ;; *) ;; esac
      fi
      if [[ $home != - ]]; then
        cfg_file team "$root/$home/github-access.yaml"
        cfg_file personal "$root/$home/github-access.local.yaml"
      fi
      if [[ -n $c && -n $awkp && -n $resolver ]] && cfg_bits "$root" "$home" '' && mkdir -p "${c%/*}" 2>/dev/null; then
        {
          printf '#v%s %s %s\n' "$reads_version" "$cb" "$home"
          printf '%s' "$cw"
          for k in $cfg_keys; do printf '%s\x1f%s\x1f%s\x1f%s\n' "$k" "${cv[$k]}" "${cl[$k]}" "${cs[$k]}"; done
        } >"$c.tmp$$" && mv -f "$c.tmp$$" "$c"
      fi
    fi
  fi
  for k in $cfg_keys; do
    s=GHX_${k^^}
    v=${!s:-}
    [[ -n $v ]] || continue
    if cfg_ok "$k" "$v" env; then
      cfg_set "$k" "$v" env "$s"
    else
      printf 'gh-reads: %s=%s is not a valid %s; using the default\n' "$s" "$v" "$k" >&2
      cfg_set "$k" "${cfd[$k]}" default ''
    fi
  done
}
cfg_load
bin=${cv[bin]} st=${cv[state_dir]} cdf=${cv[cooldown_file]} default_s=${cv[cooldown_default_s]}
search_s=${cv[cooldown_search_s]} cap_s=${cv[cooldown_cap_s]} se_floor=${cv[cooldown_server_floor_s]}
se_cap=${cv[cooldown_server_cap_s]}

mode=run
case ${1:-} in
  --config)
    shift
    ks=${*:-$cfg_keys}
    for k in $ks; do
      [[ " $cfg_keys " == *" $k "* ]] || { echo "usage: gh-reads.sh --config [key ...]; keys: $cfg_keys" >&2 && exit 2; }
      printf '%s\t%s\t%s\t%s\n' "$k" "${cv[$k]}" "${cl[$k]}" "${cs[$k]}"
    done
    exit 0
    ;;
  --gate)
    [[ ${2:-} == -- ]] || { echo 'usage: gh-reads.sh --gate -- <gh argv>' >&2 && exit 2; }
    mode=gate
    shift 2
    ;;
  --record)
    in_rc=${2:-} in_err=${3:-} in_h='' in_b=''
    shift 3 2>/dev/null || set --
    [[ ${1:-} != -- && $# -gt 0 ]] && in_h=$1 && shift
    [[ ${1:-} != -- && $# -gt 0 ]] && in_b=$1 && shift
    [[ $in_rc =~ ^[0-9]{1,3}$ && ${1:-} == -- ]] ||
      { echo 'usage: gh-reads.sh --record RC ERRFILE [HEADERSFILE] [BODYFILE] -- <gh argv>' >&2 && exit 2; }
    mode=record
    shift
    ;;
  --budget)
    mode=budget b_res=core
    shift
    [[ -n ${1:-} && $1 != --host ]] && b_res=$1 && shift
    [[ ${1:-} == --host && -n ${2:-} ]] && GH_HOST=$2 && shift 2
    [[ $# == 0 && $b_res =~ ^[a-z_]+$ ]] || { echo 'usage: gh-reads.sh --budget [resource] [--host H]' >&2 && exit 2; }
    ;;
  *) ;;
esac
classify "$@"
[[ $mode == budget ]] && read=1

# --repo takes [HOST/]OWNER/REPO or a URL: https://github.com/cli/cli/blob/trunk/internal/ghrepo/repo.go
repohost() {
  local h=${1%%/*}
  if [[ $1 == *://* || $1 == git@* ]]; then
    h=${1#*://} h=${h%%/*} h=${h##*@} h=${h%%:*}
  elif [[ $1 != */*/* ]]; then return 0; fi
  [[ -z $h ]] || host=${h#www.}
}
host=${GH_HOST:-github.com} hv=''
for w in "$@"; do
  if [[ -n $hv ]]; then
    if [[ $hv == h ]]; then host=${w%%/*}; else repohost "$w"; fi
    hv=''
    continue
  fi
  case $w in
    --hostname) hv=h ;;
    -R | --repo) hv=r ;;
    --hostname=*) host=${w#--hostname=} ;;
    --repo=*) repohost "${w#--repo=}" ;;
    *) ;;
  esac
done
host=${host,,}
host=${host//[^a-z0-9.-]/_}
unset hv w

bail() {
  [[ $mode == run ]] && exec "$bin" "$@"
  [[ $mode == budget ]] && printf '%s remaining=unknown (no writable state folder)\n' "$b_res"
  exit 0
}
[[ -n $st ]] || bail "$@"
mkdir -p "$st" 2>/dev/null && [[ -w $st ]] || bail "$@"
v1=$st/gh-calls.v1.log cache=$st/gh-etag
lk=0
command -v flock >/dev/null 2>&1 && exec 9>>"$st/gh-calls.log.lock" && lk=1
tag=${GHX_TAG:-untagged}
tag=${tag//[[:space:]]/_}
sfx='' tk=-
[[ $host == github.com ]] || sfx+=-$host
case $host in
  github.com | *.ghe.com | github.localhost) tok="${GH_TOKEN:-${GITHUB_TOKEN:-}}" ;;
  *) tok="${GH_ENTERPRISE_TOKEN:-${GITHUB_ENTERPRISE_TOKEN:-}}" ;;
esac
if [[ -n $tok ]]; then
  if k=$(printf '%s' "$tok" | key); then tk=${k:0:12}; else tk='env'; fi
  sfx+=-$tk
fi
unset tok k
[[ -z $sfx ]] || cdf=''

if [[ $mode == budget ]]; then
  now=$(date -u +%s)
  awk -F'\t' -v h="$host" -v t="$tk" -v r="$b_res" -v now="$now" '
    $1 !~ /^#/ && $12 == h && $13 == t && $7 == r && $8 ~ /^[0-9]+$/ {rem = $8; rst = $9; at = $1}
    END {
      if (rem == "") printf "%s remaining=unknown (no logged answer for %s %s)\n", r, h, t
      else if (rst ~ /^[0-9]+$/ && rst + 0 <= now + 0) printf "%s remaining=unknown (window reset at %s; last %s at %s)\n", r, rst, rem, at
      else printf "%s remaining=%s reset=%s at=%s\n", r, rem, rst, at
    }' "$v1" 2>/dev/null || printf '%s remaining=unknown (no call log)\n' "$b_res"
  exit 0
fi

logline() {
  local -a f
  local t e=${ep//[[:space:]]/ } i
  t=$(date -u +%FT%TZ)
  f=("$t" "$tag" "$kind" "$e" "$1" "$2" "${3:--}" "${4:--}" "${5:--}" "${6:--}")
  [[ -s $v1 ]] || printf '#gh-calls v1\n' >>"$v1"
  i=$(printf '%s\t' "${f[@]}" "$7" "$host")
  ((lk)) && flock 9
  printf '%s%s\n' "$i" "$tk" >>"$v1"
  ((lk)) && flock -u 9
  return 0
}

cooldowncheck() {
  local cool_until=0 cool_file='' bad='' p f line u files=()
  now=$(date -u +%s)
  if [[ -n $cdf ]]; then files=("$cdf"); else for p in $pools; do files+=("$st/cooldown-$p$sfx"); done; fi
  for f in "${files[@]}"; do
    [[ -e $f || -L $f ]] || continue
    line=''
    [[ -f $f && -r $f ]] && { IFS= read -r line <"$f" || :; }
    line=${line%$'\r'}
    if [[ $line =~ ^([0-9]{1,12})(\ ([^ ]*))?(\ .*)?$ ]]; then
      u=$((10#${BASH_REMATCH[1]}))
      [[ ${GHX_SE_PASS:-0} == 1 && ${BASH_REMATCH[3]} == *_server-error ]] && continue
      ((u > cool_until)) && cool_until=$u cool_file=$f
    elif [[ -z $(find "$f" -maxdepth 0 -mmin +$((cap_s / 60)) 2>/dev/null) ]]; then
      bad=$f
    fi
  done
  if [[ -n $bad ]] || ((cool_until > now)); then
    logline cooldown-skip - - - - - 0
    if [[ -n $bad ]]; then
      printf 'gh-reads: GitHub rate limit cool-down file %s does not read as "<epoch> <tag>"; not called until it is fixed, removed or %ss old\n' "$bad" "$cap_s" >&2
    else
      printf 'gh-reads: GitHub rate limit cool-down for %ss more (until epoch %s, %s); not called\n' "$((cool_until - now))" "$cool_until" "$cool_file" >&2
    fi
    exit 75
  fi
}
now=$(date -u +%s)
[[ $mode == record ]] || cooldowncheck
[[ $mode == gate ]] && exit 0

settle() {
  local rc=$1 ef=$2 sl set='' secs='' d dt p ps f t line sa='' sc='' su='' c u
  ((rc == 0)) && ef=''
  [[ -n $status || -z $ef ]] || status=$(grep -oE 'HTTP [0-9]{3}' "$ef" | tail -1 | cut -c6-)
  [[ -n $status || -n $ef ]] || return 0
  decide "$url" "$b" "$ef" "$now" "$default_s" "$default_s" "$search_s"
  ((latched)) || return 0
  if ((sec)); then
    sl=$st/secondary-last$sfx
    { read -r set secs _ <"$sl"; } 2>/dev/null
    [[ $set =~ ^[0-9]{1,12}$ && $secs =~ ^[0-9]{1,6}$ ]] && set=$((10#$set)) secs=$((10#$secs)) || set=''
    if [[ -z $set ]] || ((now >= set + secs)); then
      [[ -n $set ]] && ((now - set - secs <= 3600 && now + 2 * secs > until)) && until=$((now + 2 * secs))
      (((until - now) > cap_s)) && until=$((now + cap_s))
      printf '%s %s\n' "$now" "$((until - now))" >"$sl.tmp$$" && mv -f "$sl.tmp$$" "$sl"
    fi
  fi
  (((until - now) > cap_s)) && until=$((now + cap_s))
  if ((server)); then
    sl=$st/server-error-last$sfx
    ((lk)) && flock 9
    { read -r sa sc su _ <"$sl"; } 2>/dev/null
    [[ $sa =~ ^[0-9]{1,12}$ && $sc =~ ^[0-9]{1,6}$ && $su =~ ^[0-9]{1,12}$ ]] &&
      sa=$((10#$sa)) sc=$((10#$sc)) su=$((10#$su)) && ((sa <= now)) || sa=''
    if [[ -n $sa ]] && ((su > now)); then
      c=$sc u=$su
    else
      c=$se_floor
      [[ -n $sa ]] && ((now - sa < 3600)) && c=$((sc * 2))
      ((c > se_cap)) && c=$se_cap
      ((c < se_floor)) && c=$se_floor
      sa=$now u=$((now + c))
    fi
    ((until > u)) && u=$until
    printf '%s %s %s\n' "$sa" "$c" "$u" >"$sl.tmp$$" && mv -f "$sl.tmp$$" "$sl"
    ((lk)) && flock -u 9
    until=$u
  fi
  ps=$pool
  [[ $pool == '*' ]] && ps=$all_pools
  [[ -n $cdf ]] && ps=cooldown_file
  for p in $ps; do
    f=$st/cooldown-$p$sfx
    [[ $p == cooldown_file ]] && f=$cdf
    if [[ -L $f ]] && t=$(readlink "$f"); then
      [[ $t == /* ]] || t=${f%/*}/$t
      f=$t
    fi
    u=$until line=$tag
    ((server)) && line+=_server-error
    d='' dt=''
    { read -r d dt _ <"$f"; } 2>/dev/null
    d=${d%$'\r'} dt=${dt%$'\r'}
    if [[ $d =~ ^[0-9]{1,12}$ ]] && ((10#$d > now)); then
      d=$((10#$d))
      if ((d >= u)); then
        { ((server)) || [[ $dt != *_server-error ]]; } && continue
        u=$d
      elif ((server)) && [[ $dt != *_server-error ]]; then
        line=${dt:-$tag}
      fi
    fi
    line="$u $line"
    printf '%s\n' "$line" >"$f.tmp$$" && mv -f "$f.tmp$$" "$f"
  done
  printf 'gh-reads: GitHub %s pause %ss for a %s (%s pool%s, until epoch %s from %s)\n' \
    "$([[ $mode == run ]] && ((read)) && echo reads || echo calls)" "$((until - now))" \
    "$( ((server)) && echo "server error with a Retry-After" || echo "rate limit")" \
    "$([[ $pool == '*' ]] && echo every || echo "$pool")" "$([[ $pool == '*' ]] && echo s)" "$until" "$src" >&2
}

if [[ $mode == record ]]; then
  status='' newtag='' res='' used='' reset='' ra='' remaining='' limit='' b=${in_b:-} latched=0 server=0
  [[ -n $in_h && -r $in_h ]] && hdrs <"$in_h"
  ef=''
  [[ -n $in_err && -r $in_err ]] && ef=$in_err
  settle "$in_rc" "$ef"
  s=${status:-$( ((in_rc == 0)) && echo ok || echo "rc$in_rc")}
  ((latched && in_rc != 0)) && s+=$( ((server)) && echo -server-error || echo -ratelimited)
  logline "$s" - "$res" "$remaining" "$reset" "$used" -
  exit 0
fi

if [[ -z $(find "$st/.upkeep" -mmin -60 2>/dev/null) ]]; then
  : >"$st/.upkeep"
  if [[ -d $cache ]]; then
    find "$cache" -type f -mmin +"${cv[etag_max_age_min]}" -exec rm -f {} + 2>/dev/null
    kb=$(du -sk "$cache" 2>/dev/null | cut -f1)
    if ((${kb:-0} > cv[etag_max_mib] * 1024)); then
      n=$(find "$cache" -type f | wc -l)
      # shellcheck disable=SC2012 # entry names are hex digests; ls -tr is the portable oldest-first listing
      (cd "$cache" && ls -1tr | head -n "$((n / 2))" | xargs rm -f --)
    fi
  fi
  mx=${cv[log_max_lines]} keep=${cv[log_keep_lines]}
  ((keep > mx)) && keep=$mx
  ((lk)) && flock 9
  [[ -f $v1 ]] && (($(wc -l <"$v1") > mx)) && { printf '#gh-calls v1\n' && tail -n "$keep" "$v1"; } >"$v1.tmp$$" && mv "$v1.tmp$$" "$v1"
  ((lk)) && flock -u 9
  rec=''
  { IFS= read -r rec <"$st/gh-reads.path"; } 2>/dev/null
  rv=$(grep -m1 -oE '^reads_version=[0-9]+' "$rec" 2>/dev/null)
  rv=${rv#reads_version=}
  if [[ $rec != "$self" ]] && ((${rv:-0} < reads_version)); then
    printf '%s\n' "$self" >"$st/gh-reads.path.tmp$$" && mv -f "$st/gh-reads.path.tmp$$" "$st/gh-reads.path"
  fi
fi

tmp=$(mktemp -d "${TMPDIR:-/tmp}/gh-reads.XXXXXX") || exec "$bin" "$@"
trap 'rm -rf "$tmp"' EXIT
parse=0 paged=0
if [[ ${1:-} == api && ${ep%%\?*} != */logs ]]; then
  if ((! paginate)); then
    parse=1
  elif ((read && ! filt && ! inc)) && { [[ $kind == rest ]] || command -v jq >/dev/null 2>&1; }; then
    parse=1 paged=1
  fi
fi

whole() {
  local c
  ((filt)) && return 0
  awk -v n="$1" 'NR > n {exit} tolower($0) ~ /^content-type: *application\/(json|vnd\.github(\.v[0-9]+)?\+json) *(;|\r?$)/ {f = 1; exit} END {exit !f}' "$2" || return 0
  command -v jq >/dev/null 2>&1 || return 1
  c=$(LC_ALL=C tr -d ' \t\r\n' <"$3" | head -c 1)
  [[ $c != '{' && $c != '[' ]] || jq empty "$3" >/dev/null 2>&1
}

fetch() {
  local -a a=("$@")
  local n='' etag k t0 s
  cf='' hit=- b='' split=0
  rm -f "$tmp/c"
  if ((parse)); then
    ((inc)) || a=(api -i "${@:2}")
    if ((read)) && [[ $kind == rest && $ep != rate_limit* && ${GHX_ETAG:-1} != 0 ]] &&
      k=$( (
        printf 'whole\0'
        ((! paged)) || printf 'page\0'
        ((! inc)) || printf 'include\0'
        printf '%s\0' "$host" "$@"
      ) | key) && mkdir -p "$cache"; then
      cf=$cache/$k
      [[ -s $cf ]] && cp "$cf" "$tmp/c" 2>/dev/null && IFS= read -r etag <"$tmp/c" && [[ -n $etag ]] &&
        if ((inc)); then a=(api -H "If-None-Match: $etag" "${@:2}"); else a=(api -i -H "If-None-Match: $etag" "${@:2}"); fi
    fi
  fi
  t0=${EPOCHREALTIME:-}
  "$bin" "${a[@]}" >"$tmp/o" 2>"$tmp/e"
  rc=$?
  ms=-
  [[ -n $t0 ]] && ms=$(((${EPOCHREALTIME/[.,]/} - ${t0/[.,]/}) / 1000))
  status='' newtag='' res='' used='' reset='' ra='' remaining='' limit='' nexturl=''
  ((parse)) && n=$(awk '/^\r?$/ {print NR; exit}' "$tmp/o")
  if [[ -n $n ]]; then
    split=1
    hdrs < <(head -n "$n" "$tmp/o")
    tail -n +"$((n + 1))" "$tmp/o" >"$tmp/b"
    b=$tmp/b
    if [[ $status == 304 && -s $tmp/c ]]; then
      if ((paged)); then
        { IFS= read -r _ && IFS= read -r nexturl; } <"$tmp/c"
        tail -n +3 "$tmp/c" >"$tmp/b"
      elif ((inc)); then
        head -n "$n" "$tmp/o" | awk 'NR == FNR { if (tolower($0) ~ /^x-ratelimit-/) fresh = fresh "\n" $0; next }
          FNR == 1 { next }
          !body && /^\r?$/ { printf "%s", fresh; body = 1 }
          !body && tolower($0) ~ /^x-ratelimit-/ { next }
          { printf "%s%s", (FNR > 2 ? "\n" : ""), $0 }' - "$tmp/c" >"$tmp/b" && mv "$tmp/b" "$tmp/o"
      else tail -n +2 "$tmp/c" >"$tmp/b"; fi
      rc=0 hit=hit
      : >"$tmp/e"
      touch "$cf" 2>/dev/null
    elif [[ -n $cf && $rc == 0 && $status == 200 && -n $newtag ]] && whole "$n" "$tmp/o" "$tmp/b"; then
      { printf '%s\n' "$newtag" && { ((! paged)) || printf '%s\n' "$nexturl"; } && cat "$( ((inc)) && echo "$tmp/o" || echo "$tmp/b")"; } >"$cf.tmp$$" && mv "$cf.tmp$$" "$cf" && hit=store
    fi
  fi
  latched=0 server=0
  settle "$rc" "$tmp/e"
  s=$status
  [[ -n $s ]] || s=$( ((rc == 0)) && echo ok || echo "rc$rc")
  ((latched && rc != 0)) && s+=$( ((server)) && echo -server-error || echo -ratelimited)
  logline "$s" "$hit" "$res" "$remaining" "$reset" "$used" "$ms"
}

if ((! paged)); then
  fetch "$@"
  if ((split && ! inc)); then cat "$tmp/b"; else cat "$tmp/o"; fi
  cat "$tmp/e" >&2
  exit "$rc"
fi

# shellcheck disable=SC2016 # a jq program, expanded by jq
curprog='first(.. | objects | select(has("pageInfo")) | .pageInfo) | select(.hasNextPage == true) | .endCursor | strings'
cap=${cv[page_cap]}
if [[ $kind == rest && " ${pa[*]}" != *per_page=* ]]; then
  for i in "${!pa[@]}"; do
    [[ ${pa[i]} == "$url" ]] && pa[i]+=$([[ $url == *\?* ]] && echo '&' || echo '?')per_page=100 && break
  done
fi
cur=("${pa[@]}") pages=0
while :; do
  ((pages)) && cooldowncheck
  fetch "${cur[@]}"
  if ((rc != 0 || ! split)); then
    ((split)) || cat "$tmp/o"
    cat "$tmp/e" >&2
    exit "$rc"
  fi
  pages=$((pages + 1))
  mv "$tmp/b" "$tmp/p$pages"
  nx=''
  if [[ $kind == rest ]]; then
    [[ -n $nexturl ]] && nx=$nexturl && cur=("${kp[@]}" "$nx") ep=$nx
  else
    nx=$(jq -r "$curprog" "$tmp/p$pages" 2>/dev/null) && [[ -n $nx ]] && cur=("${pc[@]}" -f "endCursor=$nx")
  fi
  [[ -n $nx ]] || break
  if ((pages >= cap)); then
    printf 'gh-reads: %s has more than %s pages (the page cap, github-access key page_cap); printed nothing rather than part of the answer\n' "$url" "$cap" >&2
    exit 1
  fi
done

arrays=1
for ((i = 1; i <= pages; i++)); do
  [[ $(head -c 1 "$tmp/p$i") == '[' && $(tail -c 1 "$tmp/p$i") == ']' ]] || arrays=0
done
if ((slurp)); then
  printf '['
  for ((i = 1; i <= pages; i++)); do
    ((i > 1)) && printf ','
    cat "$tmp/p$i"
  done
  printf ']'
elif [[ $kind == rest ]] && ((arrays)); then
  sep=''
  printf '['
  for ((i = 1; i <= pages; i++)); do
    body=$(<"$tmp/p$i")
    body=${body:1:${#body}-2}
    [[ -n $body ]] && printf '%s%s' "$sep" "$body" && sep=,
  done
  printf ']'
else
  for ((i = 1; i <= pages; i++)); do cat "$tmp/p$i"; done
fi
exit 0
