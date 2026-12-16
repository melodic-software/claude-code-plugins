#!/usr/bin/env bash
# Exit codes:
#   0  ran to completion (per-install verdicts, including every unverifiable
#      one, are reported in the body — a verdict is not an error)
#   2  fatal: jq or git missing, no temporary file, a usage error, a named
#      marketplace fleet-state.sh cannot read (not in known_marketplaces.json,
#      or no readable catalog), or fleet-state.sh failing on a state file
#
# Stat cache (repeat-run speedup; keeps plugin cache directories read-only):
#   On hosts whose `find` supports `-printf` (Linux, Windows Git Bash), repeat
#   runs skip re-hashing regular files whose `(size, mtime, ctime, inode, mode)`
#   are unchanged since a verified run and whose `mtime` and `ctime` seconds are
#   strictly older than that prior scan's start second (racy-git protection).
#   The disposable cache lives outside the plugin cache under
#   `CACHE_CONTENT_STAT_CACHE_DIR` (or `CLAUDE_PLUGIN_DATA`, `XDG_CACHE_HOME`,
#   `LOCALAPPDATA`, or `HOME/.cache`; set `CACHE_CONTENT_STAT_CACHE_DIR=off` to
#   disable). Every file is re-hashed on the first run per install
#   `(installPath, version, gitCommitSha, source_dir)` and on the first run
#   after each catalog refresh (`known_marketplaces.json` `lastUpdated` or
#   clone HEAD change). Blind-spot bound: matching `git status`, an in-place
#   content rewrite that preserves every stat field goes undetected until the
#   next install version or catalog refresh triggers a full re-hash.

set -uo pipefail

