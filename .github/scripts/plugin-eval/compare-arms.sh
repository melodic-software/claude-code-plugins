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
set -euo pipefail
: "${REPO:=}" "${MAIN_SHA:=}" "${HEAD_SHA:=}" "${PLUGIN:=}" "${OUT:=}" "${PROBES:=}" "${GITHUB_OUTPUT:=}"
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
bundled_pairs=()
bundled_canonicals=()
mapfile -t bundle_manifests < <(
  git -C "$REPO" ls-tree -r --name-only "$MAIN_SHA" -- scripts/plugin-bundles.txt scripts/plugin-bundles.d |
    awk '$0 == "scripts/plugin-bundles.txt" || $0 ~ /^scripts\/plugin-bundles\.d\/[^\/]+\.txt$/' |
    LC_ALL=C sort
)
if [[ ${#bundle_manifests[@]} -gt 0 ]]; then
  parts_entry=$(git -C "$REPO" ls-tree "$MAIN_SHA" -- scripts/plugin-bundle-parts.txt)
  mapfile -t bundled_pairs < <(
    awk -v prefix="plugins/$PLUGIN/" '
      FILENAME == ARGV[1] {
        sub(/[ \t]*#.*$/, "")
        if (NF == 2) parts[$1] = (parts[$1] ? parts[$1] "\n" : "") $2
        next
      }
      {
        sub(/[ \t]*#.*$/, "")
        if (NF != 2 || index($2, prefix) != 1) next
        print $1 "\t" $2
        if ($1 in parts) {
          n = split(parts[$1], plist, "\n")
          ddir = $2; sub(/\/[^\/]+$/, "", ddir)
          for (i = 1; i <= n; i++) {
            pbase = plist[i]; sub(/^.*\//, "", pbase)
            print plist[i] "\t" ddir "/" pbase
          }
        }
      }
    ' <(if [[ -n $parts_entry ]]; then git -C "$REPO" cat-file blob "$MAIN_SHA:scripts/plugin-bundle-parts.txt"; fi) \
      <(for m in "${bundle_manifests[@]}"; do
        git -C "$REPO" cat-file blob "$MAIN_SHA:$m"
        printf '\n'
      done)
  )
  if [[ ${#bundled_pairs[@]} -gt 0 ]]; then
    mapfile -t bundled_canonicals < <(printf '%s\n' "${bundled_pairs[@]}" | cut -f1 | LC_ALL=C sort -u)
    if git -C "$REPO" rev-parse -q --verify "$MAIN_SHA:shared-files.json" >/dev/null; then
      bundled_canonicals+=(shared-files.json shared-files.mjs package.json)
    fi
    mapfile -t changed_canonicals < <(git -C "$REPO" diff --no-renames --name-only "$merge_base" "$HEAD_SHA" -- "${bundled_canonicals[@]}")
    if [[ ${#changed_canonicals[@]} -gt 0 ]]; then
      refuse "the arms would not carry bundled canonicals ${changed_canonicals[*]} for plugins/$PLUGIN, so a record could vouch for text no run read; compare this pull request at the desk"
    fi
  fi
fi
bundle_manifest_diff=$(git -C "$REPO" diff --no-renames -U0 "$merge_base" "$HEAD_SHA" -- scripts/plugin-bundles.txt scripts/plugin-bundles.d scripts/plugin-bundle-parts.txt)
if [[ -n $bundle_manifest_diff ]]; then
  if awk -v prefix="plugins/$PLUGIN/" -v canons="$(printf '%s\n' "${bundled_canonicals[@]}")" '
    BEGIN {
      n = split(canons, list, "\n")
      for (i = 1; i <= n; i++) if (list[i] != "") canon[list[i]] = 1
    }
    /^--- "a\/scripts\/plugin-bundles\.d\// || /^\+\+\+ "b\/scripts\/plugin-bundles\.d\// { found = 1; exit 0 }
    /^--- a\// { file = substr($0, 7); sub(/\t.*$/, "", file); next }
    /^\+\+\+ b\// { file = substr($0, 7); sub(/\t.*$/, "", file); next }
    /^\+\+\+ \/dev\/null/ || /^--- / || /^@@/ { next }
    /^[+-]/ {
      line = substr($0, 2)
      sub(/[ \t]*#.*$/, "", line)
      if (split(line, cols, /[ \t]+/) < 2) next
      is_bundle_file = (file == "scripts/plugin-bundles.txt" || file ~ /^scripts\/plugin-bundles\.d\/[^\/]+\.txt$/)
      if (is_bundle_file && index(cols[2], prefix) == 1) { found = 1; exit 0 }
      if (file == "scripts/plugin-bundle-parts.txt" && (cols[1] in canon)) { found = 1; exit 0 }
    }
    END { exit (found ? 0 : 1) }
  ' <<<"$bundle_manifest_diff"; then
    refuse "the pull request changes bundle manifest entries for plugins/$PLUGIN, which compare mode arms do not carry; compare this pull request at the desk"
  fi
fi
measured=(skills agents context evals)
carried=(reference README.md)
mapfile -t files < <(git -C "$REPO" diff --no-renames --name-only "$merge_base" "$HEAD_SHA" -- \
  "${measured[@]/#/plugins/$PLUGIN/}")
if [[ ${#files[@]} -eq 0 ]]; then
  echo "::error::the pull request changes nothing under plugins/$PLUGIN/skills, agents, context or evals"
  exit 1
fi
mapfile -t -O "${#files[@]}" files < <(git -C "$REPO" diff --no-renames --name-only "$merge_base" "$HEAD_SHA" -- \
  "${carried[@]/#/plugins/$PLUGIN/}")
excluded=("${measured[@]}" "${carried[@]}" tests)
mapfile -t unmeasured < <(git -C "$REPO" diff --no-renames --name-only "$merge_base" "$HEAD_SHA" -- "plugins/$PLUGIN" \
  "${excluded[@]/#/:(exclude)plugins/$PLUGIN/}")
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
before=$(
  set -e
  arm_tree "$merge_base"
)
after=$(
  set -e
  arm_tree "$HEAD_SHA"
)
if [[ $before == "$after" ]]; then
  refuse "the pull request changes no skill, agent, context, reference or README text, so the two arms would run the same plugin"
fi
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
    [[ -d $suite/${path%/*} ]] || mkdir -p "$suite/${path%/*}"
    git -C "$REPO" cat-file blob "$blob" >"$suite/$path"
  done < <(git -C "$REPO" ls-tree -r -z "$after" -- "plugins/$PLUGIN")
  base_root="$(cd "$here/../../.." && pwd)"
  prepared=0
  for pair in "${bundled_pairs[@]}"; do
    canon=${pair%%$'\t'*}
    dest=${pair#*$'\t'}
    [[ -n "$canon" && -n "$dest" ]] || continue
    [[ -d $suite/${dest%/*} ]] || mkdir -p "$suite/${dest%/*}"
    if ! git -C "$REPO" rev-parse -q --verify "$MAIN_SHA:$canon" >/dev/null &&
      [[ -f "$base_root/shared-files.json" && "$(git -C "$base_root" rev-parse HEAD)" == "$MAIN_SHA" ]]; then
      if ((prepared == 0)); then
        sh "$base_root/scripts/prepare-shared-files.sh"
        prepared=1
      fi
      cp -p "$base_root/$canon" "$suite/$dest"
    elif ! git -C "$REPO" cat-file blob "$MAIN_SHA:$canon" >"$suite/$dest"; then
      echo "::error::failed to read bundled canonical $canon for $dest at $MAIN_SHA"
      exit 1
    fi
  done
  whole=$(node "$here/deterministic-suite.mjs" "$suite/plugins/$PLUGIN" evals-measurable --read-only)
  if jq -e '(.kept | length) == 0 and (.ungranted | length) > 0' <<<"$whole" >/dev/null; then
    echo "::error::every deterministic case in plugins/$PLUGIN needs a tool compare mode does not grant, for a tool_used grader, a skill's pre-computed line or allowed_tools ($(jq -r '[.ungranted[][]] | unique | join(", ")' <<<"$whole")), so no arm could measure the plugin"
    echo "refused=tool-not-granted" >>"$GITHUB_OUTPUT"
    exit 4
  fi
  if [[ ${#selection[@]} -gt 0 ]]; then
    split=$(node "$here/deterministic-suite.mjs" "$suite/plugins/$PLUGIN" evals-measurable "${selection[@]}" --read-only)
    if jq -e '(.kept | length) == 0 and (.ungranted | length) == (.selected | length)' <<<"$split" >/dev/null; then
      echo "::error::every selected case needs a tool compare mode does not grant, for a tool_used grader, a skill's pre-computed line or allowed_tools ($(jq -r '[.ungranted[][]] | unique | join(", ")' <<<"$split")), while the suite has cases it can measure. When these are the cases /evals:plugin-eval select picked for the change, the eval hold releases to a merge and a default-branch suite run (docs/review/evals.md); otherwise select the cases the change reaches"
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
