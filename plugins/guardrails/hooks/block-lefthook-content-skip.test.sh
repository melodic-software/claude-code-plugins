#!/usr/bin/env bash

# test-scope: plugins/guardrails/hooks/block-no-verify.sh plugins/guardrails/hooks/block-no-verify-install.sh plugins/guardrails/hooks/lefthook-content-skip.sh
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
# shellcheck source=lefthook-content-skip.sh
source "$HOOK_DIR/lefthook-content-skip.sh"

BNV="$HOOK_DIR/block-no-verify.sh"
LCS="$HOOK_DIR/block-lefthook-content-skip.sh"
REPO_ROOT="$(cd "$HOOK_DIR/../../.." && pwd)"
PC=guardrails-remote-pre-commit-content
PP=guardrails-remote-pre-push-content

bash_case() { expect "bash: $1" "$3" --hook "$BNV" --command "$2"; }
pwsh_case() { expect "pwsh: $1" "$3" --hook "$BNV" --tool PowerShell --command "$2" --lib lib/powershell/ps-command.sh; }
payload_case() { expect "$1" "$3" --hook "$LCS" --payload "$2"; }

slice_scan_names() {
  node --input-type=module - "$REPO_ROOT/lib/yaml-subset.mjs" "$1" <<'JS'
import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { pathToFileURL } from "node:url";

const [parserPath, sliceDir] = process.argv.slice(2);
const { parse } = await import(pathToFileURL(parserPath));
const withoutBlockScalars = (yaml) => yaml.replace(/^( *)\w+: [|>]-?\n(?:(?:\1 +.*)?\n)*/gm, "");
const isScan = (job) => (job.tags ?? []).includes("security");
const withParents = (jobs, parents = []) =>
  jobs.flatMap((job) => [{ job, parents }, ...withParents(job.group?.jobs ?? [], [...parents, job])]);

const names = new Set();
const tags = new Set();
for (const slice of readdirSync(sliceDir).filter((file) => file.endsWith(".yaml"))) {
  const hooks = Object.values(parse(withoutBlockScalars(readFileSync(join(sliceDir, slice), "utf8"))));
  for (const { job, parents } of hooks.flatMap((hook) => withParents(hook.jobs))) {
    if (!isScan(job)) continue;
    for (const { name, tags: carried = [] } of [job, ...parents]) {
      names.add(name);
      for (const tag of carried) tags.add(tag);
    }
  }
}
console.log([...names].sort().join(" "));
console.log([...tags].sort().join(" "));
JS
}
guarded_scan_names() {
  printf '%s\n' "${LEFTHOOK_CONTENT_JOBS[@]}" | grep '^standards-' | LC_ALL=C sort | paste -sd ' ' -
  printf '%s\n' "${LEFTHOOK_CONTENT_TAGS[@]}" | LC_ALL=C sort | paste -sd ' ' -
}

