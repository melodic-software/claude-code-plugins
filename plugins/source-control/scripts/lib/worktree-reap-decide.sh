#!/usr/bin/env bash
# shellcheck disable=SC2034 # worktree-reap.sh reads DECISION
decide() {
  local p="$1" final="$2" risk up aged rel
  DECISION=""
  need() {
    [[ -n "${FACT["$p|$1"]+x}" ]] && return 0
    if ((final)); then DECISION="keep unknown"; else DECISION="pending"; fi
    return 1
  }
  case "${FACT["$p|repo"]:-}" in
    fetch-failed | workspace-down)
      DECISION="keep ${FACT["$p|repo"]}"
      return
      ;;
    *) ;;
  esac
  [[ "${FACT["$p|missing"]:-}" == yes ]] && {
    DECISION="keep missing"
    return
  }
  need detached || return
  [[ "${FACT["$p|detached"]}" == yes ]] && {
    DECISION="keep detached"
    return
  }
  need upstream || return
  up="${FACT["$p|upstream"]}"
  [[ "$up" == own-remote ]] && {
    DECISION="keep remote-not-gone"
    return
  }
  need age_ok || return
  [[ "${FACT["$p|age_ok"]}" == yes ]] || {
    DECISION="keep under-age"
    return
  }
  need held || return
  [[ "${FACT["$p|held"]}" == no ]] || {
    DECISION="keep process-holds"
    return
  }
  need landed_work || return
  case "${FACT["$p|landed_work"]}" in
    failed)
      DECISION="keep landed-work-failed"
      return
      ;;
    no-row)
      DECISION="keep no-landed-work-row"
      return
      ;;
    *) ;;
  esac
  risk="${FACT["$p|risk"]:-}"
  rel="${FACT["$p|release"]:-no}"
  case "$risk" in
    STRANDED)
      [[ "$rel" == yes && "${FACT["$p|inprogress"]:-}" == none && "${FACT["$p|changes"]:-}" == 0000 ]] || {
        DECISION="review stranded"
        return
      }
      ;;
    UNKNOWN)
      DECISION="review unknown-work"
      return
      ;;
    in-progress | dirty)
      DECISION="keep dirty"
      return
      ;;
    notgit | bare | superseded)
      DECISION="keep not-landed"
      return
      ;;
    ok) [[ "$up" == gone ]] || {
      DECISION="keep not-landed"
      return
    } ;;
    landed) ;;
    *)
      DECISION="keep unknown"
      return
      ;;
  esac
  if [[ "${FACT["$p|inprogress"]:-}" != none || "${FACT["$p|changes"]:-}" != 0000 ]]; then
    DECISION="keep dirty"
    return
  fi
  aged="${FACT["$p|aged"]:-no}"
  need carried_rc || return
  case "${FACT["$p|carried_rc"]}" in
    0) ;;
    1)
      case "${FACT["$p|carried_status"]:-}" in
        MODIFIED | NEW)
          [[ "$rel" == yes ]] || {
            DECISION="review carried-edited"
            return
          }
          ;;
        NO-MANIFEST)
          [[ "$aged" == yes ]] || {
            DECISION="review no-manifest"
            return
          }
          ;;
        *)
          DECISION="keep carried-unreadable"
          return
          ;;
      esac
      ;;
    *)
      DECISION="keep carried-unreadable"
      return
      ;;
  esac
  need held_files_rc || return
  case "${FACT["$p|held_files_rc"]}" in
    0) ;;
    1)
      [[ "$aged" == yes || "$rel" == yes ]] || {
        DECISION="review held-files"
        return
      }
      ;;
    *)
      DECISION="review held-files-unreadable"
      return
      ;;
  esac
  need branch_ok || return
  [[ "${FACT["$p|branch_ok"]}" == yes ]] || {
    DECISION="keep branch-name"
    return
  }
  need locked || return
  if [[ "${FACT["$p|locked"]}" == yes ]]; then
    need stale_rc || return
    [[ "${FACT["$p|stale_rc"]}" == 0 ]] || {
      DECISION="keep live-lock"
      return
    }
  fi
  if [[ ("${FACT["$p|carried_rc"]}" == 0 || "$aged" == yes || "$rel" == yes) && ("${FACT["$p|held_files_rc"]}" == 0 || "$aged" == yes || "$rel" == yes) &&
    "${FACT["$p|branch_ok"]}" == yes && "${FACT["$p|inprogress"]}" == none && "${FACT["$p|changes"]}" == 0000 &&
    ("$risk" == landed || ("$risk" == ok && "$up" == gone) || ("$risk" == STRANDED && "$rel" == yes)) &&
    ("${FACT["$p|locked"]}" == no || "${FACT["$p|stale_rc"]:-}" == 0) ]]; then
    DECISION="remove landed"
    [[ "$aged" == yes ]] && DECISION="remove aged"
    [[ "$rel" == yes ]] && DECISION="remove released"
  else
    DECISION="keep unknown"
  fi
}
