#!/usr/bin/env bash
# GENERATED from lib/gh-reads.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# A 304 replay costs no rate limit:
# https://docs.github.com/en/rest/using-the-rest-api/best-practices-for-using-the-rest-api#use-conditional-requests-if-appropriate
# shellcheck disable=SC2292 # [ ] on purpose: sh and bash 3 must parse this line to reach the plain-gh fallback
[ "${BASH_VERSINFO:-0}" -ge 4 ] 2>/dev/null || exec gh "$@"
set -u

fieldq() { [[ $1 == query=* ]] && q=${1#query=} && [[ $q == @* && -r ${q#@} ]] && q=$(head -c 400 -- "${q#@}"); }
inputq() { [[ -r $1 && $(head -c 400 -- "$1") =~ \"query\"[[:space:]]*:[[:space:]]*\"(.*) ]] && q=${BASH_REMATCH[1]}; }

kind=other ep="${1:-} ${2:-}" method=GET xm='' fields=0 paginate=0 inc=0 read=0 pos=() skip='' q=''
if [[ ${1:-} == api ]]; then
  for w in "${@:2}"; do
    if [[ -n $skip ]]; then
      case $skip in
        -X) xm=${w^^} ;;
        -f) fieldq "$w" ;;
        -i) inputq "$w" ;;
        *) ;;
      esac
      skip=''
      continue
    fi
    case $w in
      -X | --method) skip=-X ;;
      -f | --raw-field | -F | --field) skip=-f fields=1 ;;
      --input) skip=-i fields=1 ;;
      -H | --header | -q | --jq | -t | --template | --cache | -p | --preview | --hostname) skip=x ;;
      --method=*) xm=${w#--method=} xm=${xm^^} ;;
      -X?*) xm=${w#-X} xm=${xm^^} ;;
      --raw-field=* | --field=*) fields=1 && fieldq "${w#*=}" ;;
      -f?* | -F?*) fields=1 && fieldq "${w:2}" ;;
      --input=*) fields=1 && inputq "${w#--input=}" ;;
      --paginate) paginate=1 ;;
      -i | --include) inc=1 ;;
      -*) ;;
      *) pos+=("$w") ;;
    esac
  done
  ep=${pos[0]:-?}
  method=${xm:-GET}
  [[ -z $xm ]] && ((fields)) && method=POST
  if [[ $ep == graphql ]]; then
    kind=graphql
    [[ $q =~ ^[[:space:]]*(query([^A-Za-z0-9_]|$)|\{) ]] && read=1
    [[ $q =~ query[[:space:]]+([A-Za-z_][A-Za-z0-9_]*) ]] && ep="graphql:${BASH_REMATCH[1]}"
  else
    kind=rest
    [[ $method == GET ]] && read=1
  fi
else
  case "${1:-} ${2:-}" in search\ * | *\ view | *\ list | *\ status | *\ checks | *\ diff) read=1 ;; *) ;; esac
  case "${1:-}" in pr | issue | search | project | label | repo) kind=graphql ;; run | workflow | release | variable | secret | cache) kind=rest ;; *) ;; esac
fi
((read)) || exec gh "$@"
umask 077

host=${GH_HOST:-github.com} hv=''
for w in "$@"; do
  if [[ -n $hv ]]; then
    [[ $hv == h || $w == */*/* ]] && host=${w%%/*}
    hv=''
    continue
  fi
  case $w in
    --hostname) hv=h ;;
    -R | --repo) hv=r ;;
    --hostname=*) host=${w#--hostname=} ;;
    --repo=*/*/*) w=${w#--repo=} host=${w%%/*} ;;
    *) ;;
  esac
done
host=${host,,}
host=${host//[^a-z0-9.-]/_}
unset hv w

st=${XDG_STATE_HOME:-${HOME:+$HOME/.local/state}}
[[ -n $st ]] || exec gh "$@"
st=$st/source-control
mkdir -p "$st" 2>/dev/null && [[ -w $st ]] || exec gh "$@"
log=$st/gh-calls.log cache=$st/gh-etag
tag=${GHX_TAG:-untagged}
tag=${tag//[[:space:]]/_}
if command -v sha1sum >/dev/null 2>&1; then
  key() { sha1sum | cut -c1-40; }
elif command -v shasum >/dev/null 2>&1; then
  key() { shasum -a 1 | cut -c1-40; }
else key() { return 1; }; fi
stop=$st/cooldown
[[ $host == github.com ]] || stop+=-$host
tok="${GH_TOKEN:-${GITHUB_TOKEN:-}}"
[[ -n $tok ]] && { k=$(printf '%s' "$tok" | key) && stop+=-${k:0:12} || stop+=-env; }
unset tok k

logline() {
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$(date -u +%FT%TZ)" "$tag" "$kind" "${ep//[[:space:]]/ }" \
    "$1" "$2" "${3:--}" "${4:--}" "${5:--}" "$6" >>"$log"
}

now=$(date -u +%s)
if { read -r until _ <"$stop"; } 2>/dev/null && [[ $until =~ ^[0-9]+$ ]] && ((until > now)); then
  logline cooldown-skip - - - - 0
  printf 'gh-reads: GitHub rate limit cool-down for %ss more (until epoch %s, %s); not called\n' \
    "$((until - now))" "$until" "$stop" >&2
  exit 75
fi

if [[ -z $(find "$st/.upkeep" -mmin -60 2>/dev/null) ]]; then
  : >"$st/.upkeep"
  if [[ -d $cache ]]; then
    find "$cache" -type f -mmin +1440 -exec rm -f {} + 2>/dev/null
    kb=$(du -sk "$cache" 2>/dev/null | cut -f1)
    if ((${kb:-0} > 131072)); then
      n=$(find "$cache" -type f | wc -l)
      # shellcheck disable=SC2012 # entry names are hex digests; ls -tr is the portable oldest-first listing
      (cd "$cache" && ls -1tr | head -n "$((n / 2))" | xargs rm -f --)
    fi
  fi
  [[ -f $log ]] && (($(wc -l <"$log") > 20000)) && tail -n 10000 "$log" >"$log.tmp$$" && mv "$log.tmp$$" "$log"
fi

tmp=$(mktemp -d "${TMPDIR:-/tmp}/gh-reads.XXXXXX") || exec gh "$@"
trap 'rm -rf "$tmp"' EXIT
args=("$@") cf='' parse=0
if [[ ${1:-} == api && $paginate == 0 && ${ep%%\?*} != */logs ]]; then
  parse=1
  if ((! inc)); then
    args=(api -i "${@:2}")
    if [[ $kind == rest && $ep != rate_limit* && ${GHX_ETAG:-1} != 0 ]] && k=$(printf '%s\0' "$host" "$@" | key) && mkdir -p "$cache"; then
      cf=$cache/$k
      [[ -s $cf ]] && cp "$cf" "$tmp/c" 2>/dev/null && IFS= read -r etag <"$tmp/c" && [[ -n $etag ]] &&
        args=(api -i -H "If-None-Match: $etag" "${@:2}")
    fi
  fi
