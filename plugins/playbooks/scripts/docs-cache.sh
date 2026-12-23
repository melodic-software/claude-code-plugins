#!/usr/bin/env bash
# GENERATED from lib/docs-cache.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# Exit codes:
#   0  done
#   1  miss: no usable entry for the key, or an unknown section id
#   2  fatal (bad arguments, jq missing, nothing stored)

# jq filters and the spine's backticks are literal text.
# shellcheck disable=SC2016
DC_STORE_VERSION=2

DC_CONFIG_KEYS=(cache_dir ttl_seconds whole_page_bytes escalate_section_percent escalate_bytes size_cap_bytes prune_grace_seconds max_page_bytes cache_enabled renderer max_notes_per_key)
DC_CONFIG_ENVS=(DOCS_CACHE_DIR DOCS_CACHE_TTL_SECONDS DOCS_CACHE_WHOLE_PAGE_BYTES DOCS_CACHE_ESCALATE_SECTION_PERCENT DOCS_CACHE_ESCALATE_BYTES DOCS_CACHE_SIZE_CAP_BYTES DOCS_CACHE_PRUNE_GRACE_SECONDS DOCS_CACHE_MAX_PAGE_BYTES DOCS_CACHE_ENABLED DOCS_CACHE_RENDERER DOCS_CACHE_MAX_NOTES_PER_KEY)
# shellcheck disable=SC2034 # read by name (dc_config_print) and by fetch-docs.sh
{
  DC_CFG_cache_dir="" DC_CFG_ttl_seconds=86400 DC_CFG_whole_page_bytes=51200 DC_CFG_escalate_section_percent=25
  DC_CFG_escalate_bytes=61440 DC_CFG_size_cap_bytes=209715200 DC_CFG_prune_grace_seconds=300
  DC_CFG_max_page_bytes=10485760 DC_CFG_cache_enabled=true DC_CFG_renderer=none DC_CFG_max_notes_per_key=20
  DC_LAYER_cache_dir=default DC_LAYER_ttl_seconds=default DC_LAYER_whole_page_bytes=default
  DC_LAYER_escalate_section_percent=default DC_LAYER_escalate_bytes=default DC_LAYER_size_cap_bytes=default
  DC_LAYER_prune_grace_seconds=default DC_LAYER_max_page_bytes=default DC_LAYER_cache_enabled=default DC_LAYER_renderer=default
  DC_LAYER_max_notes_per_key=default
}
DC_DEFAULTS=()
for DC_KV in "${DC_CONFIG_KEYS[@]:1}"; do
  DC_V="DC_CFG_$DC_KV"
  DC_DEFAULTS+=("$DC_KV=${!DC_V}")
done
unset DC_KV DC_V

dc_config_valid() {
  local type=number re='^(0|[1-9][0-9]{0,17})$'
  DC_WANT="a non-negative integer with no leading zero"
  case "$1" in
    max_page_bytes) re='^[1-9][0-9]{0,17}$' DC_WANT="a positive integer with no leading zero" ;;
    cache_dir) type=string re='.' DC_WANT="a non-empty string" ;;
    cache_enabled) type=boolean re='^(true|false)$' DC_WANT="true or false" ;;
    renderer) type=string re='^(none|firecrawl)$' DC_WANT="none or firecrawl" ;;
    *) ;;
  esac
  [[ ("$2" == text || "$2" == "$type") && "$3" =~ $re && "$3" != *[[:cntrl:]]* ]]
}

dc_config() {
  local i k kv v layer var rows="" fk ft fv
  DC_CONFIG_FILE="${XDG_CONFIG_HOME:-${HOME:-}/.config}/claude-docs-cache/config.json"
  DC_CONFIG_STATE=absent DC_CONFIG_UNKNOWN=() DC_CONFIG_WARN=()
  if [[ -f "$DC_CONFIG_FILE" ]]; then
    if rows="$(jq -rs 'if length != 1 or (.[0] | type) != "object" then error("not one object") else .[0] end
        | to_entries[] | [.key, (.value | type), (.value | if type == "string" then . else tojson end)]
        | if (.[0] + .[2]) | test("[[:cntrl:]]") then [(.[0] | gsub("[[:cntrl:]]"; "?")), "control", ""] else . end
        | join("\t")' "$DC_CONFIG_FILE" 2>/dev/null)"; then
      DC_CONFIG_STATE=read rows="${rows//$'\r'/}"
    else
      DC_CONFIG_STATE=malformed rows=""
      DC_CONFIG_WARN+=("$DC_CONFIG_FILE is not one JSON object; resolving every key without it")
    fi
  fi
  while IFS=$'\t' read -r fk _; do
    [[ -z "$fk" || " ${DC_CONFIG_KEYS[*]} " == *" $fk "* ]] || DC_CONFIG_UNKNOWN+=("$fk")
  done <<<"$rows"
  for i in "${!DC_CONFIG_KEYS[@]}"; do
    k="${DC_CONFIG_KEYS[$i]}" var="${DC_CONFIG_ENVS[$i]}" v="" layer=""
    for kv in "$@"; do
      [[ "${kv%%=*}" != "$k" || -z "${kv#*=}" ]] || v="${kv#*=}" layer=flag
    done
    if [[ -z "$layer" && -n "${!var:-}" ]]; then
      if dc_config_valid "$k" text "${!var}"; then
        v="${!var}" layer=env
      else
        DC_CONFIG_WARN+=("$var=${!var} is not $DC_WANT; ignored")
      fi
    fi
    if [[ -z "$layer" ]]; then
      while IFS=$'\t' read -r fk ft fv; do
        [[ "$fk" == "$k" ]] || continue
        if dc_config_valid "$k" "$ft" "$fv"; then
          v="$fv" layer=file
        else
          DC_CONFIG_WARN+=("$k in $DC_CONFIG_FILE is not $DC_WANT ($ft $fv); ignored")
        fi
      done <<<"$rows"
    fi
    if [[ -z "$layer" ]]; then
      layer=default v="${XDG_CACHE_HOME:-${HOME:-}/.cache}/claude-docs-cache"
      for kv in "${DC_DEFAULTS[@]}"; do [[ "${kv%%=*}" != "$k" ]] || v="${kv#*=}"; done
    fi
    printf -v "DC_CFG_$k" '%s' "$v"
    printf -v "DC_LAYER_$k" '%s' "$layer"
  done
  dc_set_dir "$DC_CFG_cache_dir"
}

dc_config_warn() {
  local w
  for w in ${DC_CONFIG_WARN[@]+"${DC_CONFIG_WARN[@]}"}; do printf 'WARNING: docs-cache config: %s\n' "$w" >&2; done
}

