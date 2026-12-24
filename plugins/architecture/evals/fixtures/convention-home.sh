#!/usr/bin/env bash
# Declares a convention home in the current repository: the marked pointer region in AGENTS.md,
# <home>/architecture/README.md with architecture_dir docs/architecture, and, with
# --dialect, <home>/authoring-formats/README.md setting diagram_dialect.system.
# Optional: --layers <list> adds component_layers; --landscape <dialect> adds landscape_dialect.
# The caller runs the repository guard first; this script only refuses to overwrite.
set -euo pipefail
set -o noclobber
dialect=""
layers=""
landscape=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --dialect) dialect="${2:?--dialect needs a value}" && shift 2 ;;
    --layers) layers="${2:?--layers needs a value}" && shift 2 ;;
    --landscape) landscape="${2:?--landscape needs a value}" && shift 2 ;;
    *) echo "unknown argument: $1" >&2 && exit 2 ;;
  esac
done

home="docs/conventions"
[[ -z "${dialect}" ]] || home="docs/team-conventions"

cat >AGENTS.md <<MD
# Agent instructions

<!-- BEGIN GENERATED: convention-home -->
Team conventions live in \`${home}\`. Read the topic doc there before changing a governed surface.
<!-- END GENERATED: convention-home -->
MD

mkdir -p "${home}/architecture"
{
  printf '# architecture conventions\n\n```yaml\narchitecture_dir: docs/architecture\n'
  [[ -z "${landscape}" ]] || printf 'landscape_dialect: %s\n' "${landscape}"
  [[ -z "${layers}" ]] || printf 'component_layers: %s\n' "${layers}"
  printf '```\n'
} >"${home}/architecture/README.md"

if [[ -n "${dialect}" ]]; then
  mkdir -p "${home}/authoring-formats"
  printf '# authoring formats\n\n```yaml\ndiagram_dialect:\n  system: %s\n```\n' "${dialect}" \
    >"${home}/authoring-formats/README.md"
fi
