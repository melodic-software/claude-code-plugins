# shellcheck shell=bash
[[ -z "${RUNNER_TEMP:-}" ]] || ! . "${BASH_SOURCE[0]%/*}/../../actions/log-api-budget/api-budget.bash" 2>/dev/null || api_budget_wrap_gh github-token

wake_pr_read() {
  gh api "repos/${GITHUB_REPOSITORY:-}/pulls/$1" \
    --jq '"\(.user.id) \(.user.type) \(.auto_merge != null) \([.labels[].name] | index("do-not-merge") != null) \(.draft)"'
}

wake_pr_merge() {
  local pr=$1 answer=$2 verdict=${3:-} head=${4:-} subject notice warning id type armed held draft person
  subject="pr=${pr}${verdict:+ verdict=${verdict}}"
  notice="::notice title=${WAKE_TITLE:-}::${subject}"
  warning="::warning::${WAKE_JOB:-}:"
  if [[ ! ${LANES_APP_ID:-} =~ ^[1-9][0-9]*$ ]]; then
    echo "${warning} ${subject} AUTOMATION_LANES_APP_SENDER_ID is unset or invalid; nothing woken (the next scheduled run arms it)"
    return 1
  fi
  if ! read -r id type armed held draft <<<"${answer}" || [[ -z ${id} || -z ${type} ]]; then
    echo "${warning} ${subject} pull request could not be read; nothing woken (the next scheduled run arms it)"
    return 1
  fi
  if [[ "${id} ${type}" != "${LANES_APP_ID} Bot" ]]; then
    person=false
    if [[ ${type} == User ]]; then
      person=$(jq --argjson id "${id}" 'any(.actors[]; .kind == "human" and .id == $id)' "${TRUSTED_ACTORS_PATH:-}" 2>/dev/null) || person=unread
    fi
    if [[ ${person} == unread ]]; then
      echo "${warning} ${subject} trusted-actor list could not be read; nothing woken (the next scheduled run arms it)"
      return 1
    fi
    if [[ ${person} != true ]]; then
      echo "${notice} not a lanes App or trusted person pull request; nothing woken"
      return 1
    fi
  fi
  if [[ ${verdict} == fail ]]; then
    if [[ ! ${head} =~ ^[0-9a-f]{40}$ ]]; then
      echo "${warning} ${subject} the judging job named no judged head; nothing woken (ci-status still fails its merge group)"
      return 1
    fi
    if gh workflow run pr-merge.yml -R "${GITHUB_REPOSITORY:-}" --ref main -f pr="${pr}" -f verdict=fail -f head="${head}"; then
      echo "${notice} pr-merge dispatched to dequeue it"
    else
      echo "${warning} the pr-merge dequeue dispatch for #${pr} failed; ci-status still fails its merge group"
    fi
    return 0
  fi
  if [[ ${armed} == true ]]; then
    echo "${notice} already armed; nothing woken"
    return 1
  fi
  if [[ ${held} == true ]]; then
    echo "${notice} held (do-not-merge); nothing woken"
    return 1
  fi
  if [[ ${type} == User && ${draft} == true ]]; then
    echo "${notice} a draft; nothing woken"
    return 1
  fi
  if gh workflow run pr-merge.yml -R "${GITHUB_REPOSITORY:-}" --ref main -f pr="${pr}"; then
    echo "${notice} pr-merge dispatched"
  else
    echo "${warning} the pr-merge dispatch for #${pr} failed; its next scheduled run arms it"
  fi
}
