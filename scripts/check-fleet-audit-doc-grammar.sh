#!/usr/bin/env bash
set -uo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 2

SCRIPT="${FLEET_DOC_GRAMMAR_SCRIPT:-plugins/repo-fleet-hygiene/skills/audit/scripts/audit-fleet.sh}"
SKILL="${FLEET_DOC_GRAMMAR_SKILL:-plugins/repo-fleet-hygiene/skills/audit/SKILL.md}"
if [[ -z "${FLEET_DOC_GRAMMAR_SCRIPT:-}" && -f scripts/ensure-assembled-plugins.sh ]] &&
  bash scripts/ensure-assembled-plugins.sh --should-use 2>/dev/null; then
  SCRIPT="$(bash scripts/ensure-assembled-plugins.sh --resolve "$SCRIPT")" || exit 2
fi

case "${1:-}" in
  --check) ;;
  *)
    echo "usage: $(basename "$0") --check" >&2
    exit 2
    ;;
esac

if [[ ! -f "$SCRIPT" ]]; then
  echo "check-fleet-audit-doc-grammar: collector not found: $SCRIPT" >&2
  exit 2
fi
if [[ ! -f "$SKILL" ]]; then
  echo "check-fleet-audit-doc-grammar: skill not found: $SKILL" >&2
  exit 2
fi

seal_dir="$(mktemp -d)"
probe_out="$seal_dir/probe.out"
trap 'rm -rf "$seal_dir"' EXIT
probe_cwd="$seal_dir/a/b/c/d"
mkdir -p "$seal_dir/home" "$seal_dir/xdg" "$seal_dir/project" "$seal_dir/probe" "$probe_cwd"

script_abs="$(cd "$(dirname "$SCRIPT")" && pwd)/$(basename "$SCRIPT")"
run_sealed() {
  (cd "$probe_cwd" && env -i \
    PATH="$PATH" \
    HOME="$seal_dir/home" \
    USERPROFILE="$seal_dir/home" \
    XDG_CONFIG_HOME="$seal_dir/xdg" \
    CLAUDE_PROJECT_DIR="$seal_dir/project" \
    TMPDIR="$seal_dir/probe" \
    REPO_FLEET_GHQ_BIN="$seal_dir/no-ghq" \
    bash "$script_abs" "$@") >"$probe_out" 2>&1
}

classify_bare_positional() {
  local missing="$seal_dir/probe/missing-plan-$$.json"
  local bare="$seal_dir/probe/bare-dir-$$"
  mkdir -p "$bare"
  run_sealed --apply-plan "$missing" "$bare" || true
  if grep -Fq "unknown argument" "$probe_out"; then
    printf 'rejected'
  elif grep -Fq "cannot be combined with audit discovery flags" "$probe_out"; then
    printf 'accepted'
  elif grep -Fq "apply-plan file not found" "$probe_out"; then
    printf 'ignored'
  else
    echo "check-fleet-audit-doc-grammar: probe inconclusive (bare positional): $(tr '\n' ' ' <"$probe_out")" >&2
    exit 2
  fi
}

argument_hint_has_bare() {
  local hint
  hint="$(grep -m1 -E '^argument-hint:' "$SKILL" || true)"
  [[ "$hint" == *'[<dir>]'* ]]
}

grammar_spans() {
  awk '
    /^## Input resolution/ { p = 1; next }
    p && /^## / { exit }
    p && /^- `/ {
      line = $0
      sub(/^- `/, "", line)
      sub(/`.*/, "", line)
      if (length(line) > 0) print line
    }
  ' "$SKILL"
}

grammar_covers_token() {
  local token="$1" span
  while IFS= read -r span; do
    if [[ "$span" == "$token" || "$span" == "$token "* ]]; then
      return 0
    fi
  done < <(grammar_spans)
  return 1
}

probe_no_scope_and_collect_tokens() {
  local tokens_file="$1" rc=0
  run_sealed || rc=$?
  if [[ "$rc" -eq 0 ]]; then
    echo "check-fleet-audit-doc-grammar: no-scope probe exited 0 (expected non-zero stop)" >&2
    exit 2
  fi
  if ! grep -Fq "no scope resolved" "$probe_out"; then
    echo "check-fleet-audit-doc-grammar: probe inconclusive (no-scope): $(tr '\n' ' ' <"$probe_out")" >&2
    exit 2
  fi
  if ! grep -Eq 'Give it a scope instead|Add scope to that config' "$probe_out"; then
    echo "check-fleet-audit-doc-grammar: no-scope stop missing remedy block" >&2
    exit 1
  fi
  if grep -Eq 'Fleet verdict|Repo Fleet Hygiene —|repositories_audited' "$probe_out"; then
    echo "check-fleet-audit-doc-grammar: no-scope probe produced a report instead of stopping" >&2
    exit 1
  fi

  : >"$tokens_file"
  while IFS= read -r line; do
    case "$line" in
      '  <dir>'* | '  --'[a-z]*)
        read -r token _ <<<"$line"
        printf '%s\n' "$token" >>"$tokens_file"
        ;;
      *) ;;
    esac
  done <"$probe_out"
  if [[ ! -s "$tokens_file" ]]; then
    echo "check-fleet-audit-doc-grammar: probe inconclusive (no scope tokens in remedy)" >&2
    exit 2
  fi
  sort -u -o "$tokens_file" "$tokens_file"
}

errors=0

bare_status="$(classify_bare_positional)"
case "$bare_status" in
  accepted)
    if ! argument_hint_has_bare; then
      echo "MISSING BARE POSITIONAL: parser accepts a bare <dir> but argument-hint does not document [<dir>]" >&2
      errors=$((errors + 1))
    fi
    if ! grammar_covers_token '<dir>'; then
      echo "MISSING GRAMMAR BULLET: parser accepts a bare <dir> but Input resolution has no \`<dir>\` bullet" >&2
      errors=$((errors + 1))
    fi
    ;;
  rejected | ignored)
    if argument_hint_has_bare; then
      echo "STALE BARE POSITIONAL: argument-hint documents [<dir>] but parser does not accept a bare path ($bare_status)" >&2
      errors=$((errors + 1))
    fi
    if grammar_covers_token '<dir>'; then
      echo "STALE GRAMMAR BULLET: Input resolution documents \`<dir>\` but parser does not accept a bare path ($bare_status)" >&2
      errors=$((errors + 1))
    fi
    ;;
  *)
    echo "check-fleet-audit-doc-grammar: probe inconclusive (bare status '$bare_status')" >&2
    exit 2
    ;;
esac

tokens_tmp="$seal_dir/tokens"
probe_no_scope_and_collect_tokens "$tokens_tmp"

while IFS= read -r token; do
  [[ "$token" == '<dir>' ]] && continue
  if ! grammar_covers_token "$token"; then
    echo "MISSING GRAMMAR BULLET: remedy names $token but Input resolution has no matching bullet" >&2
    errors=$((errors + 1))
  fi
done <"$tokens_tmp"

if [[ "$errors" -gt 0 ]]; then
  echo "check-fleet-audit-doc-grammar: FAILED — $errors gap(s)" >&2
  exit 1
fi

echo "check-fleet-audit-doc-grammar: passed — documented grammar matches parser probes"
exit 0
