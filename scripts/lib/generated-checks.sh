# shellcheck shell=bash

generated_checks::mark_all() {
  local -n _gc_all="$1"
  local _gc_name
  for _gc_name in changelog-parity plugin-options-docs marketplace catalog cheatsheet; do
    _gc_all["$_gc_name"]=1
  done
}

generated_checks::mark() {
  local -n _gc_marks="$1"
  case "$2" in
    plugins/*/.claude-plugin/plugin.json) generated_checks::mark_all "$1" ;;
    *) ;;
  esac
  case "$2" in
    plugins/* | .changes/* | docs/contracts/*/CHANGELOG.md | docs/conventions/*/CHANGELOG.md | scripts/check-changelog-parity.sh | scripts/changelog-no-op-bumps.txt | scripts/lib/*)
      _gc_marks["changelog-parity"]=1
      ;;
    *) ;;
  esac
  case "$2" in
    plugins/*/README.md | scripts/sync-plugin-options-docs.py) _gc_marks["plugin-options-docs"]=1 ;;
    *) ;;
  esac
  case "$2" in
    .claude-plugin/marketplace.json | scripts/generate-marketplace.mjs | scripts/lib/marker-block.mjs) _gc_marks["marketplace"]=1 ;;
    *) ;;
  esac
  case "$2" in
    .claude-plugin/marketplace.json | docs/catalog.md | docs/catalog-taxonomy.md | scripts/generate-catalog.mjs | scripts/lib/marker-block.mjs)
      _gc_marks["catalog"]=1
      ;;
    *) ;;
  esac
  case "$2" in
    docs/skill-cheat-sheet.md | plugins/*/skills/* | scripts/generate-cheatsheet.mjs | scripts/cheatsheet-config.mjs | scripts/lib/marker-block.mjs)
      _gc_marks["cheatsheet"]=1
      ;;
    *) ;;
  esac
}
