#!/usr/bin/env bash
set -uo pipefail

windows=0
case "${OSTYPE:-}" in
  msys* | cygwin*) windows=1 ;;
  *)
    case "$(uname -s 2>/dev/null)" in
      MINGW* | MSYS* | CYGWIN*) windows=1 ;;
      *) ;;
    esac
    ;;
esac
if ((windows)); then
  while IFS= read -r _; do :; done
  echo "${0##*/}: on Windows the pre-push checks are left to CI (Check Plugins and Check Catalog run them)." >&2
  exit 0
fi

SCRIPT_DIR=.
[[ "${BASH_SOURCE[0]}" != */* ]] || SCRIPT_DIR="${BASH_SOURCE[0]%/*}/"
SCRIPT_DIR="$(cd "$SCRIPT_DIR" && pwd)" || exit 0
# shellcheck source=lib/changed-files.sh
. "$SCRIPT_DIR/lib/changed-files.sh" || exit 0
# shellcheck source=lib/generated-checks.sh
. "$SCRIPT_DIR/lib/generated-checks.sh" || exit 0
# shellcheck source=lib/shell-portability-scope.sh
. "$SCRIPT_DIR/lib/shell-portability-scope.sh" || exit 0
# shellcheck source=lib/pre-push-extra-checks.sh
. "$SCRIPT_DIR/lib/pre-push-extra-checks.sh" || exit 0
gate="$SCRIPT_DIR/check-changelog-fragments.sh"
self="${0##*/}"
pushed_to="${1:-origin}"
zero=0000000000000000000000000000000000000000
default_deadline_ms=1500
budget_ms="${PRE_PUSH_BRANCH_CHECKS_DEADLINE_MS:-}"
if [[ "$budget_ms" =~ ^[0-9]+$ ]]; then
  budget_ms=$((10#$budget_ms))
  deadline_ms=$budget_ms
  budget_text="the ${budget_ms} ms deadline"
else
  [[ -z "$budget_ms" ]] ||
    echo "$self: PRE_PUSH_BRANCH_CHECKS_DEADLINE_MS=$budget_ms is not a whole number of ms, so it is ignored." >&2
  budget_ms=""
  deadline_ms=$default_deadline_ms
fi
started="${EPOCHREALTIME:-}"
parallel_started=""
checks_ran=0

read_hook_budget() {
  local reader
  reader="$(pre_push_extra::find_standards_file "$top" components/check-defaults/git-hook-budget.sh)" || {
    echo "$self: the time of this push's checks was not judged, because no standards checkout has components/check-defaults/git-hook-budget.sh, which reads the hook budget. Fix: lefthook install --force. Not a fix: a budget written in this script." >&2
    return 1
  }
  # shellcheck source=/dev/null
  . "$reader" && read_git_hook_budget_ms budget_ms || return 1
  budget_text="the ${budget_ms} ms hook budget"
}

since_ms() { echo $(((${EPOCHREALTIME//[!0-9]/} - ${1//[!0-9]/}) / 1000)); }

# shellcheck disable=SC2329 # false-positive: run by the EXIT traps below
report_time() {
  ((checks_ran)) && [[ -n "$started" && -n "${EPOCHREALTIME:-}" ]] || return 0
  local ms split=""
  ms="$(since_ms "$started")"
  [[ -n "$budget_ms" ]] || read_hook_budget || return 0
  ((ms > budget_ms)) || return 0
  [[ -z "$parallel_started" ]] ||
    split=" (git state and fragment checks $((ms - $(since_ms "$parallel_started"))) ms, whole-branch checks $(since_ms "$parallel_started") ms)"
  echo "$self: this push's checks took ${ms} ms${split}, over ${budget_text} (owner-decisions L413); report it so the slow check is made faster or moved to CI." >&2
}
trap report_time EXIT

top="$(git rev-parse --show-toplevel 2>/dev/null)" && cd "$top" || exit 0
head_sha="$(git rev-parse HEAD 2>/dev/null)" || exit 0
remote=origin
while IFS=' ' read -r key url; do
  name="${key#remote.}"
  name="${name%.*}"
  if [[ "$pushed_to" == "$name" || "$pushed_to" == "$url" ]]; then
    remote="$name"
    break
  fi
done < <(git config --get-regexp '^remote\..*\.(push)?url$')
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
changes_dirty=0
if [[ -n "$(git status --porcelain -z --untracked-files=normal -- .changes 2>/dev/null | tr -d '\0')" ]]; then
  changes_dirty=1
fi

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

if ((changes_dirty)); then
  echo "$self: the working tree has uncommitted changes, so the whole-branch checks are left to CI." >&2
  exit "$blocked"
fi

declare -A need=()
declare -a all_changed=()
declare -a changed_py=()
declare -a changed_sh=()
declare -a changed_node_tests=()
declare -a changed_vocab=()
declare -a changed_portability=()
declare -a changed_tests=()
pipefail_full=0
need_whole_tree=0
need_file_scoped=0
mark_checks() {
  local p="$1" stem ext
  all_changed+=("$p")
  need["sync-manifest-guard"]=1
  case "$p" in
    *.py)
      if [[ -f "$p" ]]; then
        changed_py+=("$p")
        need["ruff"]=1
        need_file_scoped=1
      fi
      ;;
    scripts/check-pipefail-grep-q.sh | scripts/lib/pipefail-grep-q-lexer.awk | scripts/pipefail-grep-q-baseline.txt)
      need["pipefail-grep-q"]=1
      pipefail_full=1
      need_whole_tree=1
      ;;
    *.sh)
      if [[ -f "$p" && -r "$p" ]]; then
        changed_sh+=("$p")
        need["pipefail-grep-q"]=1
        need_file_scoped=1
      fi
      ;;
    *) ;;
  esac
  case "$p" in
    *.test.js | *.test.mjs | *.test.cjs | *.test.ts)
      if [[ -f "$p" ]]; then
        changed_node_tests+=("$p")
        need["node-suite-wrappers"]=1
        need_file_scoped=1
      fi
      ;;
    *.test.sh)
      if [[ ! -f "$p" ]]; then
        stem="${p%.test.sh}"
        for ext in js mjs cjs ts; do
          if [[ -f "${stem}.test.${ext}" ]]; then
            changed_node_tests+=("${stem}.test.${ext}")
            need["node-suite-wrappers"]=1
            need_file_scoped=1
          fi
        done
      fi
      ;;
    *) ;;
  esac
  if pre_push_extra::is_vocab_candidate "$p"; then
    changed_vocab+=("$p")
  fi
  if pre_push_extra::is_skill_size_trigger "$p"; then
    need["skill-size-ratchets"]=1
    need_whole_tree=1
  fi
  if pre_push_extra::is_portability_candidate "$p"; then
    changed_portability+=("$p")
  fi
  if pre_push_extra::is_fixture_isolation_candidate "$p"; then
    changed_tests+=("$p")
    need["fixture-git-isolation"]=1
    need_file_scoped=1
  fi
  local -A _gen_marks=()
  case "$p" in
    scripts/pre-push-branch-checks.sh) generated_checks::mark_all _gen_marks ;;
    *) generated_checks::mark _gen_marks "$p" ;;
  esac
  if ((${#_gen_marks[@]} > 0)); then
    local _gm
    for _gm in "${!_gen_marks[@]}"; do
      need["$_gm"]=1
    done
    need_whole_tree=1
  fi
}

diff_file="$(mktemp "${TMPDIR:-/tmp}/pre-push-diff.XXXXXX")" || diff_file=""
if [[ -n "$diff_file" ]] && git diff --name-only -z --no-renames "$default"...HEAD >"$diff_file" 2>/dev/null; then
  while IFS= read -r -d '' p; do
    mark_checks "$p"
  done <"$diff_file"
else
  generated_checks::mark_all need
  need["pipefail-grep-q"]=1
  pipefail_full=1
  need_whole_tree=1
fi
[[ -z "$diff_file" ]] || rm -f "$diff_file"

if ((${#changed_vocab[@]} > 0)) && pre_push_extra::within_vocabulary_line_cap "${changed_vocab[@]}"; then
  need["vocabulary"]=1
  need_file_scoped=1
fi
if ((${#changed_portability[@]} > 0)) && pre_push_extra::within_portability_line_cap "${changed_portability[@]}"; then
  need["shell-portability"]=1
  need_file_scoped=1
fi

((${#need[@]})) || exit "$blocked"

if ((need_whole_tree)); then
  if [[ -n "$(git status --porcelain -z --untracked-files=normal 2>/dev/null | tr -d '\0')" ]]; then
    echo "$self: the working tree has uncommitted changes, so the whole-branch checks are left to CI." >&2
    exit "$blocked"
  fi
elif ((need_file_scoped && ${#all_changed[@]} > 0)); then
  if [[ -n "$(git status --porcelain -z --untracked-files=normal -- "${all_changed[@]}" 2>/dev/null | tr -d '\0')" ]]; then
    echo "$self: the working tree has uncommitted changes, so the whole-branch checks are left to CI." >&2
    exit "$blocked"
  fi
fi

parity() {
  local p="$SCRIPT_DIR/check-changelog-parity.sh" order rc=0 order_rc=0
  "$p" --check-order >"$work/changelog-parity-order" 2>&1 &
  order=$!
  "$p" --check &&
    CHANGELOG_PARITY_COLLISIONS=advisory "$p" --check-bump "$default" &&
    "$p" --check-preserved "$default" || rc=$?
  wait "$order" || order_rc=$?
  cat "$work/changelog-parity-order"
  if ((rc == 1 || order_rc == 1)); then
    rc=1
  elif ((rc == 0)); then
    rc=$order_rc
  fi
  return "$rc"
}

pipefail_grep_q() {
  local p="$SCRIPT_DIR/check-pipefail-grep-q.sh"
  if ((pipefail_full)) || ((${#changed_sh[@]} == 0)); then
    bash "$p"
  else
    bash "$p" "${changed_sh[@]}"
  fi
}

node_suite_wrappers_check() {
  local subprojects_list="scripts/node-subprojects.txt"
  local packages_list="scripts/outside-node-packages.txt"
  local exclusions_list="scripts/outside-node-exclusions.txt"
  local -a subprojects=() outside=() exclusions=() owners=()
  local -A seen=()
  local row _pkg owner p s wrapper e bad=0
  # shellcheck source=lib/read-list.sh
  . "$SCRIPT_DIR/lib/read-list.sh" || return 2
  read_list::into subprojects "$subprojects_list" --comments inline || return 2
  read_list::into outside "$packages_list" --comments inline || return 2
  read_list::into exclusions "$exclusions_list" --comments inline || return 2
  for row in ${subprojects[@]+"${subprojects[@]}"}; do
    read -r _pkg owner _ <<<"$row"
    [[ -n "$owner" ]] || return 2
    owners+=("$owner")
  done
  for p in ${outside[@]+"${outside[@]}"}; do
    owners+=("$p/")
  done
  for s in "${changed_node_tests[@]}"; do
    [[ -z "${seen[$s]:-}" ]] || continue
    seen["$s"]=1
    wrapper="${s%.test.*}.test.sh"
    if [[ -f "$wrapper" ]]; then
      continue
    fi
    for e in ${exclusions[@]+"${exclusions[@]}"}; do
      [[ "$s" == "$e"* ]] && continue 2
    done
    for owner in ${owners[@]+"${owners[@]}"}; do
      [[ "$s" == "$owner"* ]] && continue 2
    done
    if [[ "$s" == plugins/*/hooks/*.test.ts || "$s" == */evals/fixtures/* ]]; then
      continue
    fi
    printf '%s is a selected Node suite that no lane runs: it has no sibling .test.sh and no Node package in the test-node lane holds it\n' "$s"
    bad=1
  done
  return "$bad"
}

work="$(mktemp -d "${TMPDIR:-/tmp}/pre-push-checks.XXXXXX")" || {
  echo "$self: mktemp failed; the whole-branch checks are left to CI." >&2
  exit "$blocked"
}
declare -A pids=()
watchdog=""
# shellcheck disable=SC2329 # false-positive: run by the EXIT trap below
cleanup() {
  ((BASHPID == $$)) || return 0
  local p
  for p in "${pids[@]}"; do
    [[ -z "$p" ]] || kill -TERM -- "-$p" 2>/dev/null
  done
  [[ -z "$watchdog" ]] || kill -KILL -- "-$watchdog" 2>/dev/null
  wait 2>/dev/null
  rm -rf "$work"
  report_time
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

names=(
  changelog-parity
  plugin-options-docs
  marketplace
  catalog
  cheatsheet
  ruff
  pipefail-grep-q
  node-suite-wrappers
  vocabulary
  skill-size-ratchets
  shell-portability
  sync-manifest-guard
  fixture-git-isolation
)
declare -A tools=(
  ["plugin-options-docs"]=python3
  ["marketplace"]=node
  ["catalog"]=node
  ["cheatsheet"]=node
  ["vocabulary"]=python3
  ["skill-size-ratchets"]=python3
  ["sync-manifest-guard"]=jq
)
declare -A fixes=(
  ["changelog-parity"]="fix the CHANGELOG or version finding, then re-run scripts/check-changelog-parity.sh --check; CHANGELOG_PARITY_COLLISIONS=advisory scripts/check-changelog-parity.sh --check-bump $default; scripts/check-changelog-parity.sh --check-preserved $default; scripts/check-changelog-parity.sh --check-order"
  ["plugin-options-docs"]="python3 scripts/sync-plugin-options-docs.py"
  ["marketplace"]="node scripts/generate-marketplace.mjs"
  ["catalog"]="node scripts/generate-catalog.mjs"
  ["cheatsheet"]="node scripts/generate-cheatsheet.mjs --root ."
  ["ruff"]="change the code at each place above (a noqa, a per-file ignore or an exclude is not a fix), then re-run scripts/run-ruff.sh check --force-exclude <paths>"
  ["pipefail-grep-q"]="rewrite each piped early-exit grep as grep ... <<<\"\$v\" or grep ... < <(producer), then re-run scripts/check-pipefail-grep-q.sh"
  ["node-suite-wrappers"]="add a sibling .test.sh wrapper (running node scripts/node-test.mjs), place the suite under a package in scripts/outside-node-packages.txt or scripts/node-subprojects.txt, or add an exclusion in scripts/outside-node-exclusions.txt; then re-run scripts/plan-test-lanes.sh --base $default"
  ["vocabulary"]="replace each retired vocabulary sense above (see scripts/vocabulary-senses.json), then re-run python3 -I scripts/check-vocabulary.py <paths>"
  ["skill-size-ratchets"]="trim the oversized skill or spoke file (or update its baseline only when justified), then re-run scripts/check-skill-size-ratchets.sh --check"
  ["shell-portability"]="rewrite each GNU-only construct above for BSD/macOS compatibility (see scripts/shell-portability-tokens.txt), then re-run scripts/check-shell-portability.sh --paths <paths>"
  ["sync-manifest-guard"]="revert consumer edits to standards-managed files and make the change upstream in melodic-software/standards (distribution/sync-manifest.yml)"
  ["fixture-git-isolation"]="clear inherited git env (unset GIT_DIR GIT_WORK_TREE GIT_CONFIG), export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1, and guard mktemp -d with || exit 2; then re-run scripts/check-fixture-git-isolation.sh --paths <paths>"
)
parallel_started="${EPOCHREALTIME:-}"
set -m
for name in "${names[@]}"; do
  pids["$name"]=""
  tool="${tools[$name]:-bash}"
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "$self: $tool is not on PATH, so $name is left to CI." >&2
    continue
  fi
  [[ -n "${need[$name]:-}" ]] || continue
  case "$name" in
    changelog-parity) parity ;;
    plugin-options-docs) python3 "$SCRIPT_DIR/sync-plugin-options-docs.py" --check ;;
    marketplace) node "$SCRIPT_DIR/generate-marketplace.mjs" --check ;;
    catalog) node "$SCRIPT_DIR/generate-catalog.mjs" --check ;;
    cheatsheet) node "$SCRIPT_DIR/generate-cheatsheet.mjs" --check --root . ;;
    ruff) "$SCRIPT_DIR/run-ruff.sh" check --force-exclude -- "${changed_py[@]}" ;;
    pipefail-grep-q) pipefail_grep_q ;;
    node-suite-wrappers) node_suite_wrappers_check ;;
    vocabulary) python3 -I "$SCRIPT_DIR/check-vocabulary.py" -- "${changed_vocab[@]}" ;;
    skill-size-ratchets) bash "$SCRIPT_DIR/check-skill-size-ratchets.sh" --check ;;
    shell-portability) bash "$SCRIPT_DIR/check-shell-portability.sh" --paths "${changed_portability[@]}" ;;
    sync-manifest-guard) pre_push_extra::sync_manifest_guard "$top" "${all_changed[@]}" ;;
    fixture-git-isolation) bash "$SCRIPT_DIR/check-fixture-git-isolation.sh" --paths "${changed_tests[@]}" ;;
    *) ;;
  esac </dev/null >"$work/$name" 2>&1 &
  pids["$name"]=$!
done
if [[ -n "$started" ]]; then
  left=$((deadline_ms - $(since_ms "$started")))
  ((left > 0)) || left=0
  printf -v left '%d.%03d' $((left / 1000)) $((left % 1000))
  {
    sleep "$left"
    for name in "${names[@]}"; do
      [[ -n "${pids[$name]}" ]] || continue
      : >"$work/$name.over"
      kill -TERM -- "-${pids[$name]}" 2>/dev/null || rm -f "$work/$name.over"
    done
  } </dev/null >/dev/null 2>&1 &
  watchdog=$!
fi
set +m

for name in "${names[@]}"; do
  [[ -n "${pids[$name]}" ]] || continue
  rc=0
  wait "${pids[$name]}" || rc=$?
  pids["$name"]=""
  ((rc < 2)) || [[ ! -e "$work/$name.over" ]] || rc=over
  case "$rc" in
    0) ;;
    1)
      {
        cat "$work/$name"
        echo "$self: $name failed; fix: ${fixes[$name]}"
      } >&2
      blocked=1
      ;;
    over) echo "$self: $name is left to CI (over the $deadline_ms ms deadline)." >&2 ;;
    *) echo "$self: $name could not run (exit $rc); left to CI." >&2 ;;
  esac
done
if [[ -n "$watchdog" ]]; then
  kill -KILL -- "-$watchdog" 2>/dev/null
  wait "$watchdog" 2>/dev/null
  watchdog=""
fi
((blocked == 0)) || echo "$self: commit the fixes above and push again." >&2
exit "$blocked"
