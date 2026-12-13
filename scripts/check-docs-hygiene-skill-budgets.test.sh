#!/usr/bin/env bash
# test-scope: plugins/docs-hygiene/skills/*/SKILL.md
# test-scope: plugins/docs-hygiene/skills/*/context/*.md
# test-scope: plugins/docs-hygiene/skills/*/actions/*.md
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

check_budget "plugins/docs-hygiene/skills/compress/SKILL.md" 14600
check_budget "plugins/docs-hygiene/skills/extract-ssot/SKILL.md" 11400
check_budget "plugins/docs-hygiene/skills/rename-references/SKILL.md" 11200
check_budget "plugins/docs-hygiene/skills/audit-encapsulation/SKILL.md" 9600

check_contains "plugins/docs-hygiene/skills/compress/SKILL.md" 'articles-setting.sh' "articles-setting.sh resolver"
check_contains "plugins/docs-hygiene/skills/compress/SKILL.md" 'parse-concern-value.sh" --strict' "revert threshold parser"
check_contains "plugins/docs-hygiene/skills/compress/SKILL.md" 'detect-caveman.sh' "caveman detector"
check_contains "plugins/docs-hygiene/skills/compress/SKILL.md" 'git status --porcelain -uall' "lint write-guard status check"
check_contains "plugins/docs-hygiene/skills/compress/SKILL.md" 'git hash-object' "lint write-guard hash check"
check_contains "plugins/docs-hygiene/skills/compress/SKILL.md" 'env -C <repo-root>' "env -C cross-repo lint rule"
check_contains "plugins/docs-hygiene/skills/compress/SKILL.md" 'docs-hygiene:compare-labeler' "compare-labeler agent"
check_contains "plugins/docs-hygiene/skills/compress/SKILL.md" 'verification: skipped (<level>)' "verification skip marker"

check_contains "plugins/docs-hygiene/skills/extract-ssot/SKILL.md" 'Rule of Three' "Rule of Three boundary"
check_contains "plugins/docs-hygiene/skills/extract-ssot/SKILL.md" 'status: closed' "closed roster marker"
check_contains "plugins/docs-hygiene/skills/extract-ssot/SKILL.md" '/docs-hygiene:audit-encapsulation detect' "audit-encapsulation handoff"
check_contains "plugins/docs-hygiene/skills/extract-ssot/SKILL.md" 'WARN-borderline' "WARN-borderline verification scope"

# shellcheck disable=SC2016
# portability-ok: literal fixed-string needle passed to grep -Fq (not a GNU grep regex)
check_contains "plugins/docs-hygiene/skills/rename-references/SKILL.md" '\B/<old>([^\w-]|$)' "slash-token regex"
check_contains "plugins/docs-hygiene/skills/rename-references/SKILL.md" 'context/patterns.md' "pattern library pointer"
check_contains "plugins/docs-hygiene/skills/rename-references/SKILL.md" '--include-historical' "historical override flag"
check_contains "plugins/docs-hygiene/skills/rename-references/SKILL.md" 'keep ADR file names, numbers, and links to them unchanged' "ADR filename stability rule"

check_contains "plugins/docs-hygiene/skills/audit-encapsulation/SKILL.md" 'scripts/detect.sh' "detect.sh invocation"
check_contains "plugins/docs-hygiene/skills/audit-encapsulation/SKILL.md" '--apply-filters' "detect.sh --apply-filters flag"
check_contains "plugins/docs-hygiene/skills/audit-encapsulation/SKILL.md" 'audit-encapsulation-allowlist.tsv' "allowlist path"
check_contains "plugins/docs-hygiene/skills/audit-encapsulation/SKILL.md" '# TODO(audit-encapsulation):' "missing public action TODO marker"

check_spoke_cites() {
  local skill="$1"
  local sdir="$ROOT/plugins/docs-hygiene/skills/$skill"
  local out
  out="$(
    python3 - "$sdir" <<'PY'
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
  )"
  if [[ -z "$out" ]]; then
    ok "plugins/docs-hygiene/skills/$skill spoke SKILL.md heading/anchor cites resolve"
  else
    bad "plugins/docs-hygiene/skills/$skill spoke cites" "$out"
  fi
}

check_spoke_cites "compress"
check_spoke_cites "extract-ssot"
check_spoke_cites "rename-references"
check_spoke_cites "audit-encapsulation"

test_harness::report