dc_config_print() {
  local k v l w
  for k in "${DC_CONFIG_KEYS[@]}"; do
    v="DC_CFG_$k" l="DC_LAYER_$k"
    printf '%s=%s layer=%s\n' "$k" "${!v}" "${!l}"
  done
  printf 'file: %s (%s)\n' "$DC_CONFIG_FILE" "$DC_CONFIG_STATE"
  for k in ${DC_CONFIG_UNKNOWN[@]+"${DC_CONFIG_UNKNOWN[@]}"}; do printf 'ignored: %s (unknown key in the file)\n' "$k"; done
  for w in ${DC_CONFIG_WARN[@]+"${DC_CONFIG_WARN[@]}"}; do printf 'warning: %s\n' "$w"; done
}

dc_set_dir() {
  local root="$1" v=""
  [[ ! -f "$root/store_version" ]] || read -r v <"$root/store_version"
  DC_DIR="$root"
  [[ -z "$v" || "$v" == "$DC_STORE_VERSION" ]] || DC_DIR="$root/v$DC_STORE_VERSION"
}

# Lower-case by substitution: ${x,,} needs bash 4.0, and these scripts support 3.2:
# https://tiswww.case.edu/php/chet/bash/NEWS
dc_lower() {
  local LC_ALL=C _dl_s="$2" _dl_i _dl_up=ABCDEFGHIJKLMNOPQRSTUVWXYZ _dl_lo=abcdefghijklmnopqrstuvwxyz
  if [[ "$_dl_s" == *[$_dl_up]* ]]; then
    for ((_dl_i = 0; _dl_i < 26; _dl_i++)); do
      _dl_s="${_dl_s//${_dl_up:_dl_i:1}/${_dl_lo:_dl_i:1}}"
    done
  fi
  printf -v "$1" '%s' "$_dl_s"
}

dc_utc() {
  local s="$2" z era doe yoe doy mp y m d fmt='%04d%02d%02d%02d%02d.%02d'
  [[ "$3" != iso ]] || fmt='%04d-%02d-%02dT%02d:%02d:%02dZ'
  z=$((s / 86400 + 719468))
  era=$((z / 146097))
  doe=$((z - era * 146097))
  yoe=$(((doe - doe / 1460 + doe / 36524 - doe / 146096) / 365))
  doy=$((doe - (365 * yoe + yoe / 4 - yoe / 100)))
  mp=$(((5 * doy + 2) / 153))
  d=$((doy - (153 * mp + 2) / 5 + 1))
  m=$((mp < 10 ? mp + 3 : mp - 9))
  y=$((yoe + era * 400 + (m <= 2)))
  s=$((s % 86400))
  # shellcheck disable=SC2059 # fmt is one of the two literal formats above
  printf -v "$1" "$fmt" "$y" "$m" "$d" $((s / 3600)) $((s % 3600 / 60)) $((s % 60))
}

dc_now() {
  if [[ "${DOCS_CACHE_NOW:-}" =~ ^[0-9]+$ ]]; then DC_NOW="$DOCS_CACHE_NOW"; else DC_NOW="$(date +%s)"; fi
  DC_NOW_ISO=""
  dc_utc DC_NOW_ISO "$DC_NOW" iso
}

