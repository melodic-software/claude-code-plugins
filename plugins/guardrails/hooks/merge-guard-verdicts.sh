# shellcheck shell=bash disable=SC2034,SC2154  # false-positive: BUPM_* and MG_* state and the _bupm_* helpers come from merge-guard.sh and merge-readiness.sh, which run beside this file

_mg_unchecked() {
  BUPM_REPO="$MG_REPO"
  _bupm_unchecked "$@"
}
_mg_pr_unreadable() {
  BUPM_ERR="$MG_ERR"
  _bupm_pr_unreadable
}
_mg_refuse_merge() {
  local kind="$1"
  shift
  [[ "$kind" == closed ]] && exit 0
  [[ "$kind" == not-ready ]] && kind=""
  _bupm_block "$BUPM_FORM${kind:+-$kind}" "$@" \
    'Merge through /source-control:pull-request merge, which runs this same readiness check and waits for what is pending.'
}
_mg_allow() {
  if (($#)); then
    _bupm_msg="guardrails merge-guard: ${MG_REPO}#${MG_NUM} is allowed to merge. $*"
    hook::emit_channels PreToolUse "$_bupm_msg" "$_bupm_msg"
    emit_tel "warned" "$BUPM_FORM"
  else
    emit_tel "ok" "$BUPM_FORM"
  fi
  exit 0
}

_mg_labels_read_in_time() {
  ((${#BUPM_TARGETS[@]} == 0 || SECONDS - MG_T0 <= 10))
}
