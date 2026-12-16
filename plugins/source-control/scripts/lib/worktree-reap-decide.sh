#!/usr/bin/env bash
# shellcheck disable=SC2034 # worktree-reap.sh and worktree-cleanup.sh read DECISION
decide() {
  local p="$1" final="$2" risk up aged stale_aged rel is_dirty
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
  if [[ "${FACT["$p|missing"]:-}" == yes ]]; then
    if [[ "${FACT["$p|locked"]:-no}" == yes ]]; then
      if [[ "${FACT["$p|stale_rc"]:-}" == 0 ]]; then
        DECISION="prune stale-lock"
        return
      fi
    fi
    DECISION="keep missing"
    return
  fi
  need held || return
  [[ "${FACT["$p|held"]}" == no ]] || {
    DECISION="keep process-holds"
    return
  }
  if [[ -n "${FACT["$p|in_use"]+x}" && "${FACT["$p|in_use"]}" != no ]]; then
    if [[ "${FACT["$p|in_use"]}" == check-failed ]]; then
      DECISION="keep in-use-check-failed"
    else
      DECISION="keep in-use"
    fi
    return
  fi
  if [[ "${FACT["$p|open_pr"]:-no}" == yes ]]; then
    DECISION="keep open-pr"
    return
  fi
  stale_aged="${FACT["$p|stale_aged"]:-no}"
  need detached || return
  if [[ "${FACT["$p|detached"]}" == yes ]]; then
    if [[ "$stale_aged" != yes ]]; then
      DECISION="keep detached"
      return
    fi
    need locked || return
    if [[ "${FACT["$p|locked"]}" == yes ]]; then
      need stale_rc || return
      [[ "${FACT["$p|stale_rc"]}" == 0 ]] || {
        DECISION="keep live-lock"
        return
      }
    fi
    if [[ "${FACT["$p|inprogress"]:-none}" == none && "${FACT["$p|changes"]:-0000}" == 0000 ]]; then
      DECISION="remove aged"
    else
      DECISION="remove aged-force"
    fi
    return
  fi
  need upstream || return
  up="${FACT["$p|upstream"]}"
  need age_ok || return
  if [[ "${FACT["$p|age_ok"]}" != yes && "$stale_aged" != yes ]]; then
    DECISION="keep under-age"
    return
  fi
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
  aged="${FACT["$p|aged"]:-no}"
  is_dirty=no
  if [[ "$risk" == dirty || "$risk" == in-progress ||
    "${FACT["$p|inprogress"]:-none}" != none || "${FACT["$p|changes"]:-0000}" != 0000 ]]; then
    is_dirty=yes
  fi
  case "$risk" in
    notgit | bare)
      DECISION="keep not-landed"
      return
      ;;
    STRANDED)
      if [[ "$stale_aged" != yes ]]; then
        [[ "$rel" == yes && "$is_dirty" == no ]] || {
          DECISION="review stranded"
          return
        }
      fi
      ;;
    UNKNOWN)
      if [[ "$stale_aged" != yes ]]; then
        DECISION="review unknown-work"
        return
      fi
      ;;
    superseded)
      if [[ "$stale_aged" != yes ]]; then
        DECISION="keep not-landed"
        return
      fi
      ;;
    in-progress | dirty)
      if [[ "$stale_aged" != yes ]]; then
        DECISION="keep dirty"
        return
      fi
      ;;
    ok | landed)
      if [[ "$is_dirty" == yes && "$stale_aged" != yes ]]; then
        DECISION="keep dirty"
        return
      fi
      ;;
    *)
      DECISION="keep unknown"
      return
      ;;
  esac
  if [[ "$stale_aged" == yes && ("$is_dirty" == yes || "$risk" == STRANDED || "$risk" == UNKNOWN || "$risk" == superseded) ]]; then
    if [[ "${FACT["$p|open_pr"]:-no}" == unknown ]]; then
      DECISION="keep open-pr-unknown"
      return
    fi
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
    if [[ "$is_dirty" == yes ]]; then
      DECISION="remove aged-force"
    else
      DECISION="remove aged"
    fi
    return
  fi
  need carried_rc || return
  case "${FACT["$p|carried_rc"]}" in
    0) ;;
    1)
      case "${FACT["$p|carried_status"]:-}" in
        MODIFIED | NEW)
          [[ "$rel" == yes || "$aged" == yes ]] || {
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
    "${FACT["$p|branch_ok"]}" == yes && "$is_dirty" == no &&
    ("$risk" == landed || "$risk" == ok || ("$risk" == STRANDED && "$rel" == yes)) &&
    ("${FACT["$p|locked"]}" == no || "${FACT["$p|stale_rc"]:-}" == 0) ]]; then
    DECISION="remove landed"
    [[ "$aged" == yes ]] && DECISION="remove aged"
    [[ "$rel" == yes ]] && DECISION="remove released"
  else
    DECISION="keep unknown"
  fi
}