# dc_http_date_epoch <out_var> <value>: set out_var to the Unix time of an HTTP date, 0 before 1970. A value that is
# not exactly one of the three forms returns 1 and leaves out_var alone: https://www.rfc-editor.org/rfc/rfc9110.html#section-5.6.7
dc_http_date_epoch() {
  local LC_ALL=C _hd_d='(Mon|Tue|Wed|Thu|Fri|Sat|Sun)' _hd_t='([0-9]{2}):([0-9]{2}):([0-9]{2})'
  local _hd_mon='(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)' _hd_months=JanFebMarAprMayJunJulAugSepOctNovDec
  local _hd_fix _hd_850 _hd_asc _hd_y _hd_m _hd_day _hd_h _hd_mi _hd_s _hd_now="" _hd_era _hd_yoe _hd_doy _hd_doe
  _hd_fix="^$_hd_d, ([0-9]{2}) $_hd_mon ([0-9]{4}) $_hd_t GMT\$"
  _hd_850="^(Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday), ([0-9]{2})-$_hd_mon-([0-9]{2}) $_hd_t GMT\$"
  _hd_asc="^$_hd_d $_hd_mon ( [0-9]|[0-9]{2}) $_hd_t ([0-9]{4})\$"
  if [[ "$2" =~ $_hd_fix || "$2" =~ $_hd_850 ]]; then
    _hd_day="${BASH_REMATCH[2]}" _hd_m="${BASH_REMATCH[3]}" _hd_y="${BASH_REMATCH[4]}"
    _hd_h="${BASH_REMATCH[5]}" _hd_mi="${BASH_REMATCH[6]}" _hd_s="${BASH_REMATCH[7]}"
  elif [[ "$2" =~ $_hd_asc ]]; then
    _hd_m="${BASH_REMATCH[2]}" _hd_day="${BASH_REMATCH[3]# }" _hd_h="${BASH_REMATCH[4]}"
    _hd_mi="${BASH_REMATCH[5]}" _hd_s="${BASH_REMATCH[6]}" _hd_y="${BASH_REMATCH[7]}"
  else
    return 1
  fi
  _hd_day=$((10#$_hd_day)) _hd_h=$((10#$_hd_h)) _hd_mi=$((10#$_hd_mi)) _hd_s=$((10#$_hd_s))
  [[ $_hd_day -ge 1 && $_hd_day -le 31 && $_hd_h -le 23 && $_hd_mi -le 59 && $_hd_s -le 60 ]] || return 1
  _hd_months="${_hd_months%%"$_hd_m"*}"
  _hd_m=$((${#_hd_months} / 3 + 1))
  if [[ ${#_hd_y} -eq 2 ]]; then
    [[ -n "${DC_NOW:-}" ]] || dc_now
    dc_utc _hd_now "$DC_NOW" iso
    _hd_now=$((10#${_hd_now%%-*}))
    _hd_y=$((_hd_now - _hd_now % 100 + 10#$_hd_y))
    [[ $_hd_y -le $((_hd_now + 50)) ]] || _hd_y=$((_hd_y - 100))
  fi
  _hd_y=$((10#$_hd_y))
  if [[ $_hd_y -lt 1970 ]]; then
    printf -v "$1" 0
    return 0
  fi
  _hd_y=$((_hd_y - (_hd_m <= 2)))
  _hd_era=$((_hd_y / 400))
  _hd_yoe=$((_hd_y - 400 * _hd_era))
  _hd_doy=$(((153 * (_hd_m > 2 ? _hd_m - 3 : _hd_m + 9) + 2) / 5 + _hd_day - 1))
  _hd_doe=$((365 * _hd_yoe + _hd_yoe / 4 - _hd_yoe / 100 + _hd_doy))
  printf -v "$1" '%d' $((86400 * (146097 * _hd_era + _hd_doe - 719468) + 3600 * _hd_h + 60 * _hd_mi + _hd_s))
}

dc_sha256() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum | cut -d' ' -f1; else shasum -a 256 | cut -d' ' -f1; fi
}

dc_key() {
  local url="${1%%#*}" origin
  if [[ "$url" =~ ^([A-Za-z][A-Za-z0-9+.-]*://[^/]*)(.*)$ ]]; then
    url="${BASH_REMATCH[2]}"
    dc_lower origin "${BASH_REMATCH[1]}"
    url="$origin$url"
  fi
  printf '%s\n%s' "$url" "$2" | dc_sha256
}

dc_readable() {
  local v=""
  [[ -f "$DC_DIR/store_version" ]] && read -r v <"$DC_DIR/store_version"
  [[ "$v" == "$DC_STORE_VERSION" ]]
}

dc_writable() {
  local tmp
  mkdir -p "$DC_DIR/entries" "$DC_DIR/keys" 2>/dev/null || return 1
  if [[ ! -f "$DC_DIR/store_version" ]]; then
    tmp="$DC_DIR/.tmp-version-$$-$RANDOM"
    printf '%s\n' "$DC_STORE_VERSION" >"$tmp" && mv -f "$tmp" "$DC_DIR/store_version"
    rm -f "$tmp"
  fi
  dc_readable
}

dc_entry_ok() {
  local rec
  [[ -f "$1/body" && -f "$1/map.tsv" && -f "$1/meta.json" ]] || return 1
  rec="$(jq -r --argjson v "$DC_STORE_VERSION" --arg k "$2" --arg s "$3" \
    'select(.store_version == $v and .key == $k and .sha256 == $s)
     | [.retrieved, (.content_type // ""), .format, (.title // "" | gsub("[\u001f\r\n]"; " ")),
        (.url | gsub("[\u001f\r\n]"; " "))]
     | join("\u001f")' "$1/meta.json" 2>/dev/null)"
  rec="${rec%$'\r'}"
  [[ -n "$rec" ]] || return 1
  # shellcheck disable=SC2034 # read by fetch-docs.sh, which sources this file
  IFS=$'\x1f' read -r DC_RETRIEVED DC_CTYPE DC_FORMAT DC_TITLE DC_URL <<<"$rec"
}

dc_ptr() {
  local line="" f=()
  [[ -f "$DC_DIR/keys/${1:0:16}" ]] && IFS= read -r line <"$DC_DIR/keys/${1:0:16}"
  P_LINE="$line"
  while [[ "$line" == *$'\t'* ]]; do
    f+=("${line%%$'\t'*}")
    line="${line#*$'\t'}"
  done
  f+=("$line")
  P_NAME="${f[0]}" P_EPOCH="${f[1]:-}" P_ISO="${f[2]:-}" P_VAL="${f[3]:-}" P_DATE="${f[4]:-}"
}

dc_current_map() {
  dc_ptr "$1"
  [[ "$P_NAME" =~ ^([0-9a-f]{64})-([0-9a-f]{64})$ ]] || return 1
  DC_CUR_KEY="${BASH_REMATCH[1]}"
  DC_CUR_MAP="$DC_DIR/entries/${DC_CUR_KEY:0:16}-${BASH_REMATCH[2]:0:16}/map.tsv"
  [[ -f "$DC_CUR_MAP" ]]
}

dc_write_pointer() {
  local ptmp="$DC_DIR/keys/.tmp-${1:0:16}-$$-$RANDOM" line="$2"$'\t'"$DC_NOW"$'\t'"$DC_NOW_ISO" date="${4:-}"
  [[ "$date" != *[$'\t\n\r']* ]] || date=""
  [[ -z "${3:-}$date" ]] || line+=$'\t'"${3:-}"
  [[ -z "$date" ]] || line+=$'\t'"$date"
  if ! { printf '%s\n' "$line" >"$ptmp" && mv -f "$ptmp" "$DC_DIR/keys/${1:0:16}"; }; then
    rm -f "$ptmp"
    return 1
  fi
  # shellcheck disable=SC2034 # read by fetch-docs.sh, which sources this file
  DC_VALIDATED_EPOCH="$DC_NOW" DC_VALIDATED="$DC_NOW_ISO"
}

dc_validators() {
  local v
  [[ -n "$3$4" ]] || return 0
  for v in "$@"; do [[ "$v" != *[$'\t\n\r\x1f']* ]] || return 0; done
  printf '%s\x1f%s\x1f%s\x1f%s' "$@"
}

dc_touch() {
  printf '%s\n' "$DC_NOW" 2>/dev/null >"$DC_DIR/keys/${1:0:16}.access" || true
}

dc_lookup() {
  local name="" epoch="" iso="" rest="" sdate="" key sha
  DC_ACCEPT="" DC_REQ_URL="" DC_ETAG="" DC_LM=""
  dc_readable || return 1
  dc_now
  if [[ "$1" =~ ^([0-9a-f]{64})-([0-9a-f]{64})$ ]]; then
    key="${BASH_REMATCH[1]}" sha="${BASH_REMATCH[2]}"
  elif [[ "$1" =~ ^[0-9a-f]{64}$ ]]; then
    key="$1"
  else
    return 1
  fi
  dc_ptr "$key"
  name="$P_NAME" epoch="$P_EPOCH" iso="$P_ISO" rest="$P_VAL" sdate="$P_DATE"
  [[ "$epoch" =~ ^[0-9]+$ && -n "$iso" && "$name" == "$key-"* ]] || name="" epoch="" iso="" rest="" sdate=""
  if [[ -z "${sha:-}" ]]; then
    [[ -n "$name" ]] || return 1
    sha="${name#"$key"-}"
  elif [[ "$name" != "$key-$sha" ]]; then
    epoch="" iso="" rest="" sdate=""
  fi
  [[ "$sha" =~ ^[0-9a-f]{64}$ ]] || return 1
  # shellcheck disable=SC2034 # DC_REF is read by fetch-docs.sh, which sources this file
  DC_KEY="$key" DC_ENTRY="$DC_DIR/entries/${key:0:16}-${sha:0:16}" DC_REF="$key-$sha"
  dc_entry_ok "$DC_ENTRY" "$key" "$sha" || return 1
  # shellcheck disable=SC2034 # DC_SERVER_DATE is read by fetch-docs.sh
  DC_VALIDATED_EPOCH="$epoch" DC_VALIDATED="$iso" DC_SERVER_DATE="$sdate"
  # shellcheck disable=SC2034 # read by fetch-docs.sh, which sources this file
  [[ -z "$rest" ]] || IFS=$'\x1f' read -r DC_ACCEPT DC_REQ_URL DC_ETAG DC_LM <<<"$rest"
  # shellcheck disable=SC2034 # read by fetch-docs.sh, which sources this file
  DC_QUARANTINED=0
  # shellcheck disable=SC2034
  [[ ! -f "$DC_DIR/keys/${key:0:16}.quarantine" ]] || DC_QUARANTINED=1
  dc_touch "$key"
}

dc_confirm() {
  [[ "$1" =~ ^[0-9a-f]{64}-[0-9a-f]{64}$ ]] || return 1
  dc_writable && dc_lookup "$1" || return 1
  dc_write_pointer "${1%-*}" "$1" "${2:-}" "${3:-}" || return 1
  dc_quarantine_clear "${1%-*}" "$DC_TITLE" || true
  dc_lookup "$1"
}

dc_map_file() {
  local file="$1" sdir nonl=0 rc=0
  sdir="$(mktemp -d)" || return 1
  [[ ! -s "$file" || "$(tail -c 1 "$file" | wc -l | tr -d ' ')" == 1 ]] || nonl=1
  LC_ALL=C awk -v d="$sdir" -v nonl="$nonl" '
    {
      cum[NR] = cum[NR - 1] + length($0) + 1
      # CommonMark: fences and ATX headings may be indented 0-3 spaces. A fence
      # is 3+ backticks (whose info string holds no backtick) or tildes; only a
      # bare run of the same character, at least as long, closes it.
      line = $0; sub(/\r$/, "", line)
      match(line, /^ */)
      ind = RLENGTH
      rest = substr(line, ind + 1)
      ch = substr(rest, 1, 1)
      run = 0
      if (ind <= 3 && (ch == "`" || ch == "~")) { match(rest, ch == "`" ? "^`+" : "^~+"); run = RLENGTH }
      if (fence != "") {
        if (run >= flen && ch == fence && substr(rest, run + 1) ~ /^[ \t]*$/) fence = ""
        if (n) print > (d "/" n)
        next
      }
      if (run >= 3 && !(ch == "`" && index(substr(rest, run + 1), "`"))) {
        fence = ch; flen = run
      } else if (ind <= 3 && match(rest, /^#+/) && RLENGTH <= 6 && (length(rest) == RLENGTH || substr(rest, RLENGTH + 1, 1) ~ /[ \t]/)) {
        lvl = RLENGTH
        h = substr(rest, RLENGTH + 1)
        gsub(/\t/, " ", h); sub(/[ ]+#+[ ]*$/, "", h); sub(/^[ ]+/, "", h); sub(/[ ]+$/, "", h)
        for (i = n; i >= 1; i--) if (lv[i] >= lvl && !en[i]) en[i] = NR - 1
        if (n) close(d "/" n)
        n++; lv[n] = lvl; st[n] = NR
        path[lvl] = h
        for (i = lvl + 1; i <= 6; i++) path[i] = ""
        p = ""
        for (i = 1; i <= lvl; i++) if (path[i] != "") p = p (p == "" ? "" : " > ") path[i]
        hp[n] = p
        printf "" > (d "/" n)
        next
      }
      if (n) print > (d "/" n)
    }
    END {
      if (n) close(d "/" n)
      for (i = 1; i <= n; i++) {
        if (!en[i]) en[i] = NR
        printf "%d\t%d\t%d\t%d\t%d\t%s\n", i, lv[i], st[i], en[i], cum[en[i]] - cum[st[i] - 1] - (nonl && en[i] == NR), hp[i] > (d "/rows")
      }
    }' "$file" || rc=1
  if [[ $rc -eq 0 && -s "$sdir/rows" ]]; then
    (
      cd "$sdir" || exit 1
      if command -v sha256sum >/dev/null 2>&1; then sha256sum -- [0-9]*; else shasum -a 256 -- [0-9]*; fi
    ) >"$sdir/sums" || rc=1
    [[ $rc -ne 0 ]] || awk -F'\t' -v OFS='\t' '
      NR == FNR { n = $0; sub(/^[0-9a-f]+ [ *]/, "", n); h[n] = substr($0, 1, 64); next }
      { $6 = h[$1] "\t" $6; print }' "$sdir/sums" "$sdir/rows" || rc=1
  fi
  rm -rf "$sdir"
  return "$rc"
}

dc_rename_dir() {
  if [[ -z "${DC_MV_T:-}" ]]; then
    DC_MV_T=0
    grep -q GNU <<<"$(mv --version 2>/dev/null)" && DC_MV_T=1
  fi
  if [[ $DC_MV_T -eq 1 ]]; then
    mv -T "$1" "$2" 2>/dev/null
    return
  fi
  [[ ! -e "$2" ]] || return 1
  mv "$1" "$2" 2>/dev/null || return 1
  if [[ -e "$2/${1##*/}" ]]; then
    rm -rf "${2:?}/${1##*/}"
    return 1
  fi
}

# 259 on Windows: MAX_PATH is 260 characters, one of them the terminating null:
# https://learn.microsoft.com/en-us/windows/win32/fileio/maximum-file-path-limitation
dc_path_fits() {
  local max="${DOCS_CACHE_PATH_MAX:-}" native="$DC_DIR" len
  if [[ -z "$max" ]] && command -v cygpath >/dev/null 2>&1; then max=259; fi
  [[ "$max" =~ ^[0-9]+$ ]] || return 0
  if command -v cygpath >/dev/null 2>&1; then
    native="$(cygpath -am "$DC_DIR")"
  elif [[ "$native" != /* ]]; then
    native="$PWD/$native"
  fi
  local below="/entries/0000000000000000-0000000000000000/meta.json"
  len=$((${#native} + ${#below}))
  [[ $len -gt $max ]] || return 0
  DC_ERR="path too long: entry paths under $native reach $len characters, over the limit of $max"
  return 1
}

dc_quarantine() {
  local old old_title
  dc_ptr "$1"
  old="$P_NAME"
  [[ "$old" =~ ^[0-9a-f]{64}-[0-9a-f]{64}$ && "$old" != "$2" && -n "$3" ]] || return 0
  old_title="$(dc_entry_title "$old")"
  [[ -n "$old_title" && "$old_title" != "$3" ]] || return 0
  dc_quarantine_write "$1" '{at: $at, reason: "retitled", from_entry: $fe, from_title: $ft, to_entry: $te, to_title: $tt}' \
    --arg fe "$old" --arg ft "$old_title" --arg te "$2" --arg tt "$3"
}

dc_quarantine_reason() {
  dc_readable || return 0
  dc_now
  dc_ptr "$1"
  [[ "$P_NAME" == "$1-"* ]] || return 0
  dc_quarantine_write "$1" '{at: $at, reason: $r, entry: $e, title: (if $t == "" then null else $t end)}' \
    --arg r "$2" --arg e "$P_NAME" --arg t "$(dc_entry_title "$P_NAME")"
}

dc_entry_title() {
  local t
  t="$(jq -r '.title // ""' "$DC_DIR/entries/${1:0:16}-${1:65:16}/meta.json" 2>/dev/null)"
  printf '%s' "${t%$'\r'}"
}

dc_quarantine_clear() {
  local q="$DC_DIR/keys/${1:0:16}.quarantine" rec t e
  [[ -f "$q" ]] || return 1
  rec="$(jq -r 'select(.reason != "retitled") | [(.title // ""), (.entry // "")] | join("\u001f")' "$q" 2>/dev/null)"
  rec="${rec%$'\r'}"
  [[ -n "$rec" ]] || return 1
  IFS=$'\x1f' read -r t e <<<"$rec"
  [[ -n "$t" || ! "$e" =~ ^[0-9a-f]{64}-[0-9a-f]{64}$ ]] || t="$(dc_entry_title "$e")"
  [[ "$t" == "$2" ]] || return 1
  rm -f "$q"
}

dc_quarantine_write() {
  local key="$1" filter="$2" qtmp="$DC_DIR/keys/.tmp-${1:0:16}-q-$$-$RANDOM"
  shift 2
  if jq -n --arg at "$DC_NOW_ISO" "$@" "$filter" >"$qtmp"; then
    mv -f "$qtmp" "$DC_DIR/keys/${key:0:16}.quarantine"
  fi
  rm -f "$qtmp"
}

dc_put() {
  local url="$1" fmt="$2" src="$3" ctype="${4:-}" title key tmp sha final placed=0
  DC_ERR=""
  [[ -f "$src" ]] || return 1
  dc_path_fits || return 1
  if ! dc_writable; then
    DC_ERR="unwritable, or another store_version"
    return 1
  fi
  dc_now
  key="$(dc_key "$url" "$fmt")"
  tmp="$DC_DIR/entries/.tmp-$$-$RANDOM$RANDOM"
  mkdir "$tmp" || return 1
  if ! { cp "$src" "$tmp/body" && sha="$(dc_sha256 <"$tmp/body")" && dc_map_file "$tmp/body" >"$tmp/map.tsv"; }; then
    rm -rf "$tmp"
    return 1
  fi
  final="$DC_DIR/entries/${key:0:16}-${sha:0:16}"
  if ! dc_entry_ok "$final" "$key" "$sha"; then
    title="$(awk -F'\t' 'NR == 1 { print $7; exit }' "$tmp/map.tsv")"
    [[ -n "$title" ]] || title="${5:-}"
    if ! jq -n --argjson v "$DC_STORE_VERSION" --arg k "$key" --arg u "$url" --arg f "$fmt" --arg s "$sha" \
      --argjson b "$(wc -c <"$tmp/body" | tr -d ' ')" --arg c "$ctype" --arg t "$title" --arg r "$DC_NOW_ISO" \
      'def n: if . == "" then null else . end;
       {store_version: $v, key: $k, url: $u, format: $f, sha256: $s, bytes: $b,
        content_type: ($c | n), title: ($t | n), retrieved: $r}' >"$tmp/meta.json"; then
      rm -rf "$tmp"
      return 1
    fi
    dc_rename_dir "$tmp" "$final" && placed=1
  fi
  rm -rf "$tmp"
  if ! dc_entry_ok "$final" "$key" "$sha"; then
    [[ $placed -eq 0 ]] || rm -rf "${final:?}"
    DC_ERR="the entry could not be read back from $final"
    return 1
  fi
  dc_quarantine_clear "$key" "$DC_TITLE" || dc_quarantine "$key" "$key-$sha" "$DC_TITLE"
  dc_write_pointer "$key" "$key-$sha" "${6:-}" "${7:-}" || return 1
  dc_lookup "$key-$sha" || return 1
  dc_prune >/dev/null 2>&1 || true
}

dc_slice_rows() {
  local map="$1" body="$2" id range ranges=""
  shift 2
  for id in "$@"; do
    range=""
    [[ ! "$id" =~ ^[1-9][0-9]*$ ]] || range="$(awk -F'\t' -v id="$id" '$1 == id { print $3 "," $4; exit }' "$map")"
    [[ -n "$range" ]] || {
      echo "ERROR: unknown section id: $id" >&2
      return 1
    }
    ranges+="$range "
  done
  sed -n "$(awk -v ranges="$ranges" 'BEGIN {
    n = split(ranges, r, " ")
    for (i = 1; i <= n; i++) { split(r[i], se, ","); for (l = se[1] + 0; l <= se[2] + 0; l++) { want[l] = 1; if (l > max) max = l } }
    for (l = 1; l <= max; l++) if ((l in want) && !((l - 1) in want)) { s = l; while ((l + 1) in want) l++; printf "%s,%sp;", s, l }
  }')" "$body"
}

dc_escalates() {
  local map="$1" body="$2" bytes res cnt total asked
  shift 2
  bytes="$(wc -c <"$body" | tr -d ' ')"
  [[ $bytes -gt $DC_CFG_whole_page_bytes ]] || return 1
  res="$(LC_ALL=C awk -F'\t' -v ids="$*" '
    BEGIN { n = split(ids, want, " "); for (i = 1; i <= n; i++) w[want[i]] = 1 }
    NR == FNR {
      total++
      if (($1 in w) && !($1 in got)) { got[$1] = 1; cnt++; for (l = $3; l <= $4; l++) asked[l] = 1 }
      next
    }
    (FNR in asked) { b += length($0) + 1 }
    END { for (i = 1; i <= n; i++) if (!(want[i] in got)) exit; print cnt + 0, total + 0, b + 0 }' "$map" "$body")"
  [[ -n "$res" ]] || return 1
  read -r cnt total asked <<<"$res"
  [[ $((cnt * 100)) -gt $((DC_CFG_escalate_section_percent * total)) || $asked -gt $DC_CFG_escalate_bytes ]] || return 1
  printf 'docs-cache slice: the %s requested sections (%s bytes) pass the escalation limit (more than %s%% of the page'"'"'s %s sections, or more than %s bytes); printing the whole page (%s bytes) instead\n' \
    "$cnt" "$asked" "$DC_CFG_escalate_section_percent" "$total" "$DC_CFG_escalate_bytes" "$bytes" >&2
}

DC_NOTES_LIB="$(dirname "${BASH_SOURCE[0]}")/docs-cache-notes.sh"
if [[ ! -f "$DC_NOTES_LIB" ]]; then
  echo "ERROR: docs-cache-notes.sh not found beside docs-cache.sh" >&2
  if [[ "${BASH_SOURCE[0]}" != "$0" ]]; then return 2; else exit 2; fi
fi
# shellcheck source=docs-cache-notes.sh
. "$DC_NOTES_LIB"

dc_prune_items() {
  local d dirs=()
  for d in entries summaries notes; do [[ ! -d "$DC_DIR/$d" ]] || dirs+=("$DC_DIR/$d"); done
  [[ ${#dirs[@]} -gt 0 ]] || return 0
  find "${dirs[@]}" -type f -exec wc -c {} + 2>/dev/null |
    DC_PFX="$DC_DIR/" LC_ALL=C awk '
      { n = $1; p = $0; sub(/^[ \t]*[0-9]+[ \t]+/, "", p) }
      index(p, ENVIRON["DC_PFX"]) != 1 { next }
      {
        r = substr(p, length(ENVIRON["DC_PFX"]) + 1); split(r, s, "/")
        item = (s[1] == "entries") ? s[1] "/" s[2] : r
        if (!(item in size)) order[++m] = item
        size[item] += n
      }
      END { for (i = 1; i <= m; i++) print size[order[i]] "\t" order[i] }'
}

dc_access() {
  local a=""
  [[ ! -f "$DC_DIR/keys/$1.access" ]] || read -r a <"$DC_DIR/keys/$1.access"
  [[ "$a" =~ ^[0-9]+$ ]] || a=0
  printf '%s' "$a"
}

dc_grace_ref() {
  local ref stamp
  ref="$(mktemp 2>/dev/null)" || return 1
  dc_utc stamp $((DC_NOW - DC_CFG_prune_grace_seconds)) touch
  if ! TZ=UTC0 touch -t "$stamp" "$ref" 2>/dev/null; then
    rm -f "$ref"
    return 1
  fi
  printf '%s' "$ref"
}

dc_stale() {
  local ref r
  ref="$(dc_grace_ref)" || return 1
  r="$(find "$1" -prune ! -newer "$ref" 2>/dev/null)"
  rm -f "$ref"
  [[ -n "$r" ]]
}

dc_prune_lock() {
  local lock="$DC_DIR/prune.lock" at="" seen="" new="$DC_DIR/.tmp-lock-new-$$-$RANDOM" old="$DC_DIR/.tmp-lock-$$-$RANDOM"
  DC_LOCK_OWNER="$$-$RANDOM$RANDOM"
  mkdir "$new" 2>/dev/null || return 1
  if ! { printf '%s\n' "$DC_NOW" >"$new/at" && printf '%s\n' "$DC_LOCK_OWNER" >"$new/owner"; }; then
    rm -rf "$new"
    return 1
  fi
  if [[ ! -e "$lock" ]] && dc_rename_dir "$new" "$lock"; then return 0; fi
  [[ ! -f "$lock/at" ]] || read -r at <"$lock/at"
  if { [[ "$at" =~ ^[0-9]+$ && $((DC_NOW - at)) -gt $DC_CFG_prune_grace_seconds ]] || { [[ -z "$at" ]] && dc_stale "$lock"; }; } &&
    dc_rename_dir "$lock" "$old"; then
    [[ ! -f "$old/at" ]] || read -r seen <"$old/at"
    if [[ "$seen" == "$at" ]]; then
      rm -rf "$old"
      if [[ ! -e "$lock" ]] && dc_rename_dir "$new" "$lock"; then return 0; fi
    else
      dc_rename_dir "$old" "$lock" || rm -rf "$old"
    fi
  fi
  rm -rf "$new"
  return 1
}

dc_prune_unlock() {
  local o="" gone="$DC_DIR/.tmp-unlock-$$-$RANDOM"
  [[ ! -f "$DC_DIR/prune.lock/owner" ]] || read -r o <"$DC_DIR/prune.lock/owner"
  [[ -n "$o" && "$o" == "${DC_LOCK_OWNER:-}" ]] || return 0
  if ! dc_rename_dir "$DC_DIR/prune.lock" "$gone"; then
    rm -rf "$DC_DIR/prune.lock"
    return 0
  fi
  o=""
  [[ ! -f "$gone/owner" ]] || read -r o <"$gone/owner"
  if [[ "$o" == "$DC_LOCK_OWNER" ]] || ! dc_rename_dir "$gone" "$DC_DIR/prune.lock"; then rm -rf "$gone"; fi
}

dc_prune_temps() {
  local ref
  ref="$(dc_grace_ref)" || return 0
  find "$DC_DIR" -mindepth 1 -maxdepth 3 -name '.tmp-*' -prune ! -newer "$ref" -print 2>/dev/null |
    DC_PFX="$DC_DIR/" LC_ALL=C awk '
      index($0, ENVIRON["DC_PFX"]) == 1 {
        r = substr($0, length(ENVIRON["DC_PFX"]) + 1)
        if (r ~ /^((entries|keys)\/|(summaries|notes)\/[^\/]+\/)?\.tmp-[^\/]*$/) print r
      }'
  rm -f "$ref"
}

dc_prune_expired_notes() {
  local d k16 stale_f stale_list
  [[ -d "$DC_DIR/notes" ]] || return 0
  for d in "$DC_DIR/notes"/*; do
    [[ -d "$d" ]] || continue
    k16="${d##*/}"
    [[ ! -f "$DC_DIR/keys/$k16.quarantine" ]] || continue
    dc_current_map "$k16" || continue
    stale_list="$(dc_key_stale_notes "$DC_CUR_KEY" "$DC_CUR_MAP" 0 "")"
    [[ -n "$stale_list" ]] || continue
    [[ $((DC_NOW - $(dc_access "$k16"))) -ge $DC_CFG_prune_grace_seconds ]] || continue
    while IFS= read -r stale_f; do
      [[ -n "$stale_f" ]] || continue
      printf '%s\n' "${stale_f#"$DC_DIR/"}"
    done <<<"$stale_list"
  done
}

dc_prune_measure() {
  local n
  items="$(dc_prune_items)" total=0
  while IFS=$'\t' read -r n _; do [[ -z "$n" ]] || total=$((total + n)); done <<<"$items"
}

dc_prune() {
  local items total=0 n rel k16 kind tier cur ranked snap gone expired
  dc_readable || return 0
  dc_now
  dc_prune_measure
  expired="$(dc_prune_expired_notes)"
  if [[ $total -gt $DC_CFG_size_cap_bytes || -n "$(dc_prune_temps)" || -n "$expired" ]]; then
    if ! dc_prune_lock; then
      echo "docs-cache prune: busy: another prune holds $DC_DIR/prune.lock" >&2
      printf 'total\t%s\t%s\n' "$total" "$DC_CFG_size_cap_bytes"
      return 0
    fi
    while IFS= read -r rel; do
      [[ -n "$rel" ]] || continue
      n="$(find "$DC_DIR/$rel" -type f -exec cat {} + 2>/dev/null | wc -c | tr -d ' ')"
      rm -rf "${DC_DIR:?}/$rel" 2>/dev/null && [[ ! -e "$DC_DIR/$rel" ]] || continue
      printf 'evicted\ttemp\t%s\t%s\n' "$rel" "$n"
    done < <(dc_prune_temps)
    while IFS= read -r rel; do
      [[ -n "$rel" && -f "$DC_DIR/$rel" ]] || continue
      n="$(wc -c <"$DC_DIR/$rel" | tr -d ' ')"
      rm -f "${DC_DIR:?}/$rel" 2>/dev/null && [[ ! -e "$DC_DIR/$rel" ]] || continue
      printf 'evicted\tnote\t%s\t%s\n' "$rel" "$n"
    done < <(dc_prune_expired_notes)
    dc_prune_measure
    ranked=""
    [[ $total -le $DC_CFG_size_cap_bytes ]] || while IFS=$'\t' read -r n rel; do
      [[ -n "$n" ]] || continue
      cur=0 snap=""
      case "$rel" in
        */.tmp-*) continue ;;
        entries/*)
          tier=1 k16="${rel:8:16}"
          dc_ptr "$k16"
          snap="$P_LINE"
          [[ "${P_NAME:0:16}-${P_NAME:65:16}" != "${rel#entries/}" ]] || cur=1
          ;;
        summaries/*) tier=2 k16="${rel:10:16}" ;;
        *) tier=3 k16="${rel:6:16}" ;;
      esac
      ranked+="$tier"$'\t'"$(dc_access "$k16")"$'\t'"$cur"$'\t'"$n"$'\t'"$rel"$'\t'"$k16"$'\t'"$snap"$'\n'
    done <<<"$items"
    while IFS=$'\t' read -r tier _ cur n rel k16 snap; do
      [[ $total -gt $DC_CFG_size_cap_bytes ]] || break
      [[ $((DC_NOW - $(dc_access "$k16"))) -ge $DC_CFG_prune_grace_seconds ]] || continue
      case "$tier" in
        1)
          kind=entry
          gone="$DC_DIR/entries/.tmp-evict-$$-$RANDOM$RANDOM"
          dc_rename_dir "$DC_DIR/$rel" "$gone" || continue
          dc_ptr "$k16"
          if [[ "$P_LINE" != "$snap" ]]; then
            dc_rename_dir "$gone" "$DC_DIR/$rel" || rm -rf "$gone"
            continue
          fi
          [[ $cur -eq 0 ]] || rm -f "$DC_DIR/keys/$k16"
          rm -rf "$gone"
          ;;
        *)
          kind=summary
          [[ $tier -eq 2 ]] || kind=note
          rm -f "$DC_DIR/$rel" 2>/dev/null && [[ ! -e "$DC_DIR/$rel" ]] || continue
          ;;
      esac
      total=$((total - n))
      printf 'evicted\t%s\t%s\t%s\n' "$kind" "$rel" "$n"
    done < <(printf '%s' "$ranked" | sort -t "$(printf '\t')" -k1,1n -k2,2n -k3,3n)
    dc_prune_unlock
  fi
  printf 'total\t%s\t%s\n' "$total" "$DC_CFG_size_cap_bytes"
}

dc_usage() {
  cat <<'EOF'
docs-cache.sh: store upstream docs pages and return them or their sections.

Usage:
  docs-cache.sh [--cache-dir <dir>] [threshold flags] <command> [args]

  key <url> <format>                       print the cache key
  put <url> <format> <file> [content-type] store <file> as the key's current bytes; print the key
  info <ref>                               print the entry's record as JSON
  map (<ref> | --file <path>)              print the section map:
                                           id level start end bytes sha256 heading_path
  slice (<ref> | --file <path>) <id>...    print each section: heading, body and child sections;
                                           on a page over the whole-page threshold, ids past the
                                           escalation limit print the whole page (said on stderr)
  read [--raw | --index] <ref>             the page when at most the whole-page threshold, else
                                           the section map plus, unless --raw, the stored
                                           summaries and unexpired notes in an untrusted block
                                           (--index prints a summary count and one-line note index
                                           without full note bodies)
  summary put <ref> <id> <text> [--model <m>] [--session <s>]
                                           store a one-line summary of a section
  summary get <ref> <id>                   print it in an untrusted block
  note put <ref> --model <m> --session <s> --question <q> --sections <id>[,<id>...] [--file <f>]
                                           store a note (stdin without --file); print its id.
                                           Each "quoted span" must be in a cited section's own body
  note get <ref>                           print the unexpired notes in an untrusted block
  note list <ref>                          print id, state (valid|expired|quarantined), date, cited ids
  prune                                    remove expired notes past --grace and evict least recently
                                           used items down to --max-bytes
  config                                   print each setting: <key>=<value> layer=<flag|env|file|default>,
                                           then the machine file and any key or value it ignored

  <ref> is a key (its current entry) or <key>-<sha256> (that entry).
  Each flag sets one key, over its DOCS_CACHE_* variable, then the machine file
  ${XDG_CONFIG_HOME:-$HOME/.config}/claude-docs-cache/config.json, then the default.
  --cache-dir <dir>         cache_dir (default ${XDG_CACHE_HOME:-$HOME/.cache}/claude-docs-cache)
  --whole-page-bytes <n>    whole_page_bytes: read prints the whole page up to this size (default 51200)
  --escalate-percent <p>    escalate_section_percent: slice escalates past this share of the sections (default 25)
  --escalate-bytes <n>      escalate_bytes: or past this many requested bytes (default 61440)
  --max-bytes <n>           size_cap_bytes: prune's size cap (default 209715200)
  --grace <s>               prune_grace_seconds: prune skips keys accessed this recently (default 300)
  --max-notes-per-key <n>   max_notes_per_key: valid notes kept per key on note put, 0 = unlimited (default 20)

Exit: 0 done; 1 miss or unknown section id; 2 fatal or refused.
EOF
}

dc_main() {
  set -uo pipefail
  local cmd sub map body tmp rc=0 read_mode=0 key flags=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --cache-dir) key=cache_dir ;;
      --whole-page-bytes) key=whole_page_bytes ;;
      --escalate-percent) key=escalate_section_percent ;;
      --escalate-bytes) key=escalate_bytes ;;
      --max-bytes) key=size_cap_bytes ;;
      --grace) key=prune_grace_seconds ;;
      --max-notes-per-key) key=max_notes_per_key ;;
      *) break ;;
    esac
    [[ $# -ge 2 && -n "$2" ]] || {
      echo "ERROR: $1 needs a value" >&2
      return 2
    }
    dc_config_valid "$key" text "$2" || {
      echo "ERROR: $1 needs $DC_WANT" >&2
      return 2
    }
    flags+=("$key=$2")
    shift 2
  done
  cmd="${1:-}"
  shift || true
  command -v jq >/dev/null 2>&1 || {
    echo "ERROR: jq required" >&2
    return 2
  }
  dc_config ${flags[@]+"${flags[@]}"}
  [[ "$cmd" == config ]] || dc_config_warn
  case "$cmd" in
    -h | --help)
      dc_usage
      ;;
    key)
      [[ $# -eq 2 ]] || {
        dc_usage >&2
        return 2
      }
      dc_key "$1" "$2"
      ;;
    put)
      [[ $# -ge 3 && $# -le 4 && -f "$3" ]] || {
        echo "ERROR: put needs <url> <format> <file> [content-type] and an existing file" >&2
        return 2
      }
      dc_put "$@" || {
        echo "ERROR: nothing stored in $DC_DIR (${DC_ERR:-the bytes could not be copied or mapped})" >&2
        return 2
      }
      printf '%s\n' "$DC_KEY"
      ;;
    info)
      [[ $# -eq 1 ]] || {
        dc_usage >&2
        return 2
      }
      dc_lookup "$1" || return 1
      local q=null
      [[ ! -f "$DC_DIR/keys/${DC_KEY:0:16}.quarantine" ]] || q="$(cat "$DC_DIR/keys/${DC_KEY:0:16}.quarantine")"
      jq -c --arg e "$DC_ENTRY" --arg v "$DC_VALIDATED" --arg ve "$DC_VALIDATED_EPOCH" --argjson now "$DC_NOW" \
        --arg et "$DC_ETAG" --arg lm "$DC_LM" --arg sd "$DC_SERVER_DATE" --argjson q "$q" \
        'def n: if . == "" then null else . end;
       . + {validated: ($v | n), age_seconds: (if $ve == "" then null else $now - ($ve | tonumber) end),
            etag: ($et | n), last_modified: ($lm | n), server_date: ($sd | n), quarantine: $q, entry: $e}' "$DC_ENTRY/meta.json"
      ;;
    map | slice)
      if [[ "${1:-}" == --file ]]; then
        [[ $# -ge 2 && -f "$2" ]] || {
          echo "ERROR: --file needs an existing file" >&2
          return 2
        }
        body="$2"
        shift 2
      else
        [[ $# -ge 1 ]] || {
          dc_usage >&2
          return 2
        }
        dc_lookup "$1" || return 1
        body="$DC_ENTRY/body" map="$DC_ENTRY/map.tsv"
        shift
      fi
      if [[ "$cmd" == slice && $# -eq 0 ]]; then
        echo "ERROR: slice needs a section id" >&2
        return 2
      fi
      if [[ -z "${map:-}" ]]; then
        tmp="$(mktemp)" || return 2
        dc_map_file "$body" >"$tmp" || rc=2
        map="$tmp"
      fi
      if [[ $rc -eq 0 ]]; then
        if [[ "$cmd" == map ]]; then
          cat "$map"
        elif dc_escalates "$map" "$body" "$@"; then
          cat "$body"
        else
          dc_slice_rows "$map" "$body" "$@" || rc=1
        fi
      fi
      [[ -z "${tmp:-}" ]] || rm -f "$tmp"
      return "$rc"
      ;;
    read)
      case "${1:-}" in
        --raw)
          read_mode=raw
          shift
          ;;
        --index)
          read_mode=index
          shift
          ;;
        *) ;;
      esac
      [[ $# -eq 1 ]] || {
        dc_usage >&2
        return 2
      }
      dc_lookup "$1" || return 1
      dc_read "$read_mode"
      ;;
    summary | note)
      sub="${1:-}"
      shift || true
      case "$cmd $sub $#" in
        "summary get 2" | "note get 1" | "note list 1") ;;
        "summary put "*) [[ $# -ge 3 ]] || sub="" ;;
        "note put "*) [[ $# -ge 1 ]] || sub="" ;;
        *) sub="" ;;
      esac
      [[ -n "$sub" ]] || {
        dc_usage >&2
        return 2
      }
      dc_lookup "$1" || return 1
      shift
      DC_ERR=""
      case "$cmd $sub" in
        "summary put") dc_summary_put "$@" || rc=$? ;;
        "summary get") dc_summary_get "$1" || rc=$? ;;
        "note put")
          if dc_note_put "$@"; then printf '%s\n' "$DC_NOTE_ID"; else rc=$?; fi
          ;;
        "note list") dc_notes list ;;
        *)
          if [[ "$DC_QUARANTINED" == 1 ]]; then
            dc_quarantine_note >&2
          else
            tmp="$(dc_notes get)"
            if [[ -n "$tmp" ]]; then
              dc_block_open
              printf '%s\n' "$tmp"
              dc_block_close
            fi
          fi
          ;;
      esac
      if [[ $rc -eq 1 && -z "$DC_ERR" && "$sub" != get ]]; then DC_ERR="unknown section id"; fi
      [[ -z "$DC_ERR" ]] || echo "ERROR: $DC_ERR" >&2
      return "$rc"
      ;;
    prune)
      [[ $# -eq 0 ]] || {
        dc_usage >&2
        return 2
      }
      dc_prune
      ;;
    config)
      [[ $# -eq 0 ]] || {
        dc_usage >&2
        return 2
      }
      dc_config_print
      ;;
    *)
      dc_usage >&2
      return 2
      ;;
  esac
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  dc_main "$@"
  exit $?
fi
