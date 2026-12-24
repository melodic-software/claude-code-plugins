#!/usr/bin/env bash
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SELF_DIR/check-fleet-audit-doc-grammar.sh"

# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"
# shellcheck source=lib/fixture-tree.sh
. "$SELF_DIR/lib/fixture-tree.sh"
# shellcheck source=lib/changed-files.sh
. "$SELF_DIR/lib/changed-files.sh"

repo="" hist=""

write_stub_script() {
  local path="$1"
  local bare_mode="$2"
  local noscope_mode="$3"
  cat >"$path" <<EOF
#!/usr/bin/env bash
set -uo pipefail
# synthetic audit-fleet stub for doc-grammar self-test
if [[ "\${1:-}" == "--apply-plan" ]]; then
  case "$bare_mode" in
  accept)
    if [[ \$# -ge 3 ]]; then
      echo "Error: --apply-plan cannot be combined with audit discovery flags" >&2
      exit 2
    fi
    echo "Error: apply-plan file not found: \$2" >&2
    exit 2
    ;;
  reject)
    if [[ \$# -ge 3 ]]; then
      echo "Error: unknown argument: \$3" >&2
      exit 2
    fi
    echo "Error: apply-plan file not found: \$2" >&2
    exit 2
    ;;
  noise)
    echo "Error: something unexpected happened" >&2
    exit 2
    ;;
  esac
fi
if [[ \$# -eq 0 ]]; then
  case "$noscope_mode" in
  remedy)
    echo "Error: no scope resolved: no bare path, --root, or --repo, and no config-supplied fleet.root/fleet.repo" >&2
    cat >&2 <<'REMEDY'

No bare path, --root, --repo, or --config was given, so no repository scope resolved. Give it a scope instead:

  <dir>            bare path — same as --root (drive roots like D: are allowed)
  --root <dir>     bounded recursive repository discovery
  --repo <dir>     one exact repository or worktree
  --config <file>  a Git-format fleet config listing fleet.root / fleet.repo entries

Or run /repo-fleet-hygiene:setup apply to write a config the audit picks up on its own.
REMEDY
    exit 2
    ;;
  report)
    echo "Error: no scope resolved: no bare path, --root, or --repo, and no config-supplied fleet.root/fleet.repo" >&2
    echo "Give it a scope instead:" >&2
    echo "  --root <dir>     bounded recursive repository discovery" >&2
    echo "Fleet verdict: CLEAN" >&2
    exit 2
    ;;
  noise)
    echo "Error: unexpected no-scope failure mode" >&2
    exit 2
    ;;
  esac
fi
echo "Error: unexpected stub invocation: \$*" >&2
exit 2
EOF
  chmod +x "$path"
}

write_skill() {
  local path="$1"
  local hint="$2"
  shift 2
  {
    printf '%s\n' '---'
    printf 'argument-hint: "%s"\n' "$hint"
    printf '%s\n' '---'
    printf '%s\n' ''
    printf '%s\n' '## Input resolution'
    printf '%s\n' ''
    local bullet
    for bullet in "$@"; do
      # shellcheck disable=SC2016 # markdown code spans use literal backticks
      printf -- '- `%s`: synthetic grammar bullet\n' "$bullet"
    done
    printf '%s\n' ''
    printf '%s\n' '## Evidence rules'
    printf '%s\n' ''
    printf '%s\n' 'Synthetic skill body.'
  } >"$path"
}

AUDIT=plugins/repo-fleet-hygiene/skills/audit
FULL_HINT='[<dir>]... [--root <dir>]... [--repo <dir>]... [--config <file>] | --apply-plan <path>'
FULL_BULLETS=('<dir>' '--root <dir>' '--repo <dir>' '--config <file>')

mk_tree() {
  local bare_mode="$1" noscope_mode="$2" hint="$3"
  shift 3
  fixture_tree::build repo --sut "$SCRIPT" --plugins || return 1
  mkdir -p "$repo/$AUDIT/scripts"
  write_stub_script "$repo/$AUDIT/scripts/audit-fleet.sh" "$bare_mode" "$noscope_mode"
  write_skill "$repo/$AUDIT/SKILL.md" "$hint" "$@"
}

run_check() {
  local repo="$1"
  (cd "$repo" && bash scripts/check-fleet-audit-doc-grammar.sh --check)
}

