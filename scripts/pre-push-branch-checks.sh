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
pushed_to="${1:-origin}"
zero=0000000000000000000000000000000000000000
hook_budget_ms=3000
default_deadline_ms=1500
budget_ms="${PRE_PUSH_BRANCH_CHECKS_DEADLINE_MS:-}"
if [[ "$budget_ms" =~ ^[0-9]+$ ]]; then
  budget_ms=$((10#$budget_ms))
  deadline_ms=$budget_ms
  budget_text="the ${budget_ms} ms deadline"
else
  [[ -z "$budget_ms" ]] ||
    echo "$self: PRE_PUSH_BRANCH_CHECKS_DEADLINE_MS=$budget_ms is not a whole number of ms, so it is ignored." >&2
  budget_ms=$hook_budget_ms
  deadline_ms=$default_deadline_ms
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

IDX_PARITY=0
IDX_OPTIONS_DOCS=1
IDX_MARKETPLACE=2
IDX_CATALOG=3
IDX_CHEATSHEET=4
IDX_RUFF_RATCHET=5
IDX_BIOME_RATCHET=6
IDX_PIPEFAIL_GREP_Q=7
IDX_LINE_CROSSING=8
IDX_NODE_SUITE_WRAPPERS=9
declare -a need=(0 0 0 0 0 0 0 0 0 0)
declare -a changed_py=()
declare -a changed_js=()
declare -a changed_sh=()
declare -a changed_regular=()
declare -a changed_large=()
declare -a changed_node_tests=()
pipefail_full=0
mark_checks() {
  local p="$1" stem ext
  if [[ -f "$p" && ! -L "$p" && "$p" != *$'\n'* ]]; then
    changed_regular+=("$p")
  fi
  case "$p" in
    *.py)
      if [[ -f "$p" ]]; then
        changed_py+=("$p")
        need[IDX_RUFF_RATCHET]=1
      fi
      ;;
    *.js | *.mjs | *.cjs | *.ts | *.tsx | *.jsx)
      if [[ -f "$p" ]]; then
        changed_js+=("$p")
        need[IDX_BIOME_RATCHET]=1
      fi
      ;;
    scripts/check-pipefail-grep-q.sh | scripts/pipefail-grep-q-baseline.txt)
      need[IDX_PIPEFAIL_GREP_Q]=1
      pipefail_full=1
      ;;
    *.sh)
      if [[ -f "$p" && -r "$p" ]]; then
        changed_sh+=("$p")
        need[IDX_PIPEFAIL_GREP_Q]=1
      fi
      ;;
    *) ;;
  esac
  case "$p" in
    *.test.js | *.test.mjs | *.test.cjs | *.test.ts)
      if [[ -f "$p" ]]; then
        changed_node_tests+=("$p")
        need[IDX_NODE_SUITE_WRAPPERS]=1
      fi
      ;;
    *.test.sh)
      if [[ ! -f "$p" ]]; then
        stem="${p%.test.sh}"
        for ext in js mjs cjs ts; do
          if [[ -f "${stem}.test.${ext}" ]]; then
            changed_node_tests+=("${stem}.test.${ext}")
            need[IDX_NODE_SUITE_WRAPPERS]=1
          fi
        done
      fi
      ;;
    *) ;;
  esac
  case "$p" in
    plugins/*/.claude-plugin/plugin.json | scripts/pre-push-branch-checks.sh)
      need[IDX_PARITY]=1
      need[IDX_OPTIONS_DOCS]=1
      need[IDX_MARKETPLACE]=1
      need[IDX_CATALOG]=1
      need[IDX_CHEATSHEET]=1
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

diff_file="$(mktemp "${TMPDIR:-/tmp}/pre-push-diff.XXXXXX")" || diff_file=""
if [[ -n "$diff_file" ]] && git diff --name-only -z --no-renames "$default"...HEAD >"$diff_file" 2>/dev/null; then
  while IFS= read -r -d '' p; do
    mark_checks "$p"
  done <"$diff_file"
  if ((${#changed_regular[@]} > 0)); then
    while IFS= read -r p; do
      [[ -n "$p" ]] || continue
      changed_large+=("$p")
      need[IDX_LINE_CROSSING]=1
    done < <(awk 'FNR >= 1000 { print FILENAME; nextfile }' "${changed_regular[@]}" 2>/dev/null)
  fi
else
  need=(1 1 1 1 1 0 0 1 0 0)
  pipefail_full=1
fi
[[ -z "$diff_file" ]] || rm -f "$diff_file"

[[ "${need[*]}" == *1* ]] || exit "$blocked"

if [[ -n "$(git status --porcelain -z --untracked-files=normal 2>/dev/null | tr -d '\0')" ]]; then
  echo "$self: the working tree has uncommitted changes, so the whole-branch checks are left to CI." >&2
  exit "$blocked"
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

line_crossing_excluded() {
  local p="$1" g
  case "$p" in
    *.lock | *.svg | *.hex | *.png | *.jpg | *.jpeg | *.gif | *.ico | *.pdf | *.zip | *.wasm | *.snap | \
      *.min.js | *.min.css | *.Designer.cs | *.g.cs | *.generated.* | *.pb.go | *.pb.py | *.pb.ts | \
      */node_modules/* | node_modules/* | */vendor/* | vendor/* | */dist/* | dist/* | */build/* | build/* | \
      */fixtures/* | fixtures/* | */testdata/* | testdata/* | */__snapshots__/* | __snapshots__/* | \
      hook-budget-fixture/* | \
      */generated/* | generated/* | */CHANGELOG.md | CHANGELOG.md | */package-lock.json | package-lock.json | \
      */packages.lock.json | packages.lock.json | */go.sum | go.sum | \
      */pnpm-lock.yaml | pnpm-lock.yaml)
      return 0
      ;;
    *) ;;
  esac
  if [[ -n "${line_crossing_copies[$p]:-}" ]]; then
    return 0
  fi
  for g in "${line_crossing_exclude_res[@]}"; do
    if [[ "$p" =~ $g ]]; then
      return 0
    fi
  done
  local raw_bytes clean_bytes
  raw_bytes="$(LC_ALL=C head -c 8192 "$p" 2>/dev/null | wc -c)"
  clean_bytes="$(LC_ALL=C head -c 8192 "$p" 2>/dev/null | LC_ALL=C tr -d '\0' | wc -c)"
  if [[ "${raw_bytes//[^0-9]/}" != "${clean_bytes//[^0-9]/}" ]]; then
    return 0
  fi
  if grep -qE '^[[:space:]]*(//|#|/\*|<!--|--)[[:space:]]*(<auto-generated|@generated|Code generated.*DO NOT EDIT)' < <(head -n 5 "$p" 2>/dev/null); then
    return 0
  fi
  return 1
}

