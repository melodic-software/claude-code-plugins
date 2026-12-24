#!/usr/bin/env bash
# test-scope: plugins/repo-fleet-hygiene/skills/apply/scripts/apply-plan.sh plugins/repo-fleet-hygiene/scripts/github-url.sh
set -euo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT
REPO="$TMP/repo"
git init -q -b main "$REPO"
git -C "$REPO" config user.name t
git -C "$REPO" config user.email t@example.invalid
git -C "$REPO" commit -q --allow-empty -m base
BASE="$(git -C "$REPO" rev-parse HEAD)"
git -C "$REPO" worktree add -q -b feat/wt "$TMP/wt"
git -C "$TMP/wt" commit -q --allow-empty -m work
TIP="$(git -C "$TMP/wt" rev-parse HEAD)"

python3 - "$TMP/plan.json" "$REPO" "$TIP" <<'PY'
import json, sys
out, repo, tip = sys.argv[1:]
target = f"{repo} :: feat/wt"
finding = {"kind": "merged-worktree", "evidence": f"headRefOid {tip}"}
plan = {
    "schema_version": 1, "mode": "read-only", "generated_by": "repo-fleet-hygiene/audit",
    "repositories": [{"canonical": repo, "audited": True, "targets": [{"target": target, "findings": [finding]}]}],
    "actions": [{"canonical": repo, "operation": "cleanup-worktrees", "targets": [target]}],
}
with open(out, "w", encoding="utf-8") as f:
    json.dump(plan, f)
PY

mkdir "$TMP/bin"
cat >"$TMP/bin/git" <<EOF
#!/usr/bin/env bash
"$(command -v git)" "\$@" || exit
[[ "\$*" != *"worktree remove"* ]] || "$(command -v git)" -C "$REPO" update-ref refs/heads/feat/wt "$BASE"
EOF
chmod +x "$TMP/bin/git"
ln -s "$SCRIPT_DIR/apply-plan.sh" "$TMP/bin/apply-plan.sh"

out="$(PATH="$TMP/bin:$PATH" CDPATH="$TMP" bash "$TMP/bin/apply-plan.sh" --plan-file "$TMP/plan.json" --apply --yes 2>&1)" || true
fails=0
for want in "APPLIED: removed worktree $TMP/wt" "SKIP: feat/wt (branch tip drifted after worktree remove)" \
  "Apply summary: applied=1 failed=0 skipped_or_unchanged=0"; do
  if [[ "$out" == *"$want"* ]]; then
    printf 'PASS: a branch that moves after its worktree is removed: %s\n' "$want"
  else
    printf 'FAIL: a branch that moves after its worktree is removed: %s\n%s\n' "$want" "$out" >&2
    fails=1
  fi
done
exit "$fails"
