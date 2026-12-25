# shellcheck shell=bash

[[ -n "${_RDT_MOD_FLOW_LOADED:-}" ]] && return 0
_RDT_MOD_FLOW_LOADED=1

_RDT_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_RDT_DIR" == "${BASH_SOURCE[0]}" ]] && _RDT_DIR=.
# shellcheck source=block-root-delete-target-state.sh
[[ -n "${_RDT_STATE_LOADED:-}" ]] || source "$_RDT_DIR/block-root-delete-target-state.sh" || exit 70

rdt_set_add() {
  local -n __sa_set="$1"
  local __sa_m
  for __sa_m in $2; do
    [[ " $__sa_set " == *" $__sa_m "* ]] || __sa_set+=" $__sa_m"
  done
}

# shellcheck disable=SC2154 # false-positive: the rdt_fl_* locals belong to rdt_parse
rdt_here_to() {
  local __ht_out="" __ht_m __ht_k
  for __ht_m in $2; do
    if [[ "$__ht_m" == @* ]]; then
      for __ht_k in "${!rdt_fl_named[@]}"; do
        ((rdt_fl_at[__ht_k] >= ${__ht_m#@} && rdt_fl_in[__ht_k] <= ${__ht_m#@})) && rdt_set_add __ht_out "${rdt_fl_named[__ht_k]}"
      done
      rdt_set_add __ht_out "$RDT_NAMED"
    else
      rdt_set_add __ht_out "$__ht_m"
    fi
  done
  printf -v "$1" '%s' "$__ht_out"
}

rdt_start_in_first_folder() {
  RDT_HERE=0
}

rdt_flow_read() {
  local t="$1" out
  local word='(^|[^A-Za-z0-9_])(cd|pushd)([^A-Za-z0-9_]|$)'
  local renamed='(^|[^A-Za-z0-9_])((cd|pushd)[[:space:]]*\(|function[[:space:]]+(cd|pushd)|alias[[:space:]])'
  ((RDT_ARM)) && [[ "$t" =~ $word && ! "$COMMAND" =~ $renamed ]] || return 0
  [[ -z "$HOOK_BPS_ZSH_AS" || "$t" != "$HOOK_BPS_ZSH_FOR" ]] || t="$HOOK_BPS_ZSH_AS"
  rdt_deadline
  out=$(
    set -o pipefail
    hook::_bps_json bash "$t" "$HOOK_BPS_TIMEOUT" | jq -r -f "$_RDT_DIR/block-root-delete-target-flow.jq" 2>/dev/null
  ) || return 0
  [[ -z "$out" ]] || mapfile -t rdt_fl_lines <<<"${out//$'\r'/}"
}

# shellcheck disable=SC2034,SC2154 # false-positive: the rdt_fl_* locals belong to rdt_parse, RDT_CD_SURE to paths.sh
rdt_flow_segment() {
  local o=999999999 g=0 count=-1 tokens="" t here="" named="$RDT_NAMED"
  ((rdt_fl_n)) || rdt_flow_read "$rdt_fl_text"
  if ((rdt_fl_n < ${#rdt_fl_lines[@]})); then
    read -r o g count tokens <<<"${rdt_fl_lines[rdt_fl_n]}"
    if ((count != $#)); then
      rdt_fl_lines=()
      o=999999999 g=0 tokens=""
    fi
  fi
  rdt_fl_n=$((rdt_fl_n + 1))
  for t in $tokens; do
    case "$t" in
      I) rdt_set_add here "$rdt_fl_entry" ;;
      @*) rdt_set_add here "$t" ;;
      *)
        if [[ -z "${rdt_fl_after[$t]-}" ]]; then
          here=""
          break
        fi
        rdt_set_add here "${rdt_fl_after[$t]}"
        ;;
    esac
  done
  if [[ -z "$here" ]]; then
    here="$rdt_fl_entry"
    rdt_set_add here "$rdt_fl_all"
  fi
  RDT_HERE="$here"
  RDT_NAMED=""
  RDT_CD_SURE=0
  rdt_segment "$@"
  if [[ -n "$RDT_NAMED" ]]; then
    rdt_fl_at+=("$o")
    rdt_fl_in+=("$g")
    rdt_fl_named+=("$RDT_NAMED")
    rdt_set_add rdt_fl_all "$RDT_NAMED"
  fi
  if ((RDT_CD_SURE)); then
    rdt_fl_after[S$o]="$RDT_CD_TO"
    rdt_fl_after[F$o]="$here"
  else
    rdt_set_add here "$RDT_NAMED"
    rdt_fl_after[S$o]="$here"
    rdt_fl_after[F$o]="$here"
  fi
  RDT_CD_SURE=0
  rdt_set_add named "$RDT_NAMED"
  RDT_NAMED="$named"
}
