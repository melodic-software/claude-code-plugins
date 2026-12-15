#!/usr/bin/env bash
# Exit codes:
#   0  both patches written
#   1  bad input, or no changed path under the plugin (a wrong target)
#   3  refused: a plugin path the arms do not carry, a path select-plugins.mjs
#      refuses, or arms that do not differ; the workflow records it as the
#      run's compare-refused cause
#   4  every deterministic case in the plugin's suite needs a tool compare mode
#      does not grant; the workflow records compare-tool-not-granted
#   5  every case the dispatch selected needs such a tool and the suite has
#      others; the workflow records compare-selection-not-granted
# shellcheck disable=SC2154 # the step env sets REPO, MAIN_SHA, HEAD_SHA, PLUGIN, OUT and PROBES, and the runner GITHUB_OUTPUT
set -euo pipefail
[[ $MAIN_SHA =~ ^[0-9a-f]{40}$ && $HEAD_SHA =~ ^[0-9a-f]{40}$ ]] || {
  echo "::error::MAIN_SHA and HEAD_SHA must be full SHAs"
  exit 1
}
[[ $PLUGIN =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || {
  echo "::error::PLUGIN must be a plugin directory name"
  exit 1
}
here=${BASH_SOURCE[0]%/*}
refuse() {
  echo "::error::$1"
  echo "refused=true" >>"$GITHUB_OUTPUT"
  exit 3
}
merge_base=$(git -C "$REPO" merge-base "$MAIN_SHA" "$HEAD_SHA")
mapfile -t files < <(git -C "$REPO" diff --no-renames --name-only "$merge_base" "$HEAD_SHA" -- \
  "plugins/$PLUGIN/skills" "plugins/$PLUGIN/agents" "plugins/$PLUGIN/context" "plugins/$PLUGIN/evals")
if [[ ${#files[@]} -eq 0 ]]; then
  echo "::error::the pull request changes nothing under plugins/$PLUGIN/skills, agents, context or evals"
  exit 1
fi
mapfile -t -O "${#files[@]}" files < <(git -C "$REPO" diff --no-renames --name-only "$merge_base" "$HEAD_SHA" -- \
  "plugins/$PLUGIN/reference" "plugins/$PLUGIN/README.md")
mapfile -t unmeasured < <(git -C "$REPO" diff --no-renames --name-only "$merge_base" "$HEAD_SHA" -- "plugins/$PLUGIN" \
  ":(exclude)plugins/$PLUGIN/skills" ":(exclude)plugins/$PLUGIN/agents" ":(exclude)plugins/$PLUGIN/context" ":(exclude)plugins/$PLUGIN/evals" \
  ":(exclude)plugins/$PLUGIN/reference" ":(exclude)plugins/$PLUGIN/README.md" ":(exclude)plugins/$PLUGIN/tests")
if [[ ${#unmeasured[@]} -gt 0 ]]; then
  refuse "the arms would not carry ${unmeasured[*]}, so a record could vouch for text no run read; compare this pull request at the desk"
fi
refusal=$(printf '%s\n' "${files[@]}" | node "$here/select-plugins.mjs" --repo "$REPO" --base "$merge_base" --head "$HEAD_SHA" 2>&1 >/dev/null) || {
  printf '%s\n' "$refusal" >&2
  if [[ $refusal == "a selected plugin changes more than its suite may run with the credential:"* ]]; then
    refuse "select-plugins.mjs refuses the pull request's change to plugins/$PLUGIN, so no arm runs it beside the credential"
  fi
  echo "::error::select-plugins.mjs failed without a refusal"
  exit 1
}
index=$(mktemp)
trap 'rm -f "$index"' EXIT
arm_tree() {
  rm -f "$index"
  GIT_INDEX_FILE=$index git -C "$REPO" read-tree "$MAIN_SHA"
  local path from entry
  for path in "${files[@]}"; do
    case $path in
      "plugins/$PLUGIN/evals/"*) from=$HEAD_SHA ;;
      *) from=$1 ;;
    esac
    entry=$(git -C "$REPO" ls-tree "$from" -- "$path")
    if [[ -n $entry ]]; then
      read -r mode _ blob _ <<<"$entry"
      GIT_INDEX_FILE=$index git -C "$REPO" update-index --add --cacheinfo "$mode,$blob,$path"
    else
      GIT_INDEX_FILE=$index git -C "$REPO" update-index --force-remove -- "$path"
    fi
  done
  GIT_INDEX_FILE=$index git -C "$REPO" write-tree
}
before=$(arm_tree "$merge_base")
after=$(arm_tree "$HEAD_SHA")
if [[ $before == "$after" ]]; then
  refuse "the pull request changes no skill, agent, context, reference or README text, so the two arms would run the same plugin"
fi
# A probes compare runs the cases emit-probes.sh writes on each arm, not evals/.
if [[ ${PROBES:-} != true ]]; then
  selection=()
  if [[ -n ${CASES:-} ]]; then
    selection=(--cases "$CASES")
  elif [[ -n ${CASE:-} && $CASE != *[*?[]* ]]; then
    selection=(--cases "$CASE")
  fi
  suite=$(mktemp -d)
  trap 'rm -f "$index"; rm -rf "${suite:?}"' EXIT
  while IFS= read -r -d '' entry; do
    read -r mode type blob <<<"${entry%%$'\t'*}"
    path=${entry#*$'\t'}
    [[ $type == blob && $mode == 100* && /$path/ != */../* ]] || continue
    mkdir -p "$suite/${path%/*}"
    git -C "$REPO" cat-file blob "$blob" >"$suite/$path"
  done < <(git -C "$REPO" ls-tree -r -z "$after" -- "plugins/$PLUGIN")
  whole=$(node "$here/deterministic-suite.mjs" "$suite/plugins/$PLUGIN" evals-measurable --read-only)
  if jq -e '(.kept | length) == 0 and (.ungranted | length) > 0' <<<"$whole" >/dev/null; then
    echo "::error::every deterministic case in plugins/$PLUGIN needs a tool compare mode does not grant, for a tool_used grader or a skill's pre-computed line ($(jq -r '[.ungranted[][]] | unique | join(", ")' <<<"$whole")), so no arm could measure the plugin"
    echo "refused=tool-not-granted" >>"$GITHUB_OUTPUT"
    exit 4
  fi
  if [[ ${#selection[@]} -gt 0 ]]; then
    split=$(node "$here/deterministic-suite.mjs" "$suite/plugins/$PLUGIN" evals-measurable "${selection[@]}" --read-only)
    if jq -e '(.kept | length) == 0 and (.ungranted | length) == (.selected | length)' <<<"$split" >/dev/null; then
      echo "::error::every selected case needs a tool compare mode does not grant, for a tool_used grader or a skill's pre-computed line ($(jq -r '[.ungranted[][]] | unique | join(", ")' <<<"$split")), while the suite has cases it can measure. When these are the cases /evals:plugin-eval select picked for the change, the eval hold releases to a merge and a default-branch suite run (docs/review/evals.md); otherwise select the cases the change reaches"
      echo "refused=selection-not-granted" >>"$GITHUB_OUTPUT"
      exit 5
    fi
  fi
fi
main_tree=$(git -C "$REPO" rev-parse "$MAIN_SHA^{tree}")
{
  echo "merge-base=$merge_base"
  for side in before after; do
    mkdir -p "$OUT/$side"
    tree=$before
    [[ $side == after ]] && tree=$after
    git -C "$REPO" diff --binary --no-renames "$main_tree" "$tree" >"$OUT/$side/edit.patch"
    sum=""
    if [[ -s $OUT/$side/edit.patch ]]; then
      sum=$(sha256sum <"$OUT/$side/edit.patch")
      sum=${sum%% *}
    fi
    echo "$side-sha256=$sum"
  done
} >>"$GITHUB_OUTPUT"
echo "compare-arms: ${#files[@]} changed path(s) under plugins/$PLUGIN; merge base $merge_base"
