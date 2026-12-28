#!/usr/bin/env bash

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CATALOGUE="$SCRIPT_DIR/../reference/levers.json"

PASS=0
FAIL=0
fail() {
  echo "FAIL: $*" >&2
  FAIL=$((FAIL + 1))
}
ok() {
  echo "ok: $*"
  PASS=$((PASS + 1))
}
check_catalogue() {
  local out
  out="$(node -e "
const cat = JSON.parse(require('fs').readFileSync(process.argv[1], 'utf8'));
const problems = [];
$2
console.log(problems.length ? problems.join('\\n') : 'CLEAN');
" "$CATALOGUE")"
  if [[ "$out" == "CLEAN" ]]; then
    ok "$1"
  else
    while IFS= read -r line; do fail "$line"; done <<<"$out"
  fi
}

if ! command -v node >/dev/null 2>&1; then
  echo "FAIL: node is required to validate the catalogue" >&2
  exit 1
fi

check_catalogue "catalogue: every lever categorized, cited, postured, dated, with a recheck trigger; no shipped token figures" '
if (cat.schema !== "context-budget.levers/1") problems.push("bad schema tag: " + cat.schema);
const vocab = Object.keys(cat.meta?.categories ?? {});
if (vocab.length < 5) problems.push("category vocabulary incomplete");
const ids = new Set();
for (const l of cat.levers ?? []) {
  const where = "lever " + (l.id ?? "<no id>");
  if (!l.id) problems.push(where + ": missing id");
  else if (ids.has(l.id)) problems.push(where + ": duplicate id");
  else ids.add(l.id);
  if (!vocab.includes(l.category)) problems.push(where + ": category not in vocabulary: " + l.category);
  if (!l.categoryBasis) problems.push(where + ": missing categoryBasis");
  if (!Array.isArray(l.citations) || l.citations.length === 0) problems.push(where + ": no citations");
  else for (const c of l.citations) if (!/^https:\/\//.test(c)) problems.push(where + ": non-URL citation: " + c);
  if (!l.posture) problems.push(where + ": missing posture");
  if (!l.detection) problems.push(where + ": missing detection");
  if (!l.measurement) problems.push(where + ": missing measurement");
  if (!/^\d{4}-\d{2}-\d{2}$/.test(l.verified ?? "")) problems.push(where + ": missing/invalid verified date");
  if (!l.recheckTrigger) problems.push(where + ": missing recheckTrigger");
  if (l.category === "net-negative" && l.posture === "recommendable-on-fit") problems.push(where + ": net-negative lever marked recommendable");
  if (l.category === "unverified-undocumented" && l.posture === "recommendable-on-fit") problems.push(where + ": unverified lever marked recommendable");
  // Token figures do not belong in catalogue rows: the engine measures them.
  // Two shapes are scanned: k-suffixed figures (no legitimate Nk string exists
  // in a row — versions are dotted, counts are words) and plain integers
  // adjacent to the word token in either order.
  const text = JSON.stringify({ ...l, citations: [], emittedConfig: "" });
  const kFigure = text.match(/\b\d+(\.\d+)?k\b/i); // portability-ok: embedded node -e JavaScript regex, not a shell tool pattern
  const plainFigure = text.match(/\b\d{2,}\s*tokens?\b/i) || text.match(/tokens?\s*[:=]?\s*\d{2,}\b/i); // portability-ok: embedded node -e JavaScript regex, not a shell tool pattern
  if (kFigure || plainFigure) {
    problems.push(where + ": looks like a shipped token figure: " + (kFigure || plainFigure)[0].slice(0, 60));
  }
}
if ((cat.levers ?? []).length < 10) problems.push("suspiciously few levers: " + (cat.levers ?? []).length);
'

check_catalogue "disableArtifact is user-scope" '
const artifact = (cat.levers ?? []).find((l) => l.id === "disable-artifact");
if (!artifact) problems.push("missing disable-artifact");
else {
  if (!String(artifact.emittedConfig || "").includes("enableArtifact")) {
    problems.push("disable-artifact emittedConfig is not the user-scope enableArtifact form");
  }
  if (!/user scope/i.test([artifact.scope, ...(artifact.caveats ?? [])].join("\n"))) {
    problems.push("disable-artifact does not say user scope");
  }
}
'

check_catalogue "simple-system-prompt points at the lean-prompt probe and never emits =0" '
const lean = (cat.levers ?? []).find((l) => l.id === "simple-system-prompt");
if (!lean) problems.push("missing simple-system-prompt");
else {
  const cond = String(lean.conditions || "");
  if (!cond.includes("reference/lean-prompt-selector.md")) {
    problems.push("simple-system-prompt conditions do not point at the lean-prompt probe");
  }
  if (/lean_prompt|claude-[a-z]+-\d|opus-\d|haiku|sonnet|\b2\.1\.\d/i.test(cond)) { // portability-ok: JS RegExp, not grep or sed
    problems.push("simple-system-prompt conditions restate the selector instead of pointing at the record");
  }
  if (/=0/.test(String(lean.emittedConfig || ""))) problems.push("simple-system-prompt must not emit =0");
}
'

PROBE="$SCRIPT_DIR/../reference/lean-prompt-selector.md"
if grep -qF '"lean_prompt"' "$PROBE"; then
  ok "the lean-prompt probe ships beside the levers"
else
  fail "the lean-prompt probe is missing from the skill's reference folder"
fi

check_catalogue "bashOutputMaxChars is disclose-only; the removed taskOutputMaxChars is never emitted" '
const bash = (cat.levers ?? []).find((l) => l.id === "bash-output-max-chars");
const task = (cat.levers ?? []).find((l) => l.id === "task-output-max-chars");
if (!bash) problems.push("missing bash-output-max-chars");
else {
  if (bash.posture !== "disclose-only") problems.push("bash-output-max-chars posture");
}
if (!task) problems.push("missing task-output-max-chars");
else {
  if (task.emittedConfig !== null) problems.push("task-output-max-chars must not emit a removed key");
}
'

echo
echo "passed: $PASS, failed: $FAIL"
[[ $FAIL -eq 0 ]] || exit 1