script_src="${BASH_SOURCE[0]}"
case "$script_src" in
  */*) script_src_dir="${script_src%/*}" ;;
  *) script_src_dir="." ;;
esac
JQ_CAPTURE="$script_src_dir/jq-capture.sh"
if [[ -f "$JQ_CAPTURE" ]]; then
  # shellcheck source=jq-capture.sh
  builtin source "$JQ_CAPTURE"
else
  echo "ERROR: jq-capture.sh not found at $JQ_CAPTURE" >&2
  exit 2
fi

git_to() {
  local __g_var="$1"
  shift
  local __g_out __g_rc=0
  __g_out=$(command git "$@") || __g_rc=$?
  printf -v "$__g_var" '%s' "${__g_out//$'\r'/}"
  return "$__g_rc"
}

to_slashes_to() {
  printf -v "$1" '%s' "${2//\\//}"
}

split_lines_to() {
  local -n __sl_out="$1"
  local -
  set -f
  local IFS=$'\n'
  # shellcheck disable=SC2206  # splitting on newline with globbing off is the point
  __sl_out=($2)
}

spool_records_to() {
  local __sr_text
  local -x LC_ALL=C
  __sr_text=$(tr '\n\0' '\001\n' <"$SPOOL")
  if [[ "$__sr_text" == *$'\x01'* ]]; then
    mapfile -d '' -t "$1" <"$SPOOL"
  else
    split_lines_to "$1" "$__sr_text"
  fi
}

FLEET_STATE="$script_src_dir/fleet-state.sh"
FLEET_STATE_ENV=()
[[ -z "${CACHE_CONTENT_INSTALLED_JSON:-}" ]] ||
  FLEET_STATE_ENV+=("FLEET_STATE_INSTALLED_JSON=$CACHE_CONTENT_INSTALLED_JSON")
[[ -z "${CACHE_CONTENT_MARKETPLACES_JSON:-}" ]] ||
  FLEET_STATE_ENV+=("FLEET_STATE_MARKETPLACES_JSON=$CACHE_CONTENT_MARKETPLACES_JSON")

MAX_REPORTED_PATHS=10

WALK_WITH_STAT=1
case "${OSTYPE:-}" in
  darwin*) WALK_WITH_STAT=0 ;;
  *) ;;
esac

STAT_CACHE_DIR=""
if [[ "${CACHE_CONTENT_STAT_CACHE_DIR+set}" == "set" ]]; then
  case "$CACHE_CONTENT_STAT_CACHE_DIR" in
    "" | off | OFF | none | NONE | 0) STAT_CACHE_DIR="" ;;
    *) to_slashes_to STAT_CACHE_DIR "$CACHE_CONTENT_STAT_CACHE_DIR" ;;
  esac
elif [[ -n "${CLAUDE_PLUGIN_DATA:-}" ]]; then
  to_slashes_to STAT_CACHE_DIR "$CLAUDE_PLUGIN_DATA/cache-content-stat"
elif [[ -n "${XDG_CACHE_HOME:-}" ]]; then
  to_slashes_to STAT_CACHE_DIR "$XDG_CACHE_HOME/harness-ops/cache-content-stat"
elif [[ -n "${LOCALAPPDATA:-}" ]]; then
  to_slashes_to STAT_CACHE_DIR "$LOCALAPPDATA/harness-ops/cache-content-stat"
elif [[ -n "${HOME:-}" ]]; then
  to_slashes_to STAT_CACHE_DIR "$HOME/.cache/harness-ops/cache-content-stat"
fi
STAT_CACHE_DIR="${STAT_CACHE_DIR%/}"

encode_cache_stem_to() {
  local __ec_var="$1" __ec_in="$2" __ec_out="" __ec_i __ec_c __ec_hex
  local LC_ALL=C
  for ((__ec_i = 0; __ec_i < ${#__ec_in}; __ec_i++)); do
    __ec_c="${__ec_in:__ec_i:1}"
    case "$__ec_c" in
      [A-Za-z0-9._-]) __ec_out+="$__ec_c" ;;
      *)
        printf -v __ec_hex '_%02x' "'$__ec_c"
        __ec_out+="$__ec_hex"
        ;;
    esac
  done
  [[ -n "$__ec_out" ]] || __ec_out="_empty"
  printf -v "$__ec_var" '%s' "$__ec_out"
}

now_epoch_sec_to() {
  if [[ -n "${EPOCHSECONDS:-}" ]]; then
    printf -v "$1" '%s' "$EPOCHSECONDS"
  else
    local __ne_now
    __ne_now=$(date +%s 2>/dev/null) || __ne_now=""
    printf -v "$1" '%s' "$__ne_now"
  fi
}

usage() {
  local text
  IFS= read -r -d '' text <<'EOF' || true
cache-content-check.sh: read-only audit of whether each plugin cache directory
holds the files of the commit its install record names.

Usage:
  cache-content-check.sh --marketplace <name> [--scope user|project|all] [--json]
  cache-content-check.sh --all [--scope user|project|all] [--json]
  cache-content-check.sh --marketplace <name> [--scope user|project|all] --ids

Default output is one JSON object (--json is accepted and changes nothing);
--all wraps one object per marketplace. --ids prints the <name>@<marketplace>
id of every stale-content install, one per line, and cannot be combined with
--all. --scope defaults to user. Plugin cache directories and marketplace
clones are never written or fetched; a disposable stat cache outside the
plugin cache speeds repeat runs (CACHE_CONTENT_STAT_CACHE_DIR=off disables it).
The install records come from fleet-state.sh beside this script.

Exit: 0 ran to completion (a per-install verdict is not an error); 2 usage
error, jq or git missing, a marketplace fleet-state.sh cannot read, or
fleet-state.sh failing on a state file.

The verdicts and JSON fields are in the plugins skill's context/script-contracts.md.
EOF
  printf '%s\n' "$text"
}

MODE="default"
TARGET=""
SCOPE="user"
IDS_MODE=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --marketplace)
      MODE="single"
      TARGET="${2:-}"
      if [[ -z "$TARGET" ]]; then
        echo "ERROR: --marketplace requires a name" >&2
        exit 2
      fi
      shift 2
      ;;
    --scope)
      SCOPE="${2:-}"
      if [[ -z "$SCOPE" ]]; then
        echo "ERROR: --scope requires user, project, or all" >&2
        exit 2
      fi
      shift 2
      ;;
    --all)
      MODE="all"
      shift
      ;;
    --ids)
      IDS_MODE="yes"
      shift
      ;;
    --json)
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      echo "ERROR: unknown argument: $1 (see --help)" >&2
      exit 2
      ;;
  esac
done

case "$SCOPE" in
  user | project | all) ;;
  *)
    echo "ERROR: unknown --scope: $SCOPE (expected user, project, or all)" >&2
    exit 2
    ;;
esac

if [[ "$MODE" == "default" ]]; then
  echo "ERROR: one of --marketplace <name> or --all is required" >&2
  exit 2
fi

if [[ -n "$IDS_MODE" && "$MODE" == "all" ]]; then
  echo "ERROR: --ids cannot be combined with --all" >&2
  echo "  Run --ids once per marketplace with --marketplace <name>." >&2
  exit 2
fi

if ! command -v jq >/dev/null 2>&1; then
  echo "ERROR: jq required (install with: winget install jqlang.jq | apt install jq | brew install jq)" >&2
  exit 2
fi
if ! command -v git >/dev/null 2>&1; then
  echo "ERROR: git required" >&2
  exit 2
fi

SPOOL=$(mktemp 2>/dev/null) || {
  echo "ERROR: could not create a temporary file (mktemp)" >&2
  exit 2
}
trap 'rm -f -- "$SPOOL" "$SPOOL".*' EXIT

fs_args=(--all)
[[ "$MODE" != "single" ]] || fs_args=(--marketplace "$TARGET")
fs_rc=0
fs_report=$(env ${FLEET_STATE_ENV[@]+"${FLEET_STATE_ENV[@]}"} "$FLEET_STATE" "${fs_args[@]}") || fs_rc=$?
if ((fs_rc > 1)) || [[ -z "$fs_report" ]]; then
  echo "ERROR: fleet-state.sh could not read the plugin state (exit $fs_rc)" >&2
  exit 2
fi
FS_LINES=""
# shellcheck disable=SC2016  # a jq program: every $var is a jq variable
jq_to FS_LINES -r --arg scope "$SCOPE" '
  (if has("marketplaces") then .marketplaces | to_entries | map({name: .key, b: .value})
   else [{name: .marketplace.name, b: .}] end)[]
  | "M\u001f\(.name)\u001f\(.b.marketplace.installLocation // "")\u001f\(.b.marketplace.error // "")\u001f\(.b.marketplace.lastUpdated // "")",
    (.b.installed[]?
     | select($scope == "all" or (if $scope == "user" then .scope == "user" else .scope != "user" end))
     | "R\u001f" + ([.id, .scope, .version, .gitCommitSha, .installPath,
                    (if .scope != "user" and (.projectPath // "") != "" and .projectPathPresent != true
                     then "absent" else "" end)]
                   | map(. // "" | tostring) | join("\u001f")))
' <<<"$fs_report" 2>/dev/null || {
  echo "ERROR: fleet-state.sh printed no usable report" >&2
  exit 2
}

walk_cache_roots() {
  if ((WALK_WITH_STAT)); then
    find "$@" \( -type f -o -type l \) \
      -not -path '*/.git/*' -not -path '*/.in_use/*' \
      -printf '%p\037%y|%s|%T@|%C@|%i|%m\0' 2>/dev/null
  else
    find "$@" \( -type f -o -type l \) \
      -not -path '*/.git/*' -not -path '*/.in_use/*' -print0 2>/dev/null
  fi
}

check_marketplace() {
  local mp="$1" install_loc="$2" records="$3" mp_last_updated="${4:-}"
  local install_loc_native
  to_slashes_to install_loc_native "$install_loc"

  local checked=0 n_match=0 n_stale=0 n_unverifiable=0 n_not_checked=0 n_skipped=0
  local records_json=""
  local stale_ids=""

  local loc_verdict=""
  if [[ -z "$install_loc_native" || ! -d "$install_loc_native" ]]; then
    loc_verdict="no-install-location"
  elif ! git -C "$install_loc_native" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    loc_verdict="not-a-git-worktree"
  fi

  local -A source_by_sha_name=() source_map_loaded=()
  load_source_map() {
    local s="$1" raw="" parsed="" entry entry_key
    local -a entries=()
    [[ -z "${source_map_loaded[$s]+set}" ]] || return 0
    source_map_loaded["$s"]=1
    git_to raw -C "$install_loc_native" show "$s:.claude-plugin/marketplace.json" 2>/dev/null || return 0
    jq_to parsed -r '
      (.plugins // [])
      | map(select((.name | type == "string") and (.source | type == "string")))
      | map([.name, .source] | join("\u001f")) # delimiter is US (0x1f), as in fleet-state.sh
      | .[]
    ' <<<"$raw" 2>/dev/null || parsed=""
    split_lines_to entries "$parsed"
    for entry in ${entries+"${entries[@]}"}; do
      [[ "$entry" == *$'\x1f'* ]] || entry+=$'\x1f'
      entry_key="$s"$'\x1f'"${entry%%$'\x1f'*}"
      [[ -n "${source_by_sha_name[$entry_key]+set}" ]] ||
        source_by_sha_name["$entry_key"]="${entry#*$'\x1f'}"
    done
  }

  local -a i_id=() i_scope=() i_version=() i_sha=() i_ipath=() i_root=()
  local -a i_verdict=() i_srcdir=()
  local id scope version sha install_path absent
  local install_path_native pre_verdict
  while IFS=$'\x1f' read -r id scope version sha install_path absent; do
    [[ -n "$id" ]] || continue
    if [[ -n "$absent" ]]; then
      n_skipped=$((n_skipped + 1))
      continue
    fi

    checked=$((checked + 1))
    to_slashes_to install_path_native "$install_path"
    pre_verdict=""
    if [[ -n "$loc_verdict" ]]; then
      pre_verdict="$loc_verdict"
    elif [[ -z "$install_path_native" || ! -d "$install_path_native" ]]; then
      pre_verdict="install-path-missing"
    elif [[ -z "$sha" ]]; then
      pre_verdict="no-git-commit-sha"
    fi

    i_id+=("$id")
    i_scope+=("$scope")
    i_version+=("$version")
    i_sha+=("$sha")
    i_ipath+=("$install_path")
    i_root+=("$install_path_native")
    i_verdict+=("$pre_verdict")
    i_srcdir+=("")
  done <<<"$records"

  local n=${#i_id[@]}
  local k

  local head_read="" clone_head=""
  for ((k = 0; k < n; k++)); do
    [[ -z "${i_verdict[k]}" ]] || continue
    if [[ -z "$head_read" ]]; then
      head_read="yes"
      git_to clone_head -C "$install_loc_native" rev-parse --verify -q 'HEAD^{commit}' 2>/dev/null ||
        clone_head=""
    fi
    if [[ -z "$clone_head" ]]; then
      i_verdict[k]="no-clone-head"
    elif [[ "${i_sha[k]}" != "$clone_head" ]]; then
      i_verdict[k]="not-at-head"
    fi
  done

  local name_key src_dir
  for ((k = 0; k < n; k++)); do
    [[ -z "${i_verdict[k]}" ]] || continue
    load_source_map "${i_sha[k]}"
    name_key="${i_sha[k]}"$'\x1f'"${i_id[k]%@*}"
    src_dir="${source_by_sha_name[$name_key]-}"
    src_dir="${src_dir#./}"
    src_dir="${src_dir%/}"
    if [[ -z "$src_dir" ]]; then
      i_verdict[k]="no-source"
    else
      i_srcdir[k]="$src_dir"
    fi
  done

  local -a g_sha=() g_dir=() uniq_shas=()
  local -A g_seen=() uniq_seen=()
  local gkey gi
  for ((k = 0; k < n; k++)); do
    [[ -z "${i_verdict[k]}" ]] || continue
    gkey="${i_sha[k]}"$'\x1f'"${i_srcdir[k]}"
    [[ -z "${g_seen[$gkey]+set}" ]] || continue
    g_seen["$gkey"]=1
    g_sha+=("${i_sha[k]}")
    g_dir+=("${i_srcdir[k]}")
    [[ -n "${uniq_seen[${i_sha[k]}]+set}" ]] || {
      uniq_seen["${i_sha[k]}"]=1
      uniq_shas+=("${i_sha[k]}")
    }
  done

  local scan_start_sec=""
  local stat_cache_file=""
  local expected_hdr="V1"$'\x1f'"$install_loc_native"$'\x1f'"$mp_last_updated"
  if ((WALK_WITH_STAT)) && [[ -n "$STAT_CACHE_DIR" && ${#uniq_shas[@]} -gt 0 ]]; then
    now_epoch_sec_to scan_start_sec
    local mp_stem=""
    encode_cache_stem_to mp_stem "$mp"
    stat_cache_file="$STAT_CACHE_DIR/$mp_stem.stat-v1.tsv"
  fi

  local -a b_full=() b_owner=() b_rel=()
  local -A extra_seen=()
  local -a extra_probe=()
  local -A diff_list=() miss_list=() extra_list=()
  local -A n_differ_map=() n_missing_map=()
  local use_awk_fast=0 awk_rc=0 stat_cache_dirty=0 walk_used_stat=$WALK_WITH_STAT

  if ((${#uniq_shas[@]} == 1)); then
    local s="${uniq_shas[0]}"
    local -a specs=()
    for ((gi = 0; gi < ${#g_sha[@]}; gi++)); do
      specs+=("${g_dir[gi]}")
    done
    local tree_rc=0
    git -C "$install_loc_native" ls-tree -r -z "$s" -- "${specs[@]}" >"$SPOOL.tree.z" 2>/dev/null || tree_rc=$?
    if [[ "$tree_rc" != "0" ]]; then
      for ((k = 0; k < n; k++)); do
        [[ -n "${i_verdict[k]}" ]] || i_verdict[k]="no-source"
      done
      use_awk_fast=1
    else
      local -a roots=()
      local -A root_seen=()
      local rt
      for ((k = 0; k < n; k++)); do
        [[ -z "${i_verdict[k]}" ]] || continue
        rt="${i_root[k]}"
        [[ -n "${root_seen[$rt]+set}" ]] || {
          root_seen["$rt"]=1
          roots+=("$rt")
        }
      done

      if [[ ${#roots[@]} -gt 0 ]]; then
        local walk_rc=0
        {
          chunk=()
          chunk_len=0
          for rt in "${roots[@]}"; do
            if [[ ${#chunk[@]} -gt 0 ]] && ((chunk_len + ${#rt} + 1 > 16000)); then
              walk_cache_roots "${chunk[@]}"
              chunk=()
              chunk_len=0
            fi
            chunk+=("$rt")
            chunk_len=$((chunk_len + ${#rt} + 1))
          done
          if [[ ${#chunk[@]} -gt 0 ]]; then
            walk_cache_roots "${chunk[@]}"
          fi
        } | sort -z >"$SPOOL.find.z"
        walk_rc=${PIPESTATUS[0]}
        if ((walk_used_stat && walk_rc != 0)) && [[ ! -s "$SPOOL.find.z" ]]; then
          walk_used_stat=0
          WALK_WITH_STAT=0
          {
            chunk=()
            chunk_len=0
            for rt in "${roots[@]}"; do
              if [[ ${#chunk[@]} -gt 0 ]] && ((chunk_len + ${#rt} + 1 > 16000)); then
                walk_cache_roots "${chunk[@]}"
                chunk=()
                chunk_len=0
              fi
              chunk+=("$rt")
              chunk_len=$((chunk_len + ${#rt} + 1))
            done
            if [[ ${#chunk[@]} -gt 0 ]]; then
              walk_cache_roots "${chunk[@]}"
            fi
          } | sort -z >"$SPOOL.find.z"
        fi
      else
        : >"$SPOOL.find.z"
      fi

      LC_ALL=C tr '\n\0' '\001\n' <"$SPOOL.tree.z" >"$SPOOL.tree"
      LC_ALL=C tr '\n\0' '\001\n' <"$SPOOL.find.z" >"$SPOOL.find"

      : >"$SPOOL.meta"
      for ((k = 0; k < n; k++)); do
        [[ -z "${i_verdict[k]}" ]] || continue
        printf 'M\037%d\037%s\037%s\037%s\037%s\n' \
          "$k" "${i_sha[k]}" "${i_srcdir[k]}" "${i_root[k]}" "${i_version[k]}" >>"$SPOOL.meta"
      done

      local cache_in="/dev/null"
      [[ -n "$stat_cache_file" && -f "$stat_cache_file" && -r "$stat_cache_file" ]] && cache_in="$stat_cache_file"
      : >"$SPOOL.hits"
      awk_rc=0
      LC_ALL=C awk -F $'\x1f' \
        -v f_meta="$SPOOL.meta" \
        -v f_cache="$cache_in" \
        -v f_tree="$SPOOL.tree" \
        -v f_find="$SPOOL.find" \
        -v hdr="$expected_hdr" \
        -v use_stat="$walk_used_stat" \
        -v want_cache="$((walk_used_stat && ${#stat_cache_file} > 0 ? 1 : 0))" \
        -v hits_out="$SPOOL.hits" \
        '
        function check_ctrl(s) {
          if (index(s, "\001") > 0) exit 42
        }
        FILENAME == f_meta {
          k = $2; sha[k] = $3; sdir[k] = $4; root[k] = $5; ver[k] = $6
          ikey[k] = $5 "\037" $6 "\037" $3 "\037" $4
          ks[++nk] = k
          sdir_ks[$4] = (sdir_ks[$4] == "" ? k : sdir_ks[$4] " " k)
          sdir_set[$4] = 1
          root_ks[$5] = (root_ks[$5] == "" ? k : root_ks[$5] " " k)
          root_set[$5] = 1
          checked_ikey[ikey[k]] = 1
          next
        }
        FILENAME == f_cache {
          if (FNR == 1) {
            if ($0 == hdr) cache_ok = 1
            else { cache_ok = 0; dirty = 1 }
            next
          }
          if (!cache_ok) next
          if ($1 == "I") {
            ridx = $2; rwsec = $3
            if (rwsec !~ /^[0-9]+$/) next
            rk = $4 "\037" $5 "\037" $6 "\037" $7
            idx_key[ridx] = rk
            loaded_wsec[rk] = rwsec + 0
            if (!(rk in checked_ikey)) {
              pres_i[++npres_i] = ridx
              pres_hdr[ridx] = rwsec "\037" rk
              keep_pres[ridx] = 1
            }
          } else if ($1 == "F") {
            ridx = $2; rrel = $3; rsig = $4; rblob = $5
            rk = idx_key[ridx]
            if (rk == "" || rrel == "" || rsig == "" || rblob == "") next
            cached_sig[rk "\037" rrel] = rsig
            cached_blob[rk "\037" rrel] = rblob
            if (ridx in keep_pres) {
              pres_f[++npres_f] = ridx "\037" rrel "\037" rsig "\037" rblob
            }
          }
          next
        }
        FILENAME == f_tree {
          check_ctrl($0)
          if ($0 == "") next
          tb = index($0, "\t")
          if (tb == 0) next
          meta = substr($0, 1, tb - 1)
          if (index(meta, " blob ") == 0) next
          path_rel = substr($0, tb + 1)
          nparts = split(meta, mp_arr, " ")
          blob = mp_arr[nparts]
          n_own = 0
          if (path_rel in sdir_set) own[++n_own] = path_rel
          sl = path_rel
          while ((p = match(sl, /\/[^\/]*$/)) > 0) {
            sl = substr(sl, 1, p - 1)
            if (sl in sdir_set) own[++n_own] = sl
          }
          for (oi = 1; oi <= n_own; oi++) {
            o = own[oi]
            rel = substr(path_rel, length(o) + 2)
            tcount[o]++
            trel[o, tcount[o]] = rel
            tblob[o "\037" rel] = blob
          }
          next
        }
        FILENAME == f_find {
          check_ctrl($0)
          if ($0 == "") next
          if (use_stat) {
            # Split at the LAST \037 so filenames containing \037 stay intact.
            n_f = NF
            sig = $n_f
            f = substr($0, 1, length($0) - length(sig) - 1)
          } else {
            f = $0
            sig = ""
          }
          # Find deepest matching root ancestor of f.
          sl = f
          fr = ""
          while ((p = match(sl, /\/[^\/]*$/)) > 0) {
            sl = substr(sl, 1, p - 1)
            if (sl in root_set) { fr = sl; break }
          }
          if (fr == "") next
          rel = substr(f, length(fr) + 2)
          n_rk = split(root_ks[fr], rk_arr, " ")
          for (ri = 1; ri <= n_rk; ri++) {
            k = rk_arr[ri]
            o = sdir[k]
            if (!(o in tcount)) continue
            tk = o "\037" rel
            if (!(tk in tblob)) {
              extra_n[k]++
              extra_rel[k, extra_n[k]] = rel
              continue
            }
            seen_file[k "\037" rel] = 1
            if (use_stat && substr(sig, 1, 2) == "l|") {
              print "LINK\037" k "\037" rel "\037" f "\037" tblob[tk]
              continue
            }
            if (use_stat && want_cache && index(rel, "\037") == 0 && index(rel, "\r") == 0) {
              ik = ikey[k]
              wsec = loaded_wsec[ik]
              if (wsec > 0 && cached_sig[ik "\037" rel] == sig) {
                split(sig, sp, "|")
                ms = sp[3]; sub(/\..*$/, "", ms)
                cs = sp[4]; sub(/\..*$/, "", cs)
                if (ms ~ /^[0-9]+$/ && cs ~ /^[0-9]+$/ && (ms + 0) < wsec && (cs + 0) < wsec && cached_blob[ik "\037" rel] == tblob[tk]) {
                  hit_n[k]++
                  hit_line[k, hit_n[k]] = rel "\037" sig "\037" tblob[tk]
                  continue
                }
              }
            }
            print "HASH\037" k "\037" rel "\037" f "\037" tblob[tk] "\037" sig
            rehashed[k] = 1
            dirty = 1
          }
          next
        }
        END {
          if (want_cache && !cache_ok) dirty = 1
          for (ki = 1; ki <= nk; ki++) {
            k = ks[ki]
            o = sdir[k]
            if (!(o in tcount)) {
              print "NOSRC\037" k
              continue
            }
            if (want_cache && !(ikey[k] in loaded_wsec)) {
              dirty = 1
              rehashed[k] = 1
            }
            tc = tcount[o]
            for (ti = 1; ti <= tc; ti++) {
              rel = trel[o, ti]
              if (!((k "\037" rel) in seen_file)) {
                print "MISS\037" k "\037" rel
              }
            }
            ec = extra_n[k] + 0
            for (ei = 1; ei <= ec; ei++) {
              rel = extra_rel[k, ei]
              print "EXTRA\037" k "\037" rel "\037" o "/" rel
            }
          }
          if (dirty) {
            print "DIRTY"
            if (want_cache) {
              for (pi = 1; pi <= npres_i; pi++) {
                print "PI\037" pres_i[pi] "\037" pres_hdr[pres_i[pi]] > hits_out
              }
              for (pf = 1; pf <= npres_f; pf++) {
                print "PF\037" pres_f[pf] > hits_out
              }
              for (ki = 1; ki <= nk; ki++) {
                k = ks[ki]
                if (!(sdir[k] in tcount)) continue
                ik = ikey[k]
                print "KW\037" k "\037" (rehashed[k] ? 1 : 0) "\037" (loaded_wsec[ik] + 0) > hits_out
                hn = hit_n[k] + 0
                for (hi = 1; hi <= hn; hi++) {
                  print "HF\037" k "\037" hit_line[k, hi] > hits_out
                }
              }
              close(hits_out)
            }
          }
        }
        ' "$SPOOL.meta" "$cache_in" "$SPOOL.tree" "$SPOOL.find" >"$SPOOL.plan" || awk_rc=$?

      if ((awk_rc == 0)); then
        use_awk_fast=1
        local ptag prest pk prel pfull ptblob psig pprobe one_hash link_target
        local -a b_expected=() b_file_sig=()
        local -A k_has_batch=()
        while IFS= read -r pline; do
          [[ -n "$pline" ]] || continue
          ptag="${pline%%$'\x1f'*}"
          prest="${pline#*$'\x1f'}"
          case "$ptag" in
            DIRTY) stat_cache_dirty=1 ;;
            NOSRC) i_verdict["$prest"]="no-source-at-sha" ;;
            MISS)
              pk="${prest%%$'\x1f'*}"
              prel="${prest#*$'\x1f'}"
              n_missing_map["$pk"]=$((${n_missing_map[$pk]:-0} + 1))
              miss_list["$pk"]+="$prel"$'\x1e'
              ;;
            EXTRA)
              pk="${prest%%$'\x1f'*}"
              prest="${prest#*$'\x1f'}"
              prel="${prest%%$'\x1f'*}"
              pprobe="${prest#*$'\x1f'}"
              extra_list["$pk"]+="$prel"$'\x1e'
              [[ -n "${extra_seen[$pprobe]+set}" ]] || {
                extra_seen["$pprobe"]=1
                extra_probe+=("$pprobe")
              }
              ;;
            LINK)
              pk="${prest%%$'\x1f'*}"
              prest="${prest#*$'\x1f'}"
              prel="${prest%%$'\x1f'*}"
              prest="${prest#*$'\x1f'}"
              pfull="${prest%%$'\x1f'*}"
              ptblob="${prest#*$'\x1f'}"
              link_target=$(readlink "$pfull" 2>/dev/null)
              one_hash=""
              if git_to one_hash -C "$install_loc_native" hash-object --stdin < <(printf '%s' "$link_target"); then
                if [[ "$one_hash" != "$ptblob" ]]; then
                  n_differ_map["$pk"]=$((${n_differ_map[$pk]:-0} + 1))
                  diff_list["$pk"]+="$prel"$'\x1e'
                fi
              else
                n_missing_map["$pk"]=$((${n_missing_map[$pk]:-0} + 1))
                miss_list["$pk"]+="$prel"$'\x1e'
              fi
              ;;
            HASH)
              pk="${prest%%$'\x1f'*}"
              prest="${prest#*$'\x1f'}"
              prel="${prest%%$'\x1f'*}"
              prest="${prest#*$'\x1f'}"
              pfull="${prest%%$'\x1f'*}"
              prest="${prest#*$'\x1f'}"
              ptblob="${prest%%$'\x1f'*}"
              psig="${prest#*$'\x1f'}"
              if ((! walk_used_stat)) && [[ -L "$pfull" ]]; then
                link_target=$(readlink "$pfull" 2>/dev/null)
                one_hash=""
                if git_to one_hash -C "$install_loc_native" hash-object --stdin < <(printf '%s' "$link_target"); then
                  if [[ "$one_hash" != "$ptblob" ]]; then
                    n_differ_map["$pk"]=$((${n_differ_map[$pk]:-0} + 1))
                    diff_list["$pk"]+="$prel"$'\x1e'
                  fi
                else
                  n_missing_map["$pk"]=$((${n_missing_map[$pk]:-0} + 1))
                  miss_list["$pk"]+="$prel"$'\x1e'
                fi
                continue
              fi
              b_full+=("$pfull")
              b_owner+=("$pk")
              b_rel+=("$prel")
              b_expected+=("$ptblob")
              b_file_sig+=("$psig")
              k_has_batch["$pk"]=1
              ;;
            *) ;;
          esac
        done <"$SPOOL.plan"

        local -a verified_new_lines=()
        if [[ ${#b_full[@]} -gt 0 ]]; then
          local batch_in="" hash_out="" line hi=0 h_k h_rel h_exp filtered
          local -a hash_lines=()
          printf -v batch_in '%s\n' "${b_full[@]}"
          if git_to hash_out -C "$install_loc_native" hash-object --stdin-paths <<<"${batch_in%$'\n'}"; then
            split_lines_to hash_lines "$hash_out"
            for line in ${hash_lines+"${hash_lines[@]}"}; do
              [[ $hi -lt ${#b_full[@]} ]] || break
              h_k="${b_owner[hi]}"
              h_rel="${b_rel[hi]}"
              h_exp="${b_expected[hi]}"
              if [[ "$line" == "$h_exp" ]]; then
                [[ -z "${b_file_sig[hi]}" ]] || verified_new_lines+=("HF"$'\x1f'"$h_k"$'\x1f'"$h_rel"$'\x1f'"${b_file_sig[hi]}"$'\x1f'"$h_exp")
              else
                filtered=""
                if git_to filtered -C "$install_loc_native" hash-object \
                  --path "${i_srcdir[h_k]}/$h_rel" -- "${b_full[hi]}" 2>/dev/null &&
                  [[ "$filtered" == "$h_exp" ]]; then
                  [[ -z "${b_file_sig[hi]}" ]] || verified_new_lines+=("HF"$'\x1f'"$h_k"$'\x1f'"$h_rel"$'\x1f'"${b_file_sig[hi]}"$'\x1f'"$h_exp")
                else
                  n_differ_map["$h_k"]=$((${n_differ_map[$h_k]:-0} + 1))
                  diff_list["$h_k"]+="$h_rel"$'\x1e'
                fi
              fi
              hi=$((hi + 1))
            done
          fi
          if ((hi < ${#b_full[@]})); then
            for ((k = 0; k < n; k++)); do
              [[ -z "${i_verdict[k]}" && -n "${k_has_batch[$k]+set}" ]] || continue
              i_verdict[k]="hash-batch-misaligned"
            done
          fi
        fi

        local -A ignored=()
        if [[ ${#extra_probe[@]} -gt 0 ]]; then
          local -a ignored_recs=()
          printf '%s\0' "${extra_probe[@]}" |
            git -C "$install_loc_native" check-ignore -z --no-index --stdin >"$SPOOL" 2>/dev/null
          spool_records_to ignored_recs
          for line in ${ignored_recs+"${ignored_recs[@]}"}; do
            [[ -n "$line" ]] || continue
            ignored["$line"]=1
          done
        fi

        local verdict n_differ n_missing n_extra
        local j_id j_scope j_version j_sha j_path j_verdict
        local paths_json p np jp d_rest d_item
        for ((k = 0; k < n; k++)); do
          verdict="${i_verdict[k]}"
          local -a paths=()
          n_differ=0
          n_missing=0
          n_extra=0
          if [[ -z "$verdict" ]]; then
            n_differ=${n_differ_map[$k]:-0}
            n_missing=${n_missing_map[$k]:-0}
            d_rest="${diff_list[$k]:-}"
            while [[ -n "$d_rest" ]]; do
              d_item="${d_rest%%$'\x1e'*}"
              d_rest="${d_rest#*$'\x1e'}"
              paths+=("differs: $d_item")
            done
            d_rest="${miss_list[$k]:-}"
            while [[ -n "$d_rest" ]]; do
              d_item="${d_rest%%$'\x1e'*}"
              d_rest="${d_rest#*$'\x1e'}"
              paths+=("missing-from-cache: $d_item")
            done
            d_rest="${extra_list[$k]:-}"
            while [[ -n "$d_rest" ]]; do
              d_item="${d_rest%%$'\x1e'*}"
              d_rest="${d_rest#*$'\x1e'}"
              pprobe="${i_srcdir[k]}/$d_item"
              [[ -z "${ignored[$pprobe]+set}" ]] || continue
              n_extra=$((n_extra + 1))
              paths+=("extra-in-cache: $d_item")
            done
            if [[ $((n_differ + n_missing + n_extra)) -gt 0 ]]; then
              verdict="stale-content"
            else
              verdict="match"
            fi
            i_verdict[k]="$verdict"
          fi

          case "$verdict" in
            match) n_match=$((n_match + 1)) ;;
            stale-content)
              n_stale=$((n_stale + 1))
              stale_ids+="${i_id[k]}"$'\n'
              ;;
            not-at-head) n_not_checked=$((n_not_checked + 1)) ;;
            *) n_unverifiable=$((n_unverifiable + 1)) ;;
          esac

          json_string_to j_id "${i_id[k]}"
          json_string_to j_scope "${i_scope[k]}"
          json_string_to j_version "${i_version[k]}"
          json_string_to j_sha "${i_sha[k]}"
          json_string_to j_path "${i_ipath[k]}"
          json_string_to j_verdict "$verdict"

          paths_json=""
          np=0
          for p in "${paths[@]:-}"; do
            [[ -n "$p" ]] || continue
            np=$((np + 1))
            [[ $np -le $MAX_REPORTED_PATHS ]] || break
            json_string_to jp "$p"
            [[ $np -eq 1 ]] || paths_json+=","
            paths_json+="$jp"
          done

          [[ -z "$records_json" ]] || records_json+=","
          records_json+="{\"id\":$j_id,\"scope\":$j_scope,\"version\":$j_version,\"gitCommitSha\":$j_sha"
          records_json+=",\"installPath\":$j_path,\"verdict\":$j_verdict"
          records_json+=",\"differing\":$n_differ,\"missing_from_cache\":$n_missing,\"extra_in_cache\":$n_extra"
          if [[ -n "$install_loc_native" && -d "$install_loc_native/.changes/${i_id[k]%@*}" ]]; then
            records_json+=",\"unreleased_changes\":true"
          else
            records_json+=",\"unreleased_changes\":false"
          fi
          records_json+=",\"paths\":[$paths_json]}"
        done

        if ((walk_used_stat && stat_cache_dirty)) && [[ -n "$stat_cache_file" && "$scan_start_sec" =~ ^[0-9]+$ && "$install_loc_native" != *[$'\n\r\x01\x1f']* && "$mp_last_updated" != *[$'\n\r\x01\x1f']* ]]; then
          if ((${#verified_new_lines[@]} > 0)); then
            printf '%s\n' "${verified_new_lines[@]}" >>"$SPOOL.hits"
          fi
          : >"$SPOOL.ok"
          for ((k = 0; k < n; k++)); do
            case "${i_verdict[k]}" in
              match | stale-content)
                printf 'OK\037%d\037%s\037%s\037%s\037%s\n' \
                  "$k" "${i_root[k]}" "${i_version[k]}" "${i_sha[k]}" "${i_srcdir[k]}" >>"$SPOOL.ok"
                ;;
              *) ;;
            esac
          done
          if [[ -d "$STAT_CACHE_DIR" ]] || mkdir -p "$STAT_CACHE_DIR" 2>/dev/null; then
            local tmp_cache="$stat_cache_file.tmp.$$"
            if LC_ALL=C awk -F $'\x1f' -v f_ok="$SPOOL.ok" -v f_hits="$SPOOL.hits" -v hdr="$expected_hdr" -v now_sec="$scan_start_sec" '
              BEGIN { print hdr; next_idx = 0 }
              FILENAME == f_ok {
                k = $2; ik = $3 "\037" $4 "\037" $5 "\037" $6
                if (!(ik in seen_ik)) {
                  seen_ik[ik] = 1
                  ok_k[k] = ik
                }
                next
              }
              FILENAME == f_hits {
                if ($1 == "PI") {
                  old_i = $2
                  keep_map[old_i] = next_idx
                  print "I\037" next_idx "\037" $3 "\037" $4 "\037" $5 "\037" $6 "\037" $7
                  next_idx++
                } else if ($1 == "PF") {
                  old_i = $2
                  if (old_i in keep_map) {
                    print "F\037" keep_map[old_i] "\037" $3 "\037" $4 "\037" $5
                  }
                } else if ($1 == "KW") {
                  k = $2; reh = $3 + 0; lw = $4 + 0
                  if (k in ok_k) {
                    k_idx[k] = next_idx
                    wsec = (reh || lw <= 0) ? now_sec : lw
                    print "I\037" next_idx "\037" wsec "\037" ok_k[k]
                    next_idx++
                  }
                } else if ($1 == "HF") {
                  k = $2
                  if (k in k_idx) {
                    print "F\037" k_idx[k] "\037" $3 "\037" $4 "\037" $5
                  }
                }
              }
            ' "$SPOOL.ok" "$SPOOL.hits" >"$tmp_cache" 2>/dev/null; then
              mv -f "$tmp_cache" "$stat_cache_file" 2>/dev/null || rm -f "$tmp_cache" 2>/dev/null || true
            else
              rm -f "$tmp_cache" 2>/dev/null || true
            fi
          fi
        fi

        if [[ -n "$IDS_MODE" ]]; then
          printf '%s' "$stale_ids"
          return 0
        fi
        local j_mp j_scope_out
        json_string_to j_mp "$mp"
        json_string_to j_scope_out "$SCOPE"
        printf '{"marketplace":%s,"scope":%s,"checked":%d,"match":%d,"stale_content":%d,"unverifiable":%d,"not_checked":%d,"skipped_absent_project_paths":%d,"installs":[%s]}' \
          "$j_mp" "$j_scope_out" "$checked" "$n_match" "$n_stale" "$n_unverifiable" "$n_not_checked" "$n_skipped" "$records_json"
        return 0
      fi
    fi
  fi

  if ((use_awk_fast)); then
    local j_id j_scope j_version j_sha j_path j_verdict verdict
    for ((k = 0; k < n; k++)); do
      verdict="${i_verdict[k]}"
      case "$verdict" in
        match) n_match=$((n_match + 1)) ;;
        stale-content)
          n_stale=$((n_stale + 1))
          stale_ids+="${i_id[k]}"$'\n'
          ;;
        not-at-head) n_not_checked=$((n_not_checked + 1)) ;;
        *) n_unverifiable=$((n_unverifiable + 1)) ;;
      esac
      json_string_to j_id "${i_id[k]}"
      json_string_to j_scope "${i_scope[k]}"
      json_string_to j_version "${i_version[k]}"
      json_string_to j_sha "${i_sha[k]}"
      json_string_to j_path "${i_ipath[k]}"
      json_string_to j_verdict "$verdict"
      [[ -z "$records_json" ]] || records_json+=","
      records_json+="{\"id\":$j_id,\"scope\":$j_scope,\"version\":$j_version,\"gitCommitSha\":$j_sha"
      records_json+=",\"installPath\":$j_path,\"verdict\":$j_verdict"
      records_json+=",\"differing\":0,\"missing_from_cache\":0,\"extra_in_cache\":0"
      if [[ -n "$install_loc_native" && -d "$install_loc_native/.changes/${i_id[k]%@*}" ]]; then
        records_json+=",\"unreleased_changes\":true"
      else
        records_json+=",\"unreleased_changes\":false"
      fi
      records_json+=",\"paths\":[]}"
    done
    if [[ -n "$IDS_MODE" ]]; then
      printf '%s' "$stale_ids"
      return 0
    fi
    local j_mp j_scope_out
    json_string_to j_mp "$mp"
    json_string_to j_scope_out "$SCOPE"
    printf '{"marketplace":%s,"scope":%s,"checked":%d,"match":%d,"stale_content":%d,"unverifiable":%d,"not_checked":%d,"skipped_absent_project_paths":%d,"installs":[%s]}' \
      "$j_mp" "$j_scope_out" "$checked" "$n_match" "$n_stale" "$n_unverifiable" "$n_not_checked" "$n_skipped" "$records_json"
    return 0
  fi

  local -a tree_rel=() tree_blob=()
  local -A tree_hash=() owner_idx=() tree_rc_bad=()
  local s rec meta path_rel blob owner walk rel idx tree_rc dir last_dir
  local -a owners=() dir_owners=()
  for s in ${uniq_shas+"${uniq_shas[@]}"}; do
    last_dir=$'\x02'
    local -a specs=()
    for ((gi = 0; gi < ${#g_sha[@]}; gi++)); do
      [[ "${g_sha[gi]}" == "$s" ]] || continue
      specs+=("${g_dir[gi]}")
    done
    local -a tree_recs=()
    tree_rc=0
    git -C "$install_loc_native" ls-tree -r -z "$s" -- "${specs[@]}" >"$SPOOL" 2>/dev/null || tree_rc=$?
    if [[ "$tree_rc" != "0" ]]; then
      tree_rc_bad["$s"]=1
      continue
    fi
    spool_records_to tree_recs
    for rec in ${tree_recs+"${tree_recs[@]}"}; do
      [[ -n "$rec" ]] || continue
      meta="${rec%%$'\t'*}"
      path_rel="${rec#*$'\t'}"
      blob="${meta##* }"
      case "$meta" in
        *" blob "*) ;;
        *) continue ;;
      esac
      owners=()
      gkey="$s"$'\x1f'"$path_rel"
      [[ -z "${g_seen[$gkey]+set}" ]] || owners+=("$path_rel")
      if [[ "$path_rel" == */* ]]; then
        dir="${path_rel%/*}"
      else
        dir=$'\x01'
      fi
      if [[ "$dir" != "$last_dir" ]]; then
        last_dir="$dir"
        dir_owners=()
        if [[ "$dir" != $'\x01' ]]; then
          walk="$dir"
          while :; do
            gkey="$s"$'\x1f'"$walk"
            [[ -z "${g_seen[$gkey]+set}" ]] || dir_owners+=("$walk")
            [[ "$walk" == */* ]] || break
            walk="${walk%/*}"
          done
        fi
      fi
      owners+=(${dir_owners+"${dir_owners[@]}"})
      for owner in ${owners+"${owners[@]}"}; do
        rel="${path_rel#"$owner"/}"
        idx=${#tree_rel[@]}
        tree_rel+=("$rel")
        tree_blob+=("$blob")
        tree_hash["$s"$'\x1f'"$owner"$'\x1f'"$rel"]="$blob"
        owner_idx["$s"$'\x1f'"$owner"]+=" $idx"
      done
    done
  done
  for ((k = 0; k < n; k++)); do
    [[ -z "${i_verdict[k]}" ]] || continue
    if [[ -n "${tree_rc_bad[${i_sha[k]}]+set}" ]]; then
      i_verdict[k]="no-source"
      continue
    fi
    gkey="${i_sha[k]}"$'\x1f'"${i_srcdir[k]}"
    [[ -n "${owner_idx[$gkey]+set}" ]] || i_verdict[k]="no-source-at-sha"
  done

  local -a roots=()
  local -A root_seen=() root_files=()
  local rt
  for ((k = 0; k < n; k++)); do
    [[ -z "${i_verdict[k]}" ]] || continue
    rt="${i_root[k]}"
    [[ -n "${root_seen[$rt]+set}" ]] || {
      root_seen["$rt"]=1
      roots+=("$rt")
    }
  done

  local -a cache_full=() cache_sig=()
  walk_used_stat=$WALK_WITH_STAT
  if [[ ${#roots[@]} -gt 0 ]]; then
    local walk_rc=0
    {
      chunk=()
      chunk_len=0
      for rt in "${roots[@]}"; do
        if [[ ${#chunk[@]} -gt 0 ]] && ((chunk_len + ${#rt} + 1 > 16000)); then
          walk_cache_roots "${chunk[@]}"
          chunk=()
          chunk_len=0
        fi
        chunk+=("$rt")
        chunk_len=$((chunk_len + ${#rt} + 1))
      done
      if [[ ${#chunk[@]} -gt 0 ]]; then
        walk_cache_roots "${chunk[@]}"
      fi
    } | sort -z >"$SPOOL"
    walk_rc=${PIPESTATUS[0]}
    if ((walk_used_stat && walk_rc != 0)) && [[ ! -s "$SPOOL" ]]; then
      walk_used_stat=0
      WALK_WITH_STAT=0
      {
        chunk=()
        chunk_len=0
        for rt in "${roots[@]}"; do
          if [[ ${#chunk[@]} -gt 0 ]] && ((chunk_len + ${#rt} + 1 > 16000)); then
            walk_cache_roots "${chunk[@]}"
            chunk=()
            chunk_len=0
          fi
          chunk+=("$rt")
          chunk_len=$((chunk_len + ${#rt} + 1))
        done
        if [[ ${#chunk[@]} -gt 0 ]]; then
          walk_cache_roots "${chunk[@]}"
        fi
      } | sort -z >"$SPOOL"
    fi
    spool_records_to cache_full
  fi

  local -a cache_rel=()
  local cache_i f sig walk_dir f_dir last_f_dir=$'\x02' f_root=""
  for ((cache_i = 0; cache_i < ${#cache_full[@]}; cache_i++)); do
    cache_rel[cache_i]=""
    cache_sig[cache_i]=""
    f="${cache_full[cache_i]}"
    [[ -n "$f" ]] || continue
    if ((walk_used_stat)); then
      sig="${f##*$'\x1f'}"
      f="${f%$'\x1f'*}"
      cache_full[cache_i]="$f"
      cache_sig[cache_i]="$sig"
    fi
    f_dir=$'\x01'
    [[ "$f" != */* ]] || f_dir="${f%/*}"
    if [[ "$f_dir" != "$last_f_dir" ]]; then
      last_f_dir="$f_dir"
      f_root=""
      walk_dir="$f"
      while [[ "$walk_dir" == */* ]]; do
        walk_dir="${walk_dir%/*}"
        if [[ -n "${root_seen[$walk_dir]+set}" ]]; then
          f_root="$walk_dir"
          break
        fi
      done
    fi
    [[ -n "$f_root" ]] || continue
    root_files["$f_root"]+=" $cache_i"
    cache_rel[cache_i]="${f#"$f_root"/}"
  done

  b_full=()
  b_owner=()
  b_rel=()
  local -a ins_batch_start=() ins_batch_end=()
  local -A cache_hash=() extras_idx=()
  extra_seen=()
  extra_probe=()
  local src_key probe_key link_target one_hash is_link
  for ((k = 0; k < n; k++)); do
    ins_batch_start[k]=${#b_full[@]}
    if [[ -n "${i_verdict[k]}" ]]; then
      ins_batch_end[k]=${#b_full[@]}
      continue
    fi
    rt="${i_root[k]}"
    src_dir="${i_srcdir[k]}"
    for cache_i in ${root_files[$rt]:-}; do
      f="${cache_full[cache_i]}"
      rel="${cache_rel[cache_i]}"
      sig="${cache_sig[cache_i]}"
      src_key="${i_sha[k]}"$'\x1f'"$src_dir"$'\x1f'"$rel"
      if [[ -z "${tree_hash[$src_key]+set}" ]]; then
        extras_idx[$k]+=" $cache_i"
        probe_key="$src_dir/$rel"
        [[ -n "${extra_seen[$probe_key]+set}" ]] || {
          extra_seen["$probe_key"]=1
          extra_probe+=("$probe_key")
        }
        continue
      fi
      if ((walk_used_stat)); then
        is_link=0
        [[ "$sig" != l\|* ]] || is_link=1
      else
        is_link=0
        [[ ! -L "$f" ]] || is_link=1
      fi
      if ((is_link)); then
        link_target=$(readlink "$f" 2>/dev/null)
        if git_to one_hash -C "$install_loc_native" hash-object --stdin < <(printf '%s' "$link_target"); then
          cache_hash["$k"$'\x1f'"$rel"]="$one_hash"
        fi
        continue
      fi
      if [[ "$f" == *$'\n'* ]]; then
        if git_to one_hash -C "$install_loc_native" hash-object -- "$f"; then
          cache_hash["$k"$'\x1f'"$rel"]="$one_hash"
        fi
        continue
      fi
      b_full+=("$f")
      b_owner+=("$k")
      b_rel+=("$rel")
    done
    ins_batch_end[k]=${#b_full[@]}
  done

  local hi=0
  if [[ ${#b_full[@]} -gt 0 ]]; then
    local batch_in="" hash_out="" line
    local -a hash_lines=()
    printf -v batch_in '%s\n' "${b_full[@]}"
    if git_to hash_out -C "$install_loc_native" hash-object --stdin-paths <<<"${batch_in%$'\n'}"; then
      split_lines_to hash_lines "$hash_out"
      for line in ${hash_lines+"${hash_lines[@]}"}; do
        [[ $hi -lt ${#b_full[@]} ]] || break
        cache_hash["${b_owner[hi]}"$'\x1f'"${b_rel[hi]}"]="$line"
        hi=$((hi + 1))
      done
    fi
    for ((k = 0; k < n; k++)); do
      [[ -z "${i_verdict[k]}" ]] || continue
      ((ins_batch_end[k] > ins_batch_start[k])) || continue
      ((hi < ins_batch_end[k])) || continue
      i_verdict[k]="hash-batch-misaligned"
    done
  fi

  local -A ignored=()
  if [[ ${#extra_probe[@]} -gt 0 ]]; then
    local -a ignored_recs=()
    printf '%s\0' "${extra_probe[@]}" |
      git -C "$install_loc_native" check-ignore -z --no-index --stdin >"$SPOOL" 2>/dev/null
    spool_records_to ignored_recs
    for line in ${ignored_recs+"${ignored_recs[@]}"}; do
      [[ -n "$line" ]] || continue
      ignored["$line"]=1
    done
  fi

  local verdict n_differ n_missing n_extra ti filtered
  local j_id j_scope j_version j_sha j_path j_verdict
  local paths_json p np jp
  for ((k = 0; k < n; k++)); do
    verdict="${i_verdict[k]}"
    local -a paths=()
    n_differ=0
    n_missing=0
    n_extra=0

    if [[ -z "$verdict" ]]; then
      rt="${i_root[k]}"
      src_dir="${i_srcdir[k]}"
      gkey="${i_sha[k]}"$'\x1f'"$src_dir"

      for ti in ${owner_idx[$gkey]:-}; do
        rel="${tree_rel[ti]}"
        src_key="$k"$'\x1f'"$rel"
        if [[ -z "${cache_hash[$src_key]+set}" ]]; then
          n_missing=$((n_missing + 1))
          paths+=("missing-from-cache: $rel")
          continue
        fi
        [[ "${cache_hash[$src_key]}" != "${tree_blob[ti]}" ]] || continue
        filtered=""
        if git_to filtered -C "$install_loc_native" hash-object \
          --path "$src_dir/$rel" -- "$rt/$rel" 2>/dev/null &&
          [[ "$filtered" == "${tree_blob[ti]}" ]]; then
          cache_hash["$src_key"]="${tree_blob[ti]}"
          continue
        fi
        n_differ=$((n_differ + 1))
        paths+=("differs: $rel")
      done

      for cache_i in ${extras_idx[$k]:-}; do
        rel="${cache_rel[cache_i]}"
        probe_key="$src_dir/$rel"
        [[ -z "${ignored[$probe_key]+set}" ]] || continue
        n_extra=$((n_extra + 1))
        paths+=("extra-in-cache: $rel")
      done

      if [[ $((n_differ + n_missing + n_extra)) -gt 0 ]]; then
        verdict="stale-content"
      else
        verdict="match"
      fi
      i_verdict[k]="$verdict"
    fi

    case "$verdict" in
      match) n_match=$((n_match + 1)) ;;
      stale-content)
        n_stale=$((n_stale + 1))
        stale_ids+="${i_id[k]}"$'\n'
        ;;
      not-at-head) n_not_checked=$((n_not_checked + 1)) ;;
      *) n_unverifiable=$((n_unverifiable + 1)) ;;
    esac

    json_string_to j_id "${i_id[k]}"
    json_string_to j_scope "${i_scope[k]}"
    json_string_to j_version "${i_version[k]}"
    json_string_to j_sha "${i_sha[k]}"
    json_string_to j_path "${i_ipath[k]}"
    json_string_to j_verdict "$verdict"

    paths_json=""
    np=0
    for p in "${paths[@]:-}"; do
      [[ -n "$p" ]] || continue
      np=$((np + 1))
      [[ $np -le $MAX_REPORTED_PATHS ]] || break
      json_string_to jp "$p"
      [[ $np -eq 1 ]] || paths_json+=","
      paths_json+="$jp"
    done

    [[ -z "$records_json" ]] || records_json+=","
    records_json+="{\"id\":$j_id,\"scope\":$j_scope,\"version\":$j_version,\"gitCommitSha\":$j_sha"
    records_json+=",\"installPath\":$j_path,\"verdict\":$j_verdict"
    records_json+=",\"differing\":$n_differ,\"missing_from_cache\":$n_missing,\"extra_in_cache\":$n_extra"
    if [[ -n "$install_loc_native" && -d "$install_loc_native/.changes/${i_id[k]%@*}" ]]; then
      records_json+=",\"unreleased_changes\":true"
    else
      records_json+=",\"unreleased_changes\":false"
    fi
    records_json+=",\"paths\":[$paths_json]}"
  done

  if [[ -n "$IDS_MODE" ]]; then
    printf '%s' "$stale_ids"
    return 0
  fi

  local j_mp j_scope_out
  json_string_to j_mp "$mp"
  json_string_to j_scope_out "$SCOPE"
  printf '{"marketplace":%s,"scope":%s,"checked":%d,"match":%d,"stale_content":%d,"unverifiable":%d,"not_checked":%d,"skipped_absent_project_paths":%d,"installs":[%s]}' \
    "$j_mp" "$j_scope_out" "$checked" "$n_match" "$n_stale" "$n_unverifiable" "$n_not_checked" "$n_skipped" "$records_json"
}

mp_names=()
mp_locs=()
mp_errs=()
mp_lus=()
mp_recs=()
while IFS= read -r line; do
  case "$line" in
    M$'\x1f'*)
      IFS=$'\x1f' read -r _ mp mp_loc mp_err mp_lu <<<"$line"
      mp_names+=("$mp")
      mp_locs+=("$mp_loc")
      mp_errs+=("$mp_err")
      mp_lus+=("$mp_lu")
      mp_recs+=("")
      ;;
    R$'\x1f'*) ((${#mp_recs[@]} == 0)) || mp_recs[-1]+="${line#R$'\x1f'}"$'\n' ;;
    *) ;;
  esac
done <<<"$FS_LINES"

j_name=""
j_err=""
envelope=""
for ((m = 0; m < ${#mp_names[@]}; m++)); do
  block=""
  if [[ -n "${mp_errs[m]}" ]]; then
    if [[ "$MODE" == "single" ]]; then
      echo "ERROR: could not read marketplace: ${mp_names[m]} (${mp_errs[m]})" >&2
      exit 2
    fi
    json_string_to j_err "${mp_errs[m]}"
    block="{\"error\":$j_err}"
  elif ! block=$(check_marketplace "${mp_names[m]}" "${mp_locs[m]}" "${mp_recs[m]}" "${mp_lus[m]}"); then
    if [[ "$MODE" == "single" ]]; then
      echo "ERROR: could not read marketplace: ${mp_names[m]}" >&2
      exit 2
    fi
    json_string_to j_err "could not read marketplace"
    block="{\"error\":$j_err}"
  fi
  if [[ "$MODE" == "single" ]]; then
    printf '%s' "$block"
    [[ -n "$IDS_MODE" ]] || printf '\n'
    exit 0
  fi
  json_string_to j_name "${mp_names[m]}"
  [[ -z "$envelope" ]] || envelope+=","
  envelope+="$j_name:$block"
done
if [[ "$MODE" == "single" ]]; then
  echo "ERROR: fleet-state.sh named no marketplace for $TARGET" >&2
  exit 2
fi
printf '{"marketplaces":{%s}}\n' "$envelope"
exit 0
