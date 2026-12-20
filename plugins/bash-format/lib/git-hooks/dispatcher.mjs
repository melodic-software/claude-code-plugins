// GENERATED from lib/git-hooks/dispatcher.mjs by scripts/sync-shared-copies.sh. Do not edit this copy:
// edit the canonical source, then rerun the script.
import { lstatSync } from "node:fs";
import { lf, readText } from "./common.mjs";

export const SENTINEL = "# checks-dispatcher v1";

export const DISPATCHER = `#!/bin/sh
${SENTINEL}
# Runs every check registered for this git hook event: <event>.d/ (this
# directory) and local/<event>.d/ (this clone only). Written by a plugin's
# git-hooks installer; a pre-existing hook kept as <event>.pre-checks runs first.
dir=$(dirname "$0")
event=$(basename "$0")
input=""
if [ "$event" = pre-push ]; then
  input=$(mktemp) || exit 1
  trap 'rm -f "$input"' EXIT
  cat >"$input"
fi
feed() {
  if [ -n "$input" ]; then "$@" <"$input"; else "$@"; fi
}
should_skip() {
  [ "\${CHECKS_NO_BYPASS:-0}" != 1 ] || return 1
  _sk="\${SKIP_PLUGIN_GIT_HOOKS:-}"
  [ -n "$_sk" ] || return 1
  case "$_sk" in
  1 | all) return 0 ;;
  esac
  _sk_rest="$_sk,"
  while [ -n "$_sk_rest" ]; do
    _sk_tok=\${_sk_rest%%,*}
    _sk_rest=\${_sk_rest#*,}
    while [ "\${_sk_tok# }" != "$_sk_tok" ]; do _sk_tok=\${_sk_tok# }; done
    while [ "\${_sk_tok% }" != "$_sk_tok" ]; do _sk_tok=\${_sk_tok% }; done
    if [ -n "$_sk_tok" ] && { [ "$_sk_tok" = "$1" ] || { [ -n "\${2:-}" ] && [ "$_sk_tok" = "$2" ]; }; }; then
      return 0
    fi
  done
  return 1
}
status=0
if [ -f "$dir/$event.pre-checks" ]; then
  feed "$dir/$event.pre-checks" "$@" || status=1
fi
for base in "$dir" "$dir/local"; do
  for marker in "$base/$event.d"/*; do
    [ -f "$marker" ] || continue
    rel=""
    meta=""
    { IFS= read -r rel || [ -n "$rel" ]; IFS= read -r meta || true; } <"$marker"
    [ -n "$rel" ] || continue
    mname=$(basename "$marker")
    p_name=\${mname%%.*}
    e_name=\${mname#*.}
    entry_id="\${p_name}-\${e_name}"
    is_unskippable=0
    case "$meta" in
    '# unskippable'*) is_unskippable=1 ;;
    esac
    if [ "$is_unskippable" -eq 0 ] && should_skip "$entry_id" "$e_name"; then
      printf 'SKIPPED: %s (SKIP_PLUGIN_GIT_HOOKS=%s)\\n' "$entry_id" "$SKIP_PLUGIN_GIT_HOOKS" >&2
      continue
    fi
    if [ ! -f "$base/$rel" ]; then
      echo "checks: $base/$rel is registered but missing" >&2
      status=1
      continue
    fi
    first=""
    IFS= read -r first <"$base/$rel"
    if [ "$is_unskippable" -eq 1 ]; then
      case "$first" in
      '#!/bin/sh'*) (CHECKS_NO_BYPASS=1; export CHECKS_NO_BYPASS; feed sh "$base/$rel" "$@") || status=1 ;;
      *) (CHECKS_NO_BYPASS=1; export CHECKS_NO_BYPASS; feed "$base/$rel" "$@") || status=1 ;;
      esac
    else
      case "$first" in
      '#!/bin/sh'*) feed sh "$base/$rel" "$@" || status=1 ;;
      *) feed "$base/$rel" "$@" || status=1 ;;
      esac
    fi
  done
done
exit $status
`;

export const PRIOR_DISPATCHERS = [
  `#!/bin/sh
${SENTINEL}
# Runs every check registered for this git hook event: <event>.d/ (this
# directory) and local/<event>.d/ (this clone only). Written by a plugin's
# git-hooks installer; a pre-existing hook kept as <event>.pre-checks runs first.
dir=$(dirname "$0")
event=$(basename "$0")
input=""
if [ "$event" = pre-push ]; then
  input=$(mktemp) || exit 1
  trap 'rm -f "$input"' EXIT
  cat >"$input"
fi
feed() {
  if [ -n "$input" ]; then "$@" <"$input"; else "$@"; fi
}
status=0
if [ -f "$dir/$event.pre-checks" ]; then
  feed "$dir/$event.pre-checks" "$@" || status=1
fi
for base in "$dir" "$dir/local"; do
  for marker in "$base/$event.d"/*; do
    [ -f "$marker" ] || continue
    rel=""
    IFS= read -r rel <"$marker" || [ -n "$rel" ] || continue
    if [ ! -f "$base/$rel" ]; then
      echo "checks: $base/$rel is registered but missing" >&2
      status=1
      continue
    fi
    first=""
    IFS= read -r first <"$base/$rel"
    case "$first" in
    '#!/bin/sh'*) feed sh "$base/$rel" "$@" || status=1 ;;
    *) feed "$base/$rel" "$@" || status=1 ;;
    esac
  done
done
exit $status
`,
  `#!/bin/sh
${SENTINEL}
# Runs every check registered for this git hook event: <event>.d/ (this
# directory) and local/<event>.d/ (this clone only). Written by a plugin's
# git-hooks installer; a pre-existing hook kept as <event>.pre-checks runs first.
dir=$(dirname "$0")
event=$(basename "$0")
input=""
if [ "$event" = pre-push ]; then
  input=$(mktemp) || exit 1
  trap 'rm -f "$input"' EXIT
  cat >"$input"
fi
feed() {
  if [ -n "$input" ]; then "$@" <"$input"; else "$@"; fi
}
status=0
if [ -f "$dir/$event.pre-checks" ]; then
  feed "$dir/$event.pre-checks" "$@" || status=1
fi
for base in "$dir" "$dir/local"; do
  for marker in "$base/$event.d"/*; do
    [ -f "$marker" ] || continue
    rel=""
    IFS= read -r rel <"$marker" || [ -n "$rel" ] || continue
    if [ ! -f "$base/$rel" ]; then
      echo "checks: $base/$rel is registered but missing" >&2
      status=1
      continue
    fi
    feed bash "$base/$rel" "$@" || status=1
  done
done
exit $status
`,
];

export const isDispatcher = (text) => text !== null && lf(text) === DISPATCHER;

export function dispatcherState(file) {
  const text = readText(file);
  if (isDispatcher(text)) return "ours";
  if (text !== null && PRIOR_DISPATCHERS.includes(lf(text))) return "prior";
  if (text?.includes(SENTINEL)) return "modified";
  try {
    lstatSync(file);
    return "foreign";
  } catch {
    return "absent";
  }
}
