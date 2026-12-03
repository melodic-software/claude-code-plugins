#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR=.
[[ "${BASH_SOURCE[0]}" != */* ]] || SCRIPT_DIR="${BASH_SOURCE[0]%/*}/"
SCRIPT_DIR="$(cd "$SCRIPT_DIR" && pwd)" || exit 0
# shellcheck source=lib/changed-files.sh
. "$SCRIPT_DIR/lib/changed-files.sh" || exit 0
# shellcheck source=lib/host-reference.sh
. "$SCRIPT_DIR/lib/host-reference.sh" || exit 0
gate="$SCRIPT_DIR/check-changelog-fragments.sh"
self="${0##*/}"
remote="${1:-origin}"
zero=0000000000000000000000000000000000000000
hook_budget_ms=3000
budget_ms="${PRE_PUSH_BRANCH_CHECKS_DEADLINE_MS:-}"
scaled=0
if [[ "$budget_ms" =~ ^[0-9]+$ ]]; then
  budget_ms=$((10#$budget_ms))
  budget_text="the ${budget_ms} ms deadline"
else
  [[ -z "$budget_ms" ]] ||
    echo "$self: PRE_PUSH_BRANCH_CHECKS_DEADLINE_MS=$budget_ms is not a whole number of ms, so it is ignored." >&2
  budget_ms=$hook_budget_ms
  budget_text="the ${budget_ms} ms hook budget"
  scaled=1
fi
started="${EPOCHREALTIME:-}"
parallel_started=""
checks_ran=0

# shellcheck disable=SC2329 # called by report_time
since_ms() { echo $(((${EPOCHREALTIME//[!0-9]/} - ${1//[!0-9]/}) / 1000)); }

scale_budget() {
  ((scaled)) && [[ -n "$started" ]] || return 0
  local t0="$EPOCHREALTIME" ref_ms rc=0
  ref_ms="$(host_reference::cached "$(git rev-parse --git-common-dir)/pre-push-host-reference" "$1")" || rc=$?
  [[ "$1" != read || "$rc" != 2 ]] || {
    ref_ms=$host_reference_max_ms
    rc=0
  }
  if ((rc == 0)); then
    budget_ms="$(host_reference::scale "$hook_budget_ms" "$ref_ms")"
    budget_text="the ${budget_ms} ms hook budget"
  elif ((rc == 1)); then
    echo "$self: the host reference workload (node and python3) could not run, so the budget is the unscaled $hook_budget_ms ms until it is retried in an hour." >&2
  fi
  started=$((${started//[!0-9]/} + ${EPOCHREALTIME//[!0-9]/} - ${t0//[!0-9]/}))
}

# shellcheck disable=SC2329 # run by the EXIT traps below
report_time() {
  ((checks_ran)) && [[ -n "$started" && -n "${EPOCHREALTIME:-}" ]] || return 0
  local ms split=""
  ms="$(since_ms "$started")"
  ((ms > budget_ms)) || return 0
  [[ -z "$parallel_started" ]] ||
    split=" (git state and fragment checks $((ms - $(since_ms "$parallel_started"))) ms, whole-branch checks $(since_ms "$parallel_started") ms)"
  echo "$self: this push's checks took ${ms} ms${split}, over ${budget_text} (owner-decisions L413); report it so the slow check is made faster or moved to CI." >&2
}
trap report_time EXIT

top="$(git rev-parse --show-toplevel 2>/dev/null)" && cd "$top" || exit 0
head_sha="$(git rev-parse HEAD 2>/dev/null)" || exit 0
default="$(git symbolic-ref -q --short "refs/remotes/$remote/HEAD" 2>/dev/null)" || default="$remote/main"
default_branch="refs/heads/${default#"$remote"/}"

check=0
while IFS=' ' read -r local_ref local_sha remote_ref _; do
  [[ -n "${local_ref:-}" ]] || continue
  [[ "$local_sha" != "$zero" ]] || continue
  [[ "$remote_ref" == refs/heads/* ]] || continue
  [[ "$remote_ref" != "$default_branch" ]] || continue
  [[ "$local_sha" == "$head_sha" ]] || {
    echo "$self: $local_ref is not HEAD; its checks are left to CI." >&2
    continue
  }
  check=1
done

((check)) || exit 0
if ! changed_files::verify_base "$default"; then
  echo "$self: $default is not fetched; the pre-push checks are left to CI." >&2
  exit 0
fi

checks_ran=1
dirty=0
changes_dirty=0
while IFS= read -r -d '' entry; do
  dirty=1
  [[ "${entry:3}" != .changes/* ]] || changes_dirty=1
  if [[ "${entry:0:2}" == *[RC]* ]] && IFS= read -r -d '' entry && [[ "$entry" == .changes/* ]]; then
    changes_dirty=1
  fi
done < <(git status --porcelain -z --untracked-files=normal 2>/dev/null)

status=0
if ((changes_dirty)); then
  echo "$self: .changes/ has uncommitted edits, so the pushed fragments' format is left to CI." >&2
else
  "$gate" --check || status=$?
fi
if ((status != 1)); then
  "$gate" --check-required "$default" || status=$?
fi
blocked=0
case "$status" in
  0) ;;
  1)
    echo "$self: fix the fragment finding above, commit, and push again (ADR 0048; scripts/new-changelog-fragment.sh writes one)." >&2
    blocked=1
    ;;
  *) echo "$self: the fragment gate could not run (exit $status); left to CI." >&2 ;;
esac

case "$(uname -s 2>/dev/null)" in
  MINGW* | MSYS* | CYGWIN*)
    scale_budget read
    echo "$self: on Windows only the fragment checks run; the whole-branch checks are left to CI until they are timed there." >&2
    exit "$blocked"
    ;;
  *) ;;
esac
if ((dirty)); then
  scale_budget read
  echo "$self: the working tree has uncommitted changes, so the whole-branch checks are left to CI." >&2
  exit "$blocked"
fi
scale_budget measure

parity() {
  local p="$SCRIPT_DIR/check-changelog-parity.sh"
  "$p" --check &&
    CHANGELOG_PARITY_COLLISIONS=advisory "$p" --check-bump "$default" &&
    "$p" --check-preserved "$default" &&
    "$p" --check-order
}

contracts() {
  local out rc=0
  out="$(VALIDATE_CONTRACTS_BASE_REF="$default" node "$SCRIPT_DIR/validate-plugin-contracts.mjs" 2>&1)" || rc=$?
  printf '%s\n' "$out"
  if ((rc == 0)) && grep -q '^warning: ' <<<"$out"; then
    echo "a contract warning fails like an error (scripts/validate-plugins.sh)."
    rc=1
  fi
  return "$rc"
}

work="$(mktemp -d "${TMPDIR:-/tmp}/pre-push-checks.XXXXXX")" || {
  echo "$self: mktemp failed; the whole-branch checks are left to CI." >&2
  exit "$blocked"
}
pids=()
watchdog=""
# shellcheck disable=SC2329 # run by the EXIT trap below
cleanup() {
  ((BASHPID == $$)) || return 0
  local p
  for p in "${pids[@]}" "$watchdog"; do
    [[ -z "$p" ]] || kill -TERM -- "-$p" 2>/dev/null
  done
  wait
  rm -rf "$work"
  report_time
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

names=(changelog-parity plugin-options-docs plugin-contracts marketplace catalog cheatsheet)
tools=(bash python3 node node node node)
fixes=(
  "fix the CHANGELOG or version finding, then re-run scripts/check-changelog-parity.sh --check; CHANGELOG_PARITY_COLLISIONS=advisory scripts/check-changelog-parity.sh --check-bump $default; scripts/check-changelog-parity.sh --check-preserved $default; scripts/check-changelog-parity.sh --check-order"
  "python3 scripts/sync-plugin-options-docs.py"
  "fix the manifest or skill finding, then re-run node scripts/validate-plugin-contracts.mjs"
  "node scripts/generate-marketplace.mjs"
  "node scripts/generate-catalog.mjs"
  "node scripts/generate-cheatsheet.mjs --root ."
)
parallel_started="${EPOCHREALTIME:-}"
set -m
for i in "${!names[@]}"; do
  pids[i]=""
  if ! command -v "${tools[i]}" >/dev/null 2>&1; then
    echo "$self: ${tools[i]} is not on PATH, so ${names[i]} is left to CI." >&2
    continue
  fi
  case "${names[i]}" in
    changelog-parity) parity ;;
    plugin-options-docs) python3 "$SCRIPT_DIR/sync-plugin-options-docs.py" --check ;;
    plugin-contracts) contracts ;;
    marketplace) node "$SCRIPT_DIR/generate-marketplace.mjs" --check ;;
    catalog) node "$SCRIPT_DIR/generate-catalog.mjs" --check ;;
    cheatsheet) node "$SCRIPT_DIR/generate-cheatsheet.mjs" --check --root . ;;
    *) ;;
  esac </dev/null >"$work/${names[i]}" 2>&1 &
  pids[i]=$!
done
if [[ -n "$started" ]]; then
  left=$((budget_ms - $(since_ms "$started")))
  ((left > 0)) || left=0
  printf -v left '%d.%03d' $((left / 1000)) $((left % 1000))
  {
    sleep "$left"
    for i in "${!names[@]}"; do
      [[ -n "${pids[i]}" ]] || continue
      : >"$work/${names[i]}.over"
      kill -TERM -- "-${pids[i]}" 2>/dev/null || rm -f "$work/${names[i]}.over"
    done
  } </dev/null >/dev/null 2>&1 &
  watchdog=$!
fi
set +m

for i in "${!names[@]}"; do
  [[ -n "${pids[i]}" ]] || continue
  rc=0
  wait "${pids[i]}" || rc=$?
  pids[i]=""
  ((rc < 2)) || [[ ! -e "$work/${names[i]}.over" ]] || rc=over
  case "$rc" in
    0) ;;
    1)
      {
        cat "$work/${names[i]}"
        echo "$self: ${names[i]} failed; fix: ${fixes[i]}"
      } >&2
      blocked=1
      ;;
    over) echo "$self: ${names[i]} is left to CI (over $budget_text)." >&2 ;;
    *) echo "$self: ${names[i]} could not run (exit $rc); left to CI." >&2 ;;
  esac
done
if [[ -n "$watchdog" ]]; then
  kill -TERM -- "-$watchdog" 2>/dev/null
  wait "$watchdog"
  watchdog=""
fi
((blocked == 0)) || echo "$self: commit the fixes above and push again." >&2
exit "$blocked"