expect_red() {
  local label="$1" out rc needle
  shift
  out="$(run_check "$repo" 2>&1)"
  rc=$?
  rm -rf "$repo"
  for needle in "$@"; do
    if [[ $rc -eq 0 || "$out" != *"$needle"* ]]; then
      fail "$label: expected a non-zero exit naming '$needle', got rc=$rc out='$out'"
      return
    fi
  done
  ok "$label"
}

mk_tree accept remedy "$FULL_HINT" "${FULL_BULLETS[@]}" '--apply-plan <path>'
if run_check "$repo" >/dev/null; then ok "aligned skill+parser passes --check"; else fail "aligned tree wrongly flagged"; fi
rm -rf "$repo"

mk_tree accept remedy '[--root <dir>]... [--repo <dir>]... [--config <file>] | --apply-plan <path>' "${FULL_BULLETS[@]}"
expect_red "missing bare positional in argument-hint red-lines" "MISSING BARE POSITIONAL"

mk_tree accept remedy "$FULL_HINT" '--root <dir>' '--repo <dir>' '--config <file>'
expect_red "missing <dir> grammar bullet red-lines" "MISSING GRAMMAR BULLET" '<dir>'

mk_tree accept remedy '[<dir>]... [--root <dir>]... [--config <file>] | --apply-plan <path>' \
  '<dir>' '--root <dir>' '--config <file>'
expect_red "missing --repo grammar bullet red-lines" "MISSING GRAMMAR BULLET" '--repo'

mk_tree reject remedy "$FULL_HINT" "${FULL_BULLETS[@]}"
expect_red "stale bare positional in argument-hint red-lines" "STALE BARE POSITIONAL"

mk_tree accept report "$FULL_HINT" "${FULL_BULLETS[@]}"
expect_red "no-scope report-instead-of-stop red-lines" "produced a report"

for probe in 'bare noise remedy' 'no-scope accept noise'; do
  read -r name bare_mode noscope_mode <<<"$probe"
  mk_tree "$bare_mode" "$noscope_mode" "$FULL_HINT" "${FULL_BULLETS[@]}"
  out="$(run_check "$repo" 2>&1)"
  rc=$?
  if [[ $rc -eq 2 && "$out" == *"probe inconclusive"* ]]; then
    ok "inconclusive $name probe exits 2"
  else
    fail "inconclusive $name probe not guarded: rc=$rc out='$out'"
  fi
  rm -rf "$repo"
done

if changed_files::verify_base a6be07f9; then
  fixture_tree::build hist --sut "$SCRIPT"
  mkdir -p "$hist/a6be07f9/plugins/repo-fleet-hygiene/skills/audit/scripts"
  git show a6be07f9:plugins/repo-fleet-hygiene/skills/audit/scripts/audit-fleet.sh \
    >"$hist/a6be07f9/plugins/repo-fleet-hygiene/skills/audit/scripts/audit-fleet.sh" ||
    {
      echo "FAIL: cannot read a6be07f9's audit-fleet.sh" >&2
      exit 1
    }
  git show a6be07f9:plugins/repo-fleet-hygiene/skills/audit/SKILL.md \
    >"$hist/a6be07f9/plugins/repo-fleet-hygiene/skills/audit/SKILL.md" ||
    {
      echo "FAIL: cannot read a6be07f9's SKILL.md" >&2
      exit 1
    }
  chmod +x "$hist/a6be07f9/plugins/repo-fleet-hygiene/skills/audit/scripts/audit-fleet.sh"
  out="$(
    cd "$hist" &&
      FLEET_DOC_GRAMMAR_SCRIPT="$hist/a6be07f9/plugins/repo-fleet-hygiene/skills/audit/scripts/audit-fleet.sh" \
        FLEET_DOC_GRAMMAR_SKILL="$hist/a6be07f9/plugins/repo-fleet-hygiene/skills/audit/SKILL.md" \
        bash scripts/check-fleet-audit-doc-grammar.sh --check 2>&1
  )"
  rc=$?
  if [[ $rc -ne 0 && "$out" == *"MISSING BARE POSITIONAL"* ]]; then
    ok "historical a6be07f9 goes red naming missing bare positional"
  else
    fail "historical a6be07f9 did not go red as expected: rc=$rc out='$out'"
  fi
  rm -rf "$hist"
else
  fail "historical proof unavailable (a6be07f9 not in this clone)"
fi

if (cd "$SELF_DIR/.." && bash scripts/check-fleet-audit-doc-grammar.sh --check) >/dev/null; then
  ok "repository skill+parser passes --check"
else
  fail "repository skill+parser fails --check"
fi

test_harness::report