fi

t0=${EPOCHREALTIME:-}
gh "${args[@]}" >"$tmp/o" 2>"$tmp/e"
rc=$?
ms=-
[[ -n $t0 ]] && ms=$(((${EPOCHREALTIME/[.,]/} - ${t0/[.,]/}) / 1000))
status='' res='' used='' reset='' ra='' newtag='' hit=-
n=''
((parse)) && n=$(awk '/^\r?$/ {print NR; exit}' "$tmp/o")
if [[ -n $n ]]; then
  IFS=$'\t' read -r status newtag res used reset ra < <(head -n "$n" "$tmp/o" | tr -d '\r' | awk '
    NR==1 {st=$2}
    tolower($1)=="etag:" {sub(/^[^:]*: */, ""); et=$0}
    tolower($1)=="x-ratelimit-resource:" {rs=$2}
    tolower($1)=="x-ratelimit-used:" {us=$2}
    tolower($1)=="x-ratelimit-reset:" {rt=$2}
    tolower($1)=="retry-after:" {ra=$2}
    END {printf "%s\t%s\t%s\t%s\t%s\t%s\n", st, (et == "" ? "-" : et), (rs == "" ? "-" : rs), (us == "" ? "-" : us), (rt == "" ? "-" : rt), (ra == "" ? "-" : ra)}')
  [[ $status =~ ^[0-9]{3}$ ]] || status=''
  [[ $newtag =~ ^(W/)?\"[!#-~]+\"$ ]] || newtag=''
  [[ $res =~ ^[a-z_]+$ ]] || res=''
  [[ $used =~ ^[0-9]+$ ]] || used=''
  [[ $reset =~ ^[0-9]{1,12}$ ]] || reset=''
  [[ $ra =~ ^0*([0-9]{1,6})$ ]] && ra=$((10#${BASH_REMATCH[1]})) || ra=''
  tail -n +"$((n + 1))" "$tmp/o" >"$tmp/b"
  if [[ $status == 304 && -s $tmp/c ]]; then
    tail -n +2 "$tmp/c" >"$tmp/b"
    rc=0 hit=hit
    : >"$tmp/e"
    touch "$cf" 2>/dev/null
  elif [[ -n $cf && $rc == 0 && $status == 200 && -n $newtag ]]; then
    { printf '%s\n' "$newtag" && cat "$tmp/b"; } >"$cf.tmp$$" && mv "$cf.tmp$$" "$cf" && hit=store
  fi
  if ((inc)); then cat "$tmp/o"; else cat "$tmp/b"; fi
else
  cat "$tmp/o"
fi
cat "$tmp/e" >&2
if [[ -z $status ]]; then
  if ((rc == 0)); then status=ok; else
    status=$(grep -oE 'HTTP [0-9]{3}' "$tmp/e" | tail -1 | cut -c6-)
    status=${status:-rc$rc}
  fi
fi

if ((rc != 0)); then
  s=0
  if grep -qiE 'rate limit|RATE_LIMITED|abuse detection|HTTP 429' "$tmp/e"; then
    status+=-ratelimited s=900
    grep -qiE 'secondary rate limit|abuse detection' "$tmp/e" || { [[ -n $reset ]] && ((reset > now)) && s=$((reset - now + 1)); }
  fi
  [[ -n $ra ]] && ((ra > 0)) && s=$ra
  ((s > 3600)) && s=3600
  if ((s > 0)); then
    u=$((now + s))
    { read -r cur _ <"$stop"; } 2>/dev/null && [[ $cur =~ ^[0-9]+$ ]] && ((cur > u)) && u=$cur
    printf '%s %s\n' "$u" "$tag" >"$stop.tmp$$" && mv "$stop.tmp$$" "$stop" &&
      printf 'gh-reads: GitHub reads pause for %ss (cool-down until epoch %s, %s)\n' "$((u - now))" "$u" "$stop" >&2
  fi
fi
logline "$status" "$hit" "$res" "$used" "$reset" "$ms"
exit "$rc"
