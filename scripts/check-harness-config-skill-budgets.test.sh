#!/usr/bin/env bash
# test-scope: plugins/harness-config/skills/*/SKILL.md
# test-scope: plugins/harness-config/skills/*/context/*.md
# test-scope: plugins/harness-config/skills/*/reference/*.md
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
ROOT="$(cd "$SELF_DIR/.." && pwd)" || exit 2
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2

check_budget() {
  local rel="$1" max_bytes="$2"
  local path="$ROOT/$rel"
  if [[ ! -f "$path" ]]; then
    bad "$rel exists" "missing $path"
    return
  fi
  local bytes
  bytes="$(wc -c <"$path" | tr -d '[:space:]')"
  if ((bytes <= max_bytes)); then
    ok "$rel (${bytes} B <= ${max_bytes} B)"
  else
    bad "$rel ceiling" "${bytes} B > ${max_bytes} B"
  fi
}

check_contains() {
  local rel="$1" needle="$2" label="$3"
  local path="$ROOT/$rel"
  if grep -Fq -- "$needle" "$path"; then
    ok "$rel keeps $label"
  else
    bad "$rel missing $label" "expected substring: $needle"
  fi
}

check_budget "plugins/harness-config/skills/audit-instructions/SKILL.md" 20300
check_budget "plugins/harness-config/skills/audit-pass/SKILL.md" 19600
check_budget "plugins/harness-config/skills/audit-prompting-postures/SKILL.md" 10900

check_contains "plugins/harness-config/skills/audit-instructions/SKILL.md" 'Withheld suggestion (unattended): /doctor' "unattended /doctor withheld line"
check_contains "plugins/harness-config/skills/audit-instructions/SKILL.md" 'not even a note that it was skipped or why' "silent native_suggestions off rule"
check_contains "plugins/harness-config/skills/audit-instructions/SKILL.md" 'resolve-convention-home.sh' "convention home resolver"
check_contains "plugins/harness-config/skills/audit-instructions/SKILL.md" 'instruction-scan.sh' "instruction pre-scan script"
check_contains "plugins/harness-config/skills/audit-instructions/SKILL.md" 'restatement-scan.py' "restatement pre-scan script"
check_contains "plugins/harness-config/skills/audit-instructions/SKILL.md" 'conflict-scan.sh' "conflict pre-scan script"
check_contains "plugins/harness-config/skills/audit-instructions/SKILL.md" '--window-tokens <lane model window> --fraction 0.25 --bytes-per-token 2.7' "lane sizing partition command"
check_contains "plugins/harness-config/skills/audit-instructions/SKILL.md" 'RESIDENCY-UNRESOLVED' "unresolved residency token"
check_contains "plugins/harness-config/skills/audit-instructions/SKILL.md" 'verification: skipped (<level>)' "verification skip marker"

check_contains "plugins/harness-config/skills/audit-pass/SKILL.md" 'If it fails, the run ends there: take no lease, dispatch no lane, write nothing.' "non-git stop in Phase 0"
check_contains "plugins/harness-config/skills/audit-pass/SKILL.md" 'scripts/run-state.sh' "run-state script"
check_contains "plugins/harness-config/skills/audit-pass/SKILL.md" 'scripts/state-digest.sh' "state-digest script"
check_contains "plugins/harness-config/skills/audit-pass/SKILL.md" 'scripts/finding-identity.sh' "finding-identity script"
check_contains "plugins/harness-config/skills/audit-pass/SKILL.md" 'scripts/assemble.sh' "assemble script"
check_contains "plugins/harness-config/skills/audit-pass/SKILL.md" 'guarded-append' "guarded-append enforcement"
check_contains "plugins/harness-config/skills/audit-pass/SKILL.md" 'personal-only, not applied' "team-layer-only suppression marker"
check_contains "plugins/harness-config/skills/audit-pass/SKILL.md" 'fresh-eyes-exempt: deterministic-gate' "self-check exemption marker"

check_contains "plugins/harness-config/skills/audit-prompting-postures/SKILL.md" 'agents-md-liveness.md' "AGENTS.md liveness pointer"
check_contains "plugins/harness-config/skills/audit-prompting-postures/SKILL.md" 'wording-unverified' "lazy subpage degradation marker"
check_contains "plugins/harness-config/skills/audit-prompting-postures/SKILL.md" '/corrections:codify "<the rule>"' "P7 codify proposal rule"
check_contains "plugins/harness-config/skills/audit-prompting-postures/SKILL.md" 'persist-report.sh' "atomic report persister"

check_spoke_cites() {
  local skill="$1"
  local sdir="$ROOT/plugins/harness-config/skills/$skill"
  local out rc=0
  out="$(
    python3 - "$sdir" 2>&1 <<'PY'
import glob, os, re, sys
sdir = sys.argv[1]
def slug(h):
    s = re.sub(r"[`*_]", "", h.strip().lower())
    s = re.sub(r"[^a-z0-9 \t\n-]", "", s)
    return re.sub(r"[ \t\n]+", "-", s)
body = open(os.path.join(sdir, "SKILL.md")).read()
headings = [m.group(1).strip() for m in re.finditer(r"^#{1,6}[ \t]+(.+)$", body, re.M)]
slugs = {slug(h) for h in headings}
hlower = {h.lower() for h in headings}
errors = []
for sub in ("context", "actions", "reference"):
    for sp in sorted(glob.glob(os.path.join(sdir, sub, "*.md"))):
        rel = os.path.relpath(sp, sdir)
        txt = open(sp).read()
        for m in re.finditer(r"\.\./SKILL\.md#([a-z0-9-]+)", txt):
            if m.group(1) not in slugs:
                errors.append(f"{rel}: missing anchor #{m.group(1)}")
        for m in re.finditer(r"(?:\.\./)?SKILL\.md`?[ \t\n]+\"([^\"]+)\"", txt):
            hd = " ".join(m.group(1).split())
            if hd.lower() not in hlower and slug(hd) not in slugs:
                errors.append(f"{rel}: missing heading \"{hd}\"")
if errors:
    print("; ".join(errors))
    sys.exit(1)
PY
  )" || rc=$?
  if ((rc == 0)) && [[ -z "$out" ]]; then
    ok "plugins/harness-config/skills/$skill spoke SKILL.md heading/anchor cites resolve"
  else
    bad "plugins/harness-config/skills/$skill spoke cites" "${out:-validator exited $rc}"
  fi
}

check_spoke_cites "audit-instructions"
check_spoke_cites "audit-pass"
check_spoke_cites "audit-prompting-postures"

test_harness::report