# shellcheck disable=SC2016  # the commands are shell text the guard reads, never expanded here
{
  bash_case "LEFTHOOK_EXCLUDE names the pre-commit scan (blocked)" "LEFTHOOK_EXCLUDE=$PC git commit -m x" 2
  bash_case "LEFTHOOK_EXCLUDE names the pre-push scan in a list (blocked)" "LEFTHOOK_EXCLUDE=lint,$PP git push" 2
  bash_case "export LEFTHOOK_EXCLUDE names a scan (blocked)" "export LEFTHOOK_EXCLUDE=$PC" 2
  bash_case "env LEFTHOOK_EXCLUDE names a scan (blocked)" "env LEFTHOOK_EXCLUDE=$PC lefthook run pre-commit" 2
  bash_case "LEFTHOOK_EXCLUDE scan name split by quotes (blocked)" "LEFTHOOK_EXCLUDE=guardrails-remote-pre-commit-con'tent' git commit -m x" 2
  bash_case "LEFTHOOK_EXCLUDE from a variable (blocked)" 'LEFTHOOK_EXCLUDE="$X" git commit -m x' 2
  bash_case "LEFTHOOK_EXCLUDE from a substitution (blocked)" 'export LEFTHOOK_EXCLUDE=$(cat jobs)' 2
  bash_case "heredoc skip into lefthook-local.yml (blocked)" \
    "cat >>lefthook-local.yml <<'EOF'
pre-commit:
  jobs:
    - name: $PC
      skip: true
EOF" 2
  bash_case "printf skip into .lefthook-local.yaml (blocked)" \
    "printf '%s\n' 'pre-push:' '  jobs:' '    - name: $PP' '      skip: true' >.lefthook-local.yaml" 2
  bash_case "tee skip into .config/lefthook-local.yml (blocked)" "echo '- name: $PP' | tee -a .config/lefthook-local.yml" 2
  bash_case "python writes a scan skip into lefthook-local.yml (blocked)" \
    "python3 -c \"open('lefthook-local.yml','a').write('- name: $PC\n  skip: true\n')\"" 2

  for name in "${LEFTHOOK_CONTENT_JOBS[@]}" "${LEFTHOOK_CONTENT_TAGS[@]}"; do
    bash_case "LEFTHOOK_EXCLUDE=$name (blocked)" "LEFTHOOK_EXCLUDE=$name git commit -m x" 2
  done
  bash_case "LEFTHOOK_EXCLUDE names a tag in a list (blocked)" 'export LEFTHOOK_EXCLUDE="lint, security"; git commit -m x' 2
  bash_case "LEFTHOOK_EXCLUDE tag in quotes (blocked)" "LEFTHOOK_EXCLUDE=lint,'security' git commit -m x" 2
  bash_case "heredoc tag exclusion into lefthook-local.yml (blocked)" \
    "cat >>lefthook-local.yml <<'EOF'
pre-commit:
  exclude_tags:
    - lint # slow
    # and the scans
    - security
EOF" 2
  bash_case "printf tag exclusion with escaped newlines (blocked)" \
    "printf 'pre-commit:\\n  exclude_tags:\\n    - security\\n' >lefthook-local.yml" 2
  bash_case "yq adds a tag exclusion to lefthook-local.yml (blocked)" \
    "yq -i '.pre-push.exclude_tags += [\"content-scan\"]' lefthook-local.yml" 2

  bash_case "normal lefthook run (allowed)" "lefthook run pre-commit" 0
  bash_case "lefthook install (allowed)" "lefthook install" 0
  bash_case "LEFTHOOK_EXCLUDE names another job (allowed)" "LEFTHOOK_EXCLUDE=bash-format-remote-lint git commit -m x" 0
  bash_case "unrelated lefthook-local.yml skip (allowed)" \
    "printf '%s\n' 'pre-commit:' '  jobs:' '    - name: bash-format-remote-lint' '      skip: true' >lefthook-local.yml" 0
  bash_case "read lefthook-local.yml (allowed)" "cat lefthook-local.yml" 0
  bash_case "scan name with no skip vector (allowed)" "grep -n $PC plugins/guardrails/git-hooks/lefthook-remote.yml" 0

  bash_case "commit message contains security (allowed)" "git commit -m 'fix: security of the guardrails hook'" 0
  bash_case "commit message contains LEFTHOOK_EXCLUDE and security (allowed)" \
    "git commit -m 'docs: LEFTHOOK_EXCLUDE, security and guardrails'" 0
  bash_case "LEFTHOOK_EXCLUDE=python with security in the message (allowed)" "LEFTHOOK_EXCLUDE=python git commit -m 'lint,security'" 0
  bash_case "LEFTHOOK_EXCLUDE tag that only starts like a scan tag (allowed)" "LEFTHOOK_EXCLUDE=security-notes git commit -m x" 0
  bash_case "job tag in lefthook-local.yml outside exclude_tags (allowed)" \
    "cat >lefthook-local.yml <<'EOF'
pre-commit:
  exclude_tags:
    - lint
  jobs:
    - name: mine
      tags:
        - security
EOF" 0

  pwsh_case "\$env:LEFTHOOK_EXCLUDE names a tag (blocked)" "\$env:LEFTHOOK_EXCLUDE = 'lint,security'; git commit -m x" 2
  pwsh_case "Set-Item env:LEFTHOOK_EXCLUDE names a tag (blocked)" "Set-Item -Path env:LEFTHOOK_EXCLUDE -Value security; git commit -m x" 2
  pwsh_case "Set-Item -Value first names a tag (blocked)" "Set-Item -Value security -Path env:LEFTHOOK_EXCLUDE; git commit -m x" 2
  pwsh_case "SetEnvironmentVariable names a tag (blocked)" \
    "[Environment]::SetEnvironmentVariable('LEFTHOOK_EXCLUDE','security'); git commit -m x" 2
  pwsh_case "Add-Content tag exclusion into lefthook-local.yml (blocked)" \
    "Add-Content lefthook-local.yml \"pre-commit:\`n  exclude_tags:\`n    - security\"" 2
  pwsh_case "\$env:LEFTHOOK_EXCLUDE names a scan (blocked)" "\$env:LEFTHOOK_EXCLUDE = '$PC'; git commit -m x" 2
  pwsh_case "\$env:LEFTHOOK_EXCLUDE from a variable (blocked)" '$env:LEFTHOOK_EXCLUDE = $x; git commit -m x' 2
  pwsh_case "Add-Content skip into lefthook-local.yml (blocked)" "Add-Content lefthook-local.yml \"    - name: $PP\`n      skip: true\"" 2
  pwsh_case "\$env:LEFTHOOK_EXCLUDE names another job (allowed)" "\$env:LEFTHOOK_EXCLUDE = 'lint'; lefthook run pre-commit" 0
  pwsh_case "unrelated Add-Content into lefthook-local.yml (allowed)" "Add-Content lefthook-local.yml '    - name: lint'" 0
}

