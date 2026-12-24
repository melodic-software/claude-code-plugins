#!/usr/bin/env bash
# test-scope: plugins/code-tidying/scripts/comment-settings.sh plugins/code-tidying/skills/remove-comments/scripts/settings.sh plugins/code-tidying/skills/tidy/scripts/comment-settings.sh plugins/code-tidying/lib/yaml-subset.awk plugins/code-tidying/lib/resolve-convention-home.sh plugins/code-tidying/lib/standards-checkout.sh plugins/code-tidying/lib/automation-conventions.sh plugins/code-tidying/lib/automation-conventions-query.mjs plugins/code-tidying/lib/automation-conventions-query.jq plugins/code-tidying/schemas/comment-policy.schema.json
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG STANDARDS_DIR
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILLS="$HERE/../skills"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

fails=0
check() {
  if [[ "$3" == "$2" ]]; then
    printf 'ok   - %s\n' "$1"
  else
    printf 'FAIL - %s\n  want: %q\n  got:  %q\n' "$1" "$2" "$3" >&2
    fails=$((fails + 1))
  fi
}

repo="$TMP/repo"
git init -q "$repo"
mkdir -p "$repo/team"
printf '<!-- BEGIN GENERATED: convention-home -->\nTeam conventions live in %s.\n<!-- END GENERATED: convention-home -->\n' "\`team\`" >"$repo/AGENTS.md"
printf 'comment_posture: none\ncomment_lint: report\ndoc_scope: public\ndoc_max_lines: 5\n' >"$repo/team/comment-policy.yaml"

want=$'comment_posture\tnone\tteam/comment-policy.yaml\ncomment_lint\treport\tteam/comment-policy.yaml\ndoc_scope\tpublic\tteam/comment-policy.yaml\ndoc_max_lines\t5\tteam/comment-policy.yaml'
for entry in "$HERE/comment-settings.sh" "$SKILLS/remove-comments/scripts/settings.sh" "$SKILLS/tidy/scripts/comment-settings.sh"; do
  check "${entry#"$HERE/"} reads the team file in the bound convention home" "$want" \
    "$(bash "$entry" "$repo" 2>&1 | grep -E '^(comment_posture|comment_lint|doc_scope|doc_max_lines)[[:space:]]')"
done

printf '{"schemaVersion":1,"conventions":{"commentPolicy":{"lint":"block"}}}\n' >"$repo/automation.json"
check 'a key in automation.json wins over the team file, and the other keys still come from the team file' \
  $'comment_posture\tnone\tteam/comment-policy.yaml\ncomment_lint\tblock\tautomation.json' \
  "$(bash "$HERE/comment-settings.sh" "$repo" 2>&1 | grep -E '^comment_(posture|lint)[[:space:]]')"
rm "$repo/automation.json"

schema_keys() {
  python3 -I -c 'import json, sys; print(*sorted(k for k in json.load(open(sys.argv[1]))["properties"] if k[0] != "$"), sep="\n")' "$HERE/../schemas/comment-policy.schema.json"
}
engine_keys() {
  bash "$HERE/comment-settings.sh" "$repo" | cut -f1
  for key in comment_lint_allow comment_lint_exclude comment_lint_keep_opening; do
    bash "$HERE/comment-settings.sh" --list "$key" "$repo" >/dev/null && printf '%s\n' "$key"
  done
}
documented="$(schema_keys)"
check 'the schema documents the lint level' comment_lint "$(grep -x comment_lint <<<"$documented")"
check 'the engine reads every key the schema documents' '' "$(comm -23 - <(engine_keys | sort) <<<"$documented")"

((fails == 0))
