#!/usr/bin/env bash

# test-scope: plugins/guardrails/hooks/block-no-verify.sh plugins/guardrails/hooks/block-no-verify-install.sh plugins/guardrails/hooks/lefthook-content-skip.sh docs/conventions/source-control.yaml
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)" || exit 2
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
const withoutBlockScalars = (yaml) => yaml.replace(/^( *)[a-z_]+: [|>]-?\n(?:(?:\1 +.*)?\n)*/gm, "");
const isScan = (job) => (job.tags ?? []).includes("security");
const withParents = (jobs, parents = []) =>
  jobs.flatMap((job) => [{ job, parents }, ...withParents(job.group?.jobs ?? [], [...parents, job])]);

const names = new Set();
const tags = new Set();
for (const slice of readdirSync(sliceDir).filter((file) => file.endsWith(".yaml"))) {
  const hooks = Object.values(parse(withoutBlockScalars(readFileSync(join(sliceDir, slice), "utf8"))));
  for (const { job, parents } of hooks.flatMap((hook) => withParents(hook.jobs ?? []))) {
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
  bash_case "LEFTHOOK_EXCLUDE names the pre-push scan in a list (blocked)" "LEFTHOOK_EXCLUDE=style,$PP git push" 2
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
  bash_case "LEFTHOOK_EXCLUDE names a tag in a list (blocked)" 'export LEFTHOOK_EXCLUDE="style, security"; git commit -m x' 2
  bash_case "LEFTHOOK_EXCLUDE tag in quotes (blocked)" "LEFTHOOK_EXCLUDE=style,'security' git commit -m x" 2
  bash_case "LEFTHOOK_EXCLUDE tag after a job name with a space (blocked)" 'LEFTHOOK_EXCLUDE="my style,security" git commit -m x' 2
  bash_case "LEFTHOOK_EXCLUDE tag after an escaped space (blocked)" 'LEFTHOOK_EXCLUDE=my\ style,security git commit -m x' 2
  bash_case "LEFTHOOK_EXCLUDE tag inside bash -c (blocked)" "bash -c \"LEFTHOOK_EXCLUDE='my style,security' git commit -m x\"" 2
  bash_case "LEFTHOOK_EXCLUDE tag with escaped quotes in bash -c (blocked)" 'bash -c "LEFTHOOK_EXCLUDE=\"my style,security\" git push"' 2
  bash_case "LEFTHOOK_EXCLUDE tag at the start of bash -c (blocked)" "bash -c 'LEFTHOOK_EXCLUDE=style,security git push'" 2
  bash_case "env with the whole assignment in quotes (blocked)" "env 'LEFTHOOK_EXCLUDE=my style,security' git commit -m x" 2
  bash_case "LEFTHOOK_EXCLUDE tag in an ANSI-C string (blocked)" "LEFTHOOK_EXCLUDE=\$'security' git commit -m x" 2
  bash_case "LEFTHOOK_EXCLUDE tag after a line continuation (blocked)" $'LEFTHOOK_EXCLUDE=style,\\\nsecurity git commit -m x' 2
  bash_case "second LEFTHOOK_EXCLUDE names a tag (blocked)" "LEFTHOOK_EXCLUDE=style git add . && LEFTHOOK_EXCLUDE=security git commit -m x" 2
  bash_case "python sets os.environ to a tag (blocked)" \
    "python3 -c \"import os; os.environ['LEFTHOOK_EXCLUDE']='security'; os.system('git commit -m x')\"" 2
  bash_case "python passes a tag in an env dict (blocked)" \
    "python3 -c \"import subprocess; subprocess.run(['git','push'], env={'LEFTHOOK_EXCLUDE': 'my style,security'})\"" 2
  bash_case "cmd sets a list with a space (blocked)" 'cmd /c "set LEFTHOOK_EXCLUDE=my style,security&& git push"' 2
  bash_case "heredoc tag exclusion into lefthook-local.yml (blocked)" \
    "cat >>lefthook-local.yml <<'EOF'
pre-commit:
  exclude_tags:
    - style # slow
    # and the scans
    - security
EOF" 2
  bash_case "printf tag exclusion with escaped newlines (blocked)" \
    "printf 'pre-commit:\\n  exclude_tags:\\n    - security\\n' >lefthook-local.yml" 2
  bash_case "yq adds a tag exclusion to lefthook-local.yml (blocked)" \
    "yq -i '.pre-push.exclude_tags += [\"security\"]' lefthook-local.yml" 2
  bash_case "yq updates exclude_tags with |= (blocked)" \
    "yq -i '.pre-commit.exclude_tags |= [\"security\"]' lefthook-local.yml" 2
  bash_case "yq appends to exclude_tags with |= . + (blocked)" \
    "yq -i '.pre-commit.exclude_tags |= . + [\"style\", \"security\"]' lefthook-local.yml" 2
  bash_case "yq sets a bracketed exclude_tags key (blocked)" \
    "yq -i '.[\"pre-commit\"][\"exclude_tags\"] = [\"security\"]' lefthook-local.yml" 2
  bash_case "python sets a bracketed exclude_tags key (blocked)" \
    "python3 -c \"import yaml; p='lefthook-local.yml'; d=yaml.safe_load(open(p)); d['pre-commit']['exclude_tags']=['security']; yaml.dump(d, open(p,'w'))\"" 2
  bash_case "python appends to exclude_tags (blocked)" \
    "python3 -c \"import yaml; p='lefthook-local.yml'; d=yaml.safe_load(open(p)); d['pre-commit']['exclude_tags'].append('security'); yaml.dump(d, open(p,'w'))\"" 2
  bash_case "sed appends a tag under exclude_tags (blocked)" \
    "sed -i.bak '/exclude_tags:/a\\    - security' lefthook-local.yml" 2
  bash_case "printf list with a spaced tag before the scan tag (blocked)" \
    "printf '%s\n' 'pre-commit:' '  exclude_tags:' '    - my style' '    - security' >lefthook-local.yml" 2

  bash_case "heredoc hook-level skip into lefthook-local.yml (blocked)" \
    $'cat >lefthook-local.yml <<EOF\npre-commit:\n  skip: true\nEOF' 2
  bash_case "printf hook-level skip into lefthook-local.yml (blocked)" "printf 'pre-push:\\n  skip: true\\n' >lefthook-local.yml" 2
  bash_case "yq sets a hook-level skip (blocked)" "yq -i '.pre-commit.skip = true' lefthook-local.yml" 2
  bash_case "yq sets two hook-level skips (blocked)" "yq -i '.pre-commit.skip = false | .pre-push.skip = true' lefthook-local.yml" 2
  bash_case "yq sets a bracketed hook-level skip (blocked)" "yq -i '.[\"pre-push\"][\"skip\"] = true' lefthook-local.yml" 2

  bash_case "yq removes a hook-level skip (allowed)" "yq -i 'del(.pre-commit.skip)' lefthook-local.yml" 0
  bash_case "yq reads a hook-level skip (allowed)" "yq '.pre-commit.skip == true' lefthook-local.yml" 0
  bash_case "normal lefthook run (allowed)" "lefthook run pre-commit" 0
  bash_case "lefthook install (allowed)" "lefthook install" 0
  bash_case "LEFTHOOK_EXCLUDE names another job (allowed)" "LEFTHOOK_EXCLUDE=bash-format-remote-lint git commit -m x" 0
  bash_case "LEFTHOOK_EXCLUDE names a job inside a scan's group (allowed)" "LEFTHOOK_EXCLUDE=standards-lint-js git commit -m x" 0
  bash_case "LEFTHOOK_EXCLUDE names a scan's group before another job (blocked)" "LEFTHOOK_EXCLUDE=standards-lint,standards-typos git commit -m x" 2
  bash_case "unrelated lefthook-local.yml skip (allowed)" \
    "printf '%s\n' 'pre-commit:' '  jobs:' '    - name: bash-format-remote-lint' '      skip: true' >lefthook-local.yml" 0
  bash_case "read lefthook-local.yml (allowed)" "cat lefthook-local.yml" 0
  bash_case "scan name with no skip vector (allowed)" "grep -n $PC plugins/guardrails/git-hooks/lefthook-remote.yml" 0

  bash_case "commit message contains security (allowed)" "git commit -m 'fix: security of the guardrails hook'" 0
  bash_case "commit message contains LEFTHOOK_EXCLUDE and security (allowed)" \
    "git commit -m 'docs: LEFTHOOK_EXCLUDE, security and guardrails'" 0
  bash_case "LEFTHOOK_EXCLUDE=python with security in the message (allowed)" "LEFTHOOK_EXCLUDE=python git commit -m 'style,security'" 0
  bash_case "LEFTHOOK_EXCLUDE tag that only starts like a scan tag (allowed)" "LEFTHOOK_EXCLUDE=security-notes git commit -m x" 0
  bash_case "LEFTHOOK_EXCLUDE job name that holds a scan tag as a word (allowed)" "LEFTHOOK_EXCLUDE='security notes' git commit -m x" 0
  bash_case "bash -c with another job and security in the message (allowed)" \
    "bash -c 'LEFTHOOK_EXCLUDE=python git commit -m \"style,security\"'" 0
  bash_case "python compares LEFTHOOK_EXCLUDE with a tag (allowed)" \
    "python3 -c \"import os; print(os.environ.get('LEFTHOOK_EXCLUDE') == 'security')\"" 0
  bash_case "printf job tag after exclude_tags in lefthook-local.yml (allowed)" \
    "printf '%s\n' 'pre-commit:' '  exclude_tags:' '    - style' '  jobs:' '    - name: mine' '      tags:' '        - security' >lefthook-local.yml" 0
  bash_case "job tag in lefthook-local.yml outside exclude_tags (allowed)" \
    "cat >lefthook-local.yml <<'EOF'
pre-commit:
  exclude_tags:
    - style
  jobs:
    - name: mine
      tags:
        - security
EOF" 0

  pwsh_case "\$env:LEFTHOOK_EXCLUDE names a tag (blocked)" "\$env:LEFTHOOK_EXCLUDE = 'style,security'; git commit -m x" 2
  pwsh_case "\${env:LEFTHOOK_EXCLUDE} names a tag after a spaced name (blocked)" "\${env:LEFTHOOK_EXCLUDE} = 'my style,security'; git commit -m x" 2
  pwsh_case "Set-Item env:LEFTHOOK_EXCLUDE names a tag (blocked)" "Set-Item -Path env:LEFTHOOK_EXCLUDE -Value security; git commit -m x" 2
  pwsh_case "Set-Item -Value first names a tag (blocked)" "Set-Item -Value security -Path env:LEFTHOOK_EXCLUDE; git commit -m x" 2
  pwsh_case "SetEnvironmentVariable names a tag (blocked)" \
    "[Environment]::SetEnvironmentVariable('LEFTHOOK_EXCLUDE','security'); git commit -m x" 2
  pwsh_case "Add-Content tag exclusion into lefthook-local.yml (blocked)" \
    "Add-Content lefthook-local.yml \"pre-commit:\`n  exclude_tags:\`n    - security\"" 2
  pwsh_case "\$env:LEFTHOOK_EXCLUDE names a scan (blocked)" "\$env:LEFTHOOK_EXCLUDE = '$PC'; git commit -m x" 2
  pwsh_case "\$env:LEFTHOOK_EXCLUDE from a variable (blocked)" '$env:LEFTHOOK_EXCLUDE = $x; git commit -m x' 2
  pwsh_case "Add-Content skip into lefthook-local.yml (blocked)" "Add-Content lefthook-local.yml \"    - name: $PP\`n      skip: true\"" 2
  pwsh_case "\$env:LEFTHOOK_EXCLUDE names another job (allowed)" "\$env:LEFTHOOK_EXCLUDE = 'style'; lefthook run pre-commit" 0
  pwsh_case "unrelated Add-Content into lefthook-local.yml (allowed)" "Add-Content lefthook-local.yml '    - name: style'" 0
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
for exclusion in 'exclude_tags: [security]' 'exclude_tags: security' $'exclude_tags:\n  - style\n  - security' \
  $'exclude_tags:\n  - my style # slow\n\n  - security' 'exclude_tags: [my style, security]' \
  'exclude_tags: &t [security]' $'exclude_tags: !!seq\n  - style\n  - &s security'; do
  payload_case "Write ${exclusion//$'\n'/ } to lefthook-local.yml (blocked)" \
    "$(write_json "$LOCAL" $'pre-commit:\n  '"${exclusion//$'\n'/$'\n'  }"$'\n')" 2
done
payload_case "Edit adds exclude_tags with a scan tag (blocked)" "$(edit_json "$LOCAL" "  exclude_tags: [style, security]")" 2
payload_case "Write exclude_tags = [\"security\"] to .lefthook-local.toml (blocked)" \
  "$(write_json "$TEST_TMPDIR/repo/.lefthook-local.toml" $'[pre-push]\nexclude_tags = [\n  "security",\n]\n')" 2
payload_case "Write skips a job inside a scan's group (allowed)" \
  "$(write_json "$LOCAL" $'pre-commit:\n  jobs:\n    - name: standards-lint-js\n      skip: true\n')" 0
payload_case "Write skips a scan's group (blocked)" \
  "$(write_json "$LOCAL" $'pre-commit:\n  jobs:\n    - name: standards-lint\n      skip: true\n')" 2
payload_case "Write exclude_tags without a scan tag (allowed)" \
  "$(write_json "$LOCAL" $'# security stays on\npre-commit:\n  exclude_tags: [style]\n')" 0
payload_case "Write a commented-out scan tag (allowed)" \
  "$(write_json "$LOCAL" $'pre-commit:\n  exclude_tags:\n    - style\n    # - security\n    - docs\n')" 0
payload_case "Write exclude_tags with a scan tag to another file (allowed)" \
  "$(write_json "$TEST_TMPDIR/repo/lefthook.yml" $'pre-commit:\n  exclude_tags: [security]\n')" 0
payload_case "Write an unrelated skip to lefthook-local.yml (allowed)" "$(write_json "$LOCAL" "$OTHER")" 0
payload_case "Edit an unrelated lefthook-local.yml (allowed)" "$(edit_json "$LOCAL" "      skip: true")" 0
payload_case "Write a scan name to another file (allowed)" "$(write_json "$TEST_TMPDIR/repo/notes.md" "$SKIP")" 0
payload_case "Write a scan name to lefthook-local.yml.bak (allowed)" "$(write_json "$LOCAL.bak" "$SKIP")" 0

replace_case() {
  local name="$1" on_disk="$2" old="$3" new="$4" want="$5"
  printf '%s' "$on_disk" >"$LOCAL"
  payload_case "$name" "$(MSYS_NO_PATHCONV=1 jq -n --arg fp "$LOCAL" --arg o "$old" --arg n "$new" --argjson all "${6:-false}" \
    '{tool_name:"Edit",tool_input:{file_path:$fp,old_string:$o,new_string:$n,replace_all:$all}}')" "$want"
}
SKIP_ENTRY=$'    - name: '"$PC"$'\n      skip: true\n'
TAGGED=$'pre-commit:\n  exclude_tags:\n    - style\n    - security\n'
UNTAGGED=$'pre-commit:\n  exclude_tags:\n    - style\n'

replace_case "Edit near an existing scan entry (blocked)" "$SKIP" '      skip: true' $'      skip: true\n      run: "true"' 2
replace_case "Edit removes the scan entry (allowed)" "$SKIP" "$SKIP_ENTRY" "" 0
replace_case "Edit removes the scan entry from a file with CRLF line ends (allowed)" "${SKIP//$'\n'/$'\r\n'}" "$SKIP_ENTRY" "" 0
replace_case "Edit removes one of two scan entries (blocked)" "$SKIP${SKIP_ENTRY//$PC/$PP}" "$SKIP_ENTRY" "" 2
replace_case "Edit renames the scan in every place with replace_all (allowed)" "$SKIP$SKIP_ENTRY" "$PC" "style & format" 0 true
replace_case "Edit removes only the scan tag line (allowed)" "$TAGGED" $'    - security\n' "" 0
replace_case "Edit keeps the other tag and removes the scan tag (allowed)" "$TAGGED" $'    - style\n    - security\n' $'    - style\n' 0
replace_case "Edit removes the scan tag from an inline list (allowed)" $'pre-commit:\n  exclude_tags: [style, security]\n' ', security' "" 0
replace_case "Edit adds a scan tag under an existing list (blocked)" "$UNTAGGED" $'    - style\n' $'    - style\n    - security\n' 2
replace_case "Edit adds a tag that is no scan tag (allowed)" "$UNTAGGED" $'    - style\n' $'    - style\n    - docs\n' 0
replace_case "Edit adds a scan tag to a job of its own (allowed)" "$OTHER" 'skip: true' $'tags:\n        - security' 0
replace_case "Edit adds a hook-level skip (blocked)" $'pre-commit:\n  parallel: true\n' '  parallel: true' $'  parallel: true\n  skip: true' 2
replace_case "Edit removes a hook-level skip (allowed)" $'pre-commit:\n  skip: true\n  parallel: true\n' $'  skip: true\n' "" 0
replace_case "Edit whose old_string is not in the file (blocked)" "$OTHER" 'no such text' "$SKIP_ENTRY" 2
replace_case "Edit whose old_string is not in a file that skips a scan (blocked)" "$SKIP" 'no such text' "" 2

for config in $'pre-commit:\n  skip: true\n' $'pre-push: # slow\n\n  # comment\n  parallel: true\n  skip:\n    - merge\n' \
  $'pre-commit:\n  skip: [merge, rebase]\n' $'pre-commit:\n  only: false\n' $'pre-commit:\n  only:\n    - ref: none\n' \
  $'pre-commit: {only: true, skip: true}\n' $'pre-commit: &a\n  skip: true\n' $'pre-push : !!map {skip: true}\n' $'pre-commit:\n    jobs:\n    - name: style\n      run: style\n    skip: true\n'; do
  payload_case "Write ${config//$'\n'/ } (blocked)" "$(write_json "$LOCAL" "$config")" 2
done
for config in $'pre-commit:\n  skip: false\n  only: true\n' $'commit-msg:\n  skip: true\npre-commit:\n  parallel: true\n' \
  $'pre-commit:\n  # skip: true\n  parallel: true\ncommit-msg:\n  skip: true\n' $'pre-commit: {jobs: [{name: style, skip: true}]}\n'; do
  payload_case "Write ${config//$'\n'/ } (allowed)" "$(write_json "$LOCAL" "$config")" 0
done
LOCAL_JSON="$TEST_TMPDIR/repo/lefthook-local.json"
payload_case "Write a hook-level skip to lefthook-local.json (blocked)" \
  "$(write_json "$LOCAL_JSON" '{"pre-commit": {"jobs": [{"name": "style", "tags": ["a"]}], "skip": true}}')" 2
payload_case "Write a job skip to lefthook-local.json (allowed)" \
  "$(write_json "$LOCAL_JSON" '{"pre-commit": {"parallel": true, "jobs": [{"name": "style", "skip": true}]}}')" 0
LOCAL_TOML="$TEST_TMPDIR/repo/lefthook-local.toml"
payload_case "Write a hook-level skip to lefthook-local.toml (blocked)" \
  "$(write_json "$LOCAL_TOML" $'[pre-commit]\nexclude_tags = ["style"]\nskip = true\n')" 2
payload_case "Write a job skip to lefthook-local.toml (allowed)" \
  "$(write_json "$LOCAL_TOML" $'[pre-commit]\nparallel = true\n\n[[pre-commit.jobs]]\nname = "style"\nskip = true\n')" 0
printf '%s' "$SKIP" >"$LOCAL"
payload_case "NotebookEdit is out of scope (allowed)" "$(notebook_json "$LOCAL" "$SKIP")" 0

expect "block-no-verify disabled skips the Bash check (allowed)" 0 --hook "$BNV" \
  --command "LEFTHOOK_EXCLUDE=$PC git commit -m x" -- CLAUDE_PLUGIN_OPTION_BLOCK_NO_VERIFY_ENABLED=false
expect "block-no-verify disabled skips the Write check (allowed)" 0 --hook "$LCS" \
  --payload "$(write_json "$LOCAL" "$SKIP")" -- CLAUDE_PLUGIN_OPTION_BLOCK_NO_VERIFY_ENABLED=false

if standards="$(bash "$REPO_ROOT/lib/org-standards.sh" dir --root "$REPO_ROOT")"; then
  slices="$standards/components/lefthook"
  guarded="$(guarded_scan_names)"
  if ! wanted="$(slice_scan_names "$slices" 2>&1)"; then
    bad "the scan jobs and tags in $slices/*.yaml could not be read: $(grep -m 1 Error <<<"$wanted"). Fix: if standards moved or reshaped the slices, change slice_scan_names in this suite to read them. Not a fix: skipping this comparison"
  elif [[ "$wanted" == "$guarded" ]]; then
    ok "the lists name the scan jobs and tags of the standards slices"
  else
    bad "the scan jobs and tags in $slices/*.yaml are not the ones in plugins/guardrails/hooks/lefthook-content-skip.sh, so a skip by a missing name passes the guard. Fix: change LEFTHOOK_CONTENT_JOBS and LEFTHOOK_CONTENT_TAGS there to match standards. Not a fix: loosening this comparison
standards, jobs then tags:
$wanted
guard, jobs then tags:
$guarded"
  fi
elif [[ -n "${CI:-}${STANDARDS_DIR:-}" ]]; then
  bad "the standards slices could not be read, and CI or STANDARDS_DIR says they must be"
else
  echo "skip: the standards slices could not be read, so the job and tag lists were not compared"
fi

report