line_crossing_glob_to_ere() {
  awk -v g="$1" 'BEGIN {
    out = "^"; n = length(g); i = 1
    while (i <= n) {
      if (substr(g, i, 3) == "**/") { out = out "(.*/)?"; i += 3 }
      else if (substr(g, i, 2) == "**") { out = out ".*"; i += 2 }
      else {
        c = substr(g, i, 1)
        if (c == "*") out = out "[^/]*"
        else if (c == "?") out = out "[^/]"
        else if (index(".()+^$|\\[]{}", c) > 0) out = out "\\" c
        else out = out c
        i++
      }
    }
    print out "$"
  }'
}

line_crossing_check() {
  local limit=1000 mb p old_p head_phys head_nb base_phys base_nb bad=0
  local -A line_crossing_copies=()
  local -a line_crossing_exclude_res=()
  local -A rename_from=()
  mb="$(git merge-base "$default" HEAD 2>/dev/null)" || mb="$default"
  if [[ -f scripts/shared-copies.txt ]]; then
    while read -r _ copy _; do
      [[ -n "${copy:-}" && "$copy" != \#* ]] && line_crossing_copies["$copy"]=1
    done <scripts/shared-copies.txt
  fi
  if [[ -f docs/conventions/code-metrics.yaml ]]; then
    local g
    while IFS= read -r g; do
      [[ -n "$g" ]] && line_crossing_exclude_res+=("$(line_crossing_glob_to_ere "$g")")
    done < <(awk '
      /^scope:/ { in_scope = 1; next }
      /^[^ #]/ { in_scope = 0; in_exc = 0; next }
      in_scope && /^[ \t]+exclude:/ { in_exc = 1; next }
      in_exc && /^[ \t]+-[ \t]+/ {
        v = $0; sub(/^[ \t]+-[ \t]+/, "", v); sub(/[ \t]+#.*/, "", v); gsub(/^["\047]|["\047][ \t]*$/, "", v)
        if (v != "") print v
        next
      }
      in_exc && /^[ \t]+[^ \t#-]/ { in_exc = 0 }
    ' docs/conventions/code-metrics.yaml)
  fi
  while IFS=$'\t' read -r st a b; do
    [[ "$st" == R* && -n "${b:-}" ]] && rename_from["$b"]="$a"
  done < <(git diff -M --name-status "$mb" HEAD 2>/dev/null)

  for p in "${changed_large[@]}"; do
    line_crossing_excluded "$p" && continue
    read -r head_phys head_nb < <(awk '/[^[:space:]]/ { nb++ } END { print NR + 0, nb + 0 }' "$p")
    old_p="${rename_from[$p]:-$p}"
    if git cat-file -e "$mb:$old_p" 2>/dev/null; then
      read -r base_phys base_nb < <(git show "$mb:$old_p" 2>/dev/null | awk '/[^[:space:]]/ { nb++ } END { print NR + 0, nb + 0 }')
    else
      base_phys=0
      base_nb=0
    fi
    if ((base_nb < limit && head_nb >= limit)); then
      printf 'FAIL: %s crossed %d non-blank lines (%d -> %d)\n' "$p" "$limit" "$base_nb" "$head_nb"
      bad=1
    elif ((base_phys <= limit && head_phys > limit)); then
      printf 'FAIL: %s crossed %d physical lines (%d -> %d)\n' "$p" "$limit" "$base_phys" "$head_phys"
      bad=1
    fi
  done
  return "$bad"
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
pids=()
watchdog=""
# shellcheck disable=SC2329 # run by the EXIT trap below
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

names=(changelog-parity plugin-options-docs marketplace catalog cheatsheet lint-ratchet-ruff lint-ratchet-biome pipefail-grep-q line-crossing node-suite-wrappers)
tools=(bash python3 node node node python3 python3 bash awk bash)
fixes=(
  "fix the CHANGELOG or version finding, then re-run scripts/check-changelog-parity.sh --check; CHANGELOG_PARITY_COLLISIONS=advisory scripts/check-changelog-parity.sh --check-bump $default; scripts/check-changelog-parity.sh --check-preserved $default; scripts/check-changelog-parity.sh --check-order"
  "python3 scripts/sync-plugin-options-docs.py"
  "node scripts/generate-marketplace.mjs"
  "node scripts/generate-catalog.mjs"
  "node scripts/generate-cheatsheet.mjs --root ."
  "fix the Ruff violation(s) above (strict lint-ratchet preset), then re-run python3 scripts/lint-ratchet.py ruff --check-ratchet .github/lint-ratchets.json --files <paths>"
  "fix the Biome violation(s) above (strict lint-ratchet preset), then re-run python3 scripts/lint-ratchet.py biome --check-ratchet .github/lint-ratchets.json --files <paths>"
  "rewrite each piped early-exit grep as grep ... <<<\"\$v\" or grep ... < <(producer), then re-run scripts/check-pipefail-grep-q.sh"
  "split the file along a responsibility boundary so it stays under 1,000 lines, or add a documented exclusion in docs/conventions/code-metrics.yaml"
  "add a sibling .test.sh wrapper (running node scripts/node-test.mjs), place the suite under a package in scripts/outside-node-packages.txt or scripts/node-subprojects.txt, or add an exclusion in scripts/outside-node-exclusions.txt; then re-run scripts/plan-test-lanes.sh --base $default"
)
((${#changed_py[@]} == 0)) || printf '%s\0' "${changed_py[@]}" >"$work/changed-py.z"
((${#changed_js[@]} == 0)) || printf '%s\0' "${changed_js[@]}" >"$work/changed-js.z"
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
    marketplace) node "$SCRIPT_DIR/generate-marketplace.mjs" --check ;;
    catalog) node "$SCRIPT_DIR/generate-catalog.mjs" --check ;;
    cheatsheet) node "$SCRIPT_DIR/generate-cheatsheet.mjs" --check --root . ;;
    lint-ratchet-ruff)
      python3 "$SCRIPT_DIR/lint-ratchet.py" ruff --root . --check-ratchet .github/lint-ratchets.json --allow-missing-counter --files-from-null <"$work/changed-py.z"
      ;;
    lint-ratchet-biome)
      python3 "$SCRIPT_DIR/lint-ratchet.py" biome --root . --check-ratchet .github/lint-ratchets.json --files-from-null <"$work/changed-js.z"
      ;;
    pipefail-grep-q) pipefail_grep_q ;;
    line-crossing) line_crossing_check ;;
    node-suite-wrappers) node_suite_wrappers_check ;;
    *) ;;
  esac </dev/null >"$work/${names[i]}" 2>&1 &
  pids[i]=$!
done
if [[ -n "$started" ]]; then
  left=$((deadline_ms - $(since_ms "$started")))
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
    over) echo "$self: ${names[i]} is left to CI (over the $deadline_ms ms deadline)." >&2 ;;
    *) echo "$self: ${names[i]} could not run (exit $rc); left to CI." >&2 ;;
  esac
done
if [[ -n "$watchdog" ]]; then
  kill -KILL -- "-$watchdog" 2>/dev/null
  wait "$watchdog" 2>/dev/null
  watchdog=""
fi
((blocked == 0)) || echo "$self: commit the fixes above and push again." >&2
exit "$blocked"