SKIP=$'pre-commit:\n  jobs:\n    - name: '"$PC"$'\n      skip: true\n'
OTHER=$'pre-commit:\n  jobs:\n    - name: bash-format-remote-lint\n      skip: true\n'
mkdir -p "$TEST_TMPDIR/repo/.config"
LOCAL="$TEST_TMPDIR/repo/lefthook-local.yml"

payload_case "Write a scan skip to lefthook-local.yml (blocked)" "$(write_json "$LOCAL" "$SKIP")" 2
payload_case "Write a scan skip to .config/lefthook-local.yaml (blocked)" \
  "$(write_json "$TEST_TMPDIR/repo/.config/lefthook-local.yaml" "${SKIP//$PC/$PP}")" 2
payload_case "Write a scan override to .lefthook-local.toml (blocked)" \
  "$(write_json "$TEST_TMPDIR/repo/.lefthook-local.toml" "[[pre-push.jobs]]
name = \"$PP\"
run = \"true\"")" 2
payload_case "Edit adds a scan skip to lefthook-local.yml (blocked)" "$(edit_json "$LOCAL" "    - name: $PC
      skip: true")" 2
for exclusion in 'exclude_tags: [security]' 'exclude_tags: security' $'exclude_tags:\n  - lint\n  - gitleaks'; do
  payload_case "Write ${exclusion//$'\n'/ } to lefthook-local.yml (blocked)" \
    "$(write_json "$LOCAL" $'pre-commit:\n  '"${exclusion//$'\n'/$'\n'  }"$'\n')" 2
done
payload_case "Edit adds exclude_tags with a scan tag (blocked)" "$(edit_json "$LOCAL" "  exclude_tags: [lint, content-scan]")" 2
payload_case "Write exclude_tags = [\"security\"] to .lefthook-local.toml (blocked)" \
  "$(write_json "$TEST_TMPDIR/repo/.lefthook-local.toml" $'[pre-push]\nexclude_tags = [\n  "security",\n]\n')" 2
payload_case "Write exclude_tags without a scan tag (allowed)" \
  "$(write_json "$LOCAL" $'# security stays on\npre-commit:\n  exclude_tags: [lint]\n')" 0
payload_case "Write exclude_tags with a scan tag to another file (allowed)" \
  "$(write_json "$TEST_TMPDIR/repo/lefthook.yml" $'pre-commit:\n  exclude_tags: [security]\n')" 0
payload_case "Write an unrelated skip to lefthook-local.yml (allowed)" "$(write_json "$LOCAL" "$OTHER")" 0
payload_case "Edit an unrelated lefthook-local.yml (allowed)" "$(edit_json "$LOCAL" "      skip: true")" 0
payload_case "Write a scan name to another file (allowed)" "$(write_json "$TEST_TMPDIR/repo/notes.md" "$SKIP")" 0
payload_case "Write a scan name to lefthook-local.yml.bak (allowed)" "$(write_json "$LOCAL.bak" "$SKIP")" 0

printf '%s' "$SKIP" >"$LOCAL"
payload_case "Edit near an existing scan entry (blocked)" \
  "$(MSYS_NO_PATHCONV=1 jq -n --arg fp "$LOCAL" '{tool_name:"Edit",tool_input:{file_path:$fp,old_string:"      skip: true",new_string:"      skip: true\n      run: \"true\""}}')" 2
payload_case "Edit removes the scan entry (allowed)" \
  "$(MSYS_NO_PATHCONV=1 jq -n --arg fp "$LOCAL" --arg o "    - name: $PC
      skip: true" '{tool_name:"Edit",tool_input:{file_path:$fp,old_string:$o,new_string:""}}')" 0
payload_case "NotebookEdit is out of scope (allowed)" "$(notebook_json "$LOCAL" "$SKIP")" 0

expect "block-no-verify disabled skips the Bash check (allowed)" 0 --hook "$BNV" \
  --command "LEFTHOOK_EXCLUDE=$PC git commit -m x" -- CLAUDE_PLUGIN_OPTION_BLOCK_NO_VERIFY_ENABLED=false
expect "block-no-verify disabled skips the Write check (allowed)" 0 --hook "$LCS" \
  --payload "$(write_json "$LOCAL" "$SKIP")" -- CLAUDE_PLUGIN_OPTION_BLOCK_NO_VERIFY_ENABLED=false

if standards="$(bash "$REPO_ROOT/lib/org-standards.sh" dir --root "$REPO_ROOT")"; then
  assert_eq "the lists name the scan jobs and tags of the standards slices" \
    "$(slice_scan_names "$standards/components/lefthook")" "$(guarded_scan_names)"
elif [[ -n "${CI:-}${STANDARDS_DIR:-}" ]]; then
  bad "the standards slices could not be read, and CI or STANDARDS_DIR says they must be"
else
  echo "skip: the standards slices could not be read, so the job and tag lists were not compared"
fi

report
