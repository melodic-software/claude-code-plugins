#!/usr/bin/env bash
# test-scope: plugins/code-tidying/git-hooks/* plugins/code-tidying/scripts/* plugins/code-tidying/lib/* scripts/shared-copies.txt
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

PLUGIN="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_DIR="${PLUGIN%/plugins/code-tidying}"
REPO_DIR="${REPO_DIR%/.dist/test-root}"
MANIFEST_FILES=()
for _m in "$REPO_DIR/scripts/plugin-bundles.txt" "$REPO_DIR/scripts/shared-copies.txt"; do
  [[ -f "$_m" ]] && MANIFEST_FILES+=("$_m")
done
ROOT=plugins/code-tidying
RECORD=$ROOT/git-hooks/engine-source.txt
ENTRY=git-hooks/comment-lint.sh

WORK="$(mktemp -d)" || exit 2
trap 'rm -rf "$WORK"' EXIT

assets() {
  sed -nE 's/^ +"((git-hooks|scripts|lib)\/[^"]+)",?$/\1/p' "$1/git-hooks/entries.json"
}

report_restore() {
  printf '%s: %s. It is a copy of %s in melodic-software/standards at %s. Fix: git restore --source=origin/main --staged --worktree -- %s. Not a fix: removing its row from %s\n' \
    "$@" "$1" "$RECORD"
}

report_edit() {
  printf '%s: %s. It is a copy of %s in melodic-software/standards at %s. Fix: undo the edit. To change the engine, merge the change in that repository, then copy every file that %s lists from that one commit and record the commit with every mode and blob id. Not a fix: changing or removing only this row\n' \
    "$@" "$RECORD"
}

report_unlisted_asset() {
  printf '%s: its asset is not in %s/git-hooks/entries.json, so an installed hook lacks it. Fix: add "%s" to the assets there. Not a fix: removing its row from %s\n' \
    "$ROOT/$1" "$ROOT" "$1" "$RECORD"
}

report_unrecorded() {
  printf '%s: the hook installs it, but %s has no row for it, so nobody would notice an edit. Fix: restore the row with the mode, blob id and path that the file has in melodic-software/standards at the recorded commit. Not a fix: removing the file from git-hooks/entries.json\n' \
    "$ROOT/$1" "$RECORD"
}

drift() {
  local plugin="$1" commit="" mode blob source copy asset file got
  local -A recorded=()
  while read -r mode blob source copy; do
    if [[ "$mode" == commit ]]; then
      commit="$blob"
      continue
    fi
    asset="${copy#"$ROOT/"}"
    file="$plugin/$asset"
    recorded[$asset]=1
    if [[ ! -f "$file" ]]; then
      report_restore "$copy" 'is missing' "$source" "$commit"
    elif got="$(git hash-object --no-filters -- "$file")" && [[ "$got" != "$blob" ]]; then
      report_edit "$copy" "has blob id $got, not the recorded $blob" "$source" "$commit"
    elif [[ "$mode" == 100755 && ! -x "$file" ]]; then
      report_restore "$copy" 'is not executable' "$source" "$commit"
    elif [[ "$asset" != "$ENTRY" ]] && ! grep -qxF "$asset" < <(assets "$plugin"); then
      report_unlisted_asset "$asset"
    fi
  done <"$plugin/git-hooks/engine-source.txt"
  while IFS= read -r asset; do
    if [[ -z "${recorded[$asset]:-}" ]] && ! { ((${#MANIFEST_FILES[@]} > 0)) && grep -qE "^[^#[:space:]]+ $ROOT/$asset\$" "${MANIFEST_FILES[@]}"; }; then
      report_unrecorded "$asset"
    fi
  done < <(printf '%s\n' "$ENTRY" && assets "$plugin")
}

fails=0
check() {
  if [[ "$2" == "$3" ]]; then
    printf 'ok   - %s\n' "$1"
  else
    printf 'FAIL - %s\n  want: %s\n  got:  %s\n' "$1" "$2" "$3" >&2
    fails=$((fails + 1))
  fi
}
copy_plugin() {
  rm -rf "$WORK/plugin"
  mkdir -p "$WORK/plugin"
  cp -R "$PLUGIN/git-hooks" "$PLUGIN/scripts" "$PLUGIN/lib" "$WORK/plugin/"
}
finding() {
  drift "$WORK/plugin" | sed -E 's/^([^:]+): (is missing|is not executable|has blob id|its asset|the hook installs it).* (Fix: [a-z]+ [a-z]+).*/\1|\2|\3/'
}

check 'the engine files equal the recorded standards files' '' "$(drift "$PLUGIN")"
check 'the record names one full commit' 1 "$(grep -cE '^commit [0-9a-f]{40}$' "$PLUGIN/git-hooks/engine-source.txt")"

copy_plugin
printf '\n' >>"$WORK/plugin/scripts/comment_regions.py"
check 'an edited copy is named' "$ROOT/scripts/comment_regions.py|has blob id|Fix: undo the" "$(finding)"

copy_plugin
rm "$WORK/plugin/lib/standards-checkout.sh"
check 'a missing copy is named' "$ROOT/lib/standards-checkout.sh|is missing|Fix: git restore" "$(finding)"

copy_plugin
chmod -x "$WORK/plugin/git-hooks/comment-lint.sh"
check 'a copy that lost its executable bit is named' "$ROOT/git-hooks/comment-lint.sh|is not executable|Fix: git restore" "$(finding)"

copy_plugin
sed '/doc_comments.py/d' "$PLUGIN/git-hooks/entries.json" >"$WORK/plugin/git-hooks/entries.json"
check 'a copy the installer would leave out is named' "$ROOT/scripts/doc_comments.py|its asset|Fix: add \"scripts/doc_comments.py\"" \
  "$(drift "$WORK/plugin" | sed -E 's/^([^:]+): (its asset).* (Fix: add "[^"]+").*/\1|\2|\3/')"

for asset in "$ENTRY" scripts/comment-census.py; do
  copy_plugin
  printf '\n' >>"$WORK/plugin/$asset"
  sed "\\| $ROOT/$asset\$|d" "$PLUGIN/git-hooks/engine-source.txt" >"$WORK/plugin/git-hooks/engine-source.txt"
  check "an edited copy without a row is named: $asset" "$ROOT/$asset|the hook installs it|Fix: restore the" "$(finding)"
done

((fails == 0))
