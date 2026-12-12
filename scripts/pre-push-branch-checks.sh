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
gate="$SCRIPT_DIR/check-changelog-fragments.sh"
self="${0##*/}"
remote="${1:-origin}"
zero=0000000000000000000000000000000000000000
hook_budget_ms=3000
budget_ms="${PRE_PUSH_BRANCH_CHECKS_DEADLINE_MS:-}"
if [[ "$budget_ms" =~ ^[0-9]+$ ]]; then
  budget_ms=$((10#$budget_ms))
  budget_text="the ${budget_ms} ms deadline"
else
  [[ -z "$budget_ms" ]] ||
    echo "$self: PRE_PUSH_BRANCH_CHECKS_DEADLINE_MS=$budget_ms is not a whole number of ms, so it is ignored." >&2
  budget_ms=$hook_budget_ms
  budget_text="the ${budget_ms} ms hook budget"
fi
started="${EPOCHREALTIME:-}"
parallel_started=""
checks_ran=0

# shellcheck disable=SC2329 # called by report_time
since_ms() { echo $(((${EPOCHREALTIME//[!0-9]/} - ${1//[!0-9]/}) / 1000)); }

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

IDX_PARITY=0
IDX_OPTIONS_DOCS=1
IDX_CONTRACTS=2
IDX_MARKETPLACE=3
IDX_CATALOG=4
IDX_CHEATSHEET=5
declare -a need=(0 0 0 0 0 0)
mark_checks() {
  local p="$1"
  case "$p" in
    plugins/*/.claude-plugin/plugin.json | scripts/pre-push-branch-checks.sh)
      need=(1 1 1 1 1 1)
      return
      ;;
    *) ;;
  esac
  case "$p" in
    plugins/* | .changes/* | docs/contracts/*/CHANGELOG.md | docs/conventions/*/CHANGELOG.md | scripts/check-changelog-parity.sh | scripts/changelog-no-op-bumps.txt | scripts/lib/*)
      need[IDX_PARITY]=1
      ;;
    *) ;;
  esac
  case "$p" in
    plugins/*/README.md | scripts/sync-plugin-options-docs.py)
      need[IDX_OPTIONS_DOCS]=1
      ;;
    *) ;;
  esac
  case "$p" in
    plugins/* | docs/contracts/config-cascade/* | docs/conventions/config-cascade/* | docs/plugin-artifact-protocol.md | .claude-plugin/marketplace.json | .changes/autonomy/* | scripts/validate-plugin-contracts.mjs | scripts/org-agnosticism-tokens.txt | scripts/docs-anchor-baseline.txt | scripts/fragment-plugins.txt | docs/contracts/plugin-option-naming/shared-options.json | scripts/plugin-option-title-baseline.txt | scripts/skill-description-baseline.txt | scripts/sync-shared-plugin-options.mjs | lib/view-registry.mjs)
      need[IDX_CONTRACTS]=1
      ;;
    *) ;;
  esac
  case "$p" in
    .claude-plugin/marketplace.json | scripts/generate-marketplace.mjs | scripts/lib/marker-block.mjs)
      need[IDX_MARKETPLACE]=1
      ;;
    *) ;;
  esac
  case "$p" in
    .claude-plugin/marketplace.json | docs/catalog.md | docs/catalog-taxonomy.md | scripts/generate-catalog.mjs | scripts/lib/marker-block.mjs)
      need[IDX_CATALOG]=1
      ;;
    *) ;;
  esac
  case "$p" in
    docs/skill-cheat-sheet.md | docs/upstream/* | plugins/*/skills/* | scripts/generate-cheatsheet.mjs | scripts/cheatsheet-config.mjs | scripts/lib/marker-block.mjs)
      need[IDX_CHEATSHEET]=1
      ;;
    *) ;;
  esac
}

need_any=0
diff_file="$(mktemp "${TMPDIR:-/tmp}/pre-push-diff.XXXXXX")" || diff_file=""
if [[ -n "$diff_file" ]] && git diff --name-only -z --no-renames "$default"...HEAD >"$diff_file" 2>/dev/null; then
  while IFS= read -r -d '' p; do
    mark_checks "$p"
  done <"$diff_file"
  rm -f "$diff_file"
  for v in "${need[@]}"; do
    ((v)) || continue
    need_any=1
    break
  done
else
  [[ -z "$diff_file" ]] || rm -f "$diff_file"
  need=(1 1 1 1 1 1)
  need_any=1
fi

((need_any)) || exit "$blocked"

if [[ -n "$(git status --porcelain -z --untracked-files=normal 2>/dev/null | tr -d '\0')" ]]; then
  echo "$self: the working tree has uncommitted changes, so the whole-branch checks are left to CI." >&2
  exit "$blocked"
fi

parity() {
  local p="$SCRIPT_DIR/check-changelog-parity.sh"
  "$p" --check &&
    CHANGELOG_PARITY_COLLISIONS=advisory "$p" --check-bump "$default" &&
    "$p" --check-preserved "$default" &&
    "$p" --check-order
}

contracts() {
  local out rc=0
  out="$(VALIDATE_CONTRACTS_BASE_REF="$default" VALIDATE_CONTRACTS_CLEAN_TREE=1 node "$SCRIPT_DIR/validate-plugin-contracts.mjs" 2>&1)" || rc=$?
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
  "fix the manifest or skill finding, then re-run VALIDATE_CONTRACTS_BASE_REF=$default node scripts/validate-plugin-contracts.mjs (without the base ref its checks against the base are skipped)"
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
  ((need[i])) || continue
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
