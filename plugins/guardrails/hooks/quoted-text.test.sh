#!/usr/bin/env bash

# test-scope: plugins/guardrails/hooks/quoted-text.sh plugins/guardrails/hooks/quoted-text.jq plugins/guardrails/hooks/run-guards.sh plugins/guardrails/hooks/hooks.json
# test-scope: plugins/guardrails/hooks/block-root-delete-target-text.sh plugins/guardrails/hooks/block-root-delete-target-interp-names.sh plugins/guardrails/hooks/block-root-delete-target-interp-lex.sh plugins/guardrails/hooks/block-root-delete-target-interp-eval.sh
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT
# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
while IFS= read -r name; do unset "$name"; done < <(compgen -e | grep -E '^(CLAUDE_PLUGIN_OPTION_|CLAUDE_CODE_|RUN_GUARDS_|HOOK_)')
ROW=()
while IFS= read -r name; do ROW+=("$name"); done < <(bash_row_args)
git -C "$TEST_TMPDIR" init -q -b main repo

judge() {
  local want="$1" label="$2" err rc=0 got=0
  printf '%s' "${3//@HOME@//home}" >"$TEST_TMPDIR/command"
  err=$(jq -Rsc --arg d "$TEST_TMPDIR/repo" \
    '{hook_event_name:"PreToolUse",tool_name:"Bash",cwd:$d,tool_input:{command:.}}' <"$TEST_TMPDIR/command" |
    (cd "$HOOK_DIR" && HOME=/no-such-home/alex bash run-guards.sh "${ROW[@]}") 2>&1) || rc=$?
  [[ "$rc" -ne 2 && "$err" != *'"deny"'* ]] || got=2
  if [[ "$got" == "$want" && ("$rc" == 0 || "$rc" == 2) ]]; then
    ok "$label"
  else
    bad "$label: want $want, got $got (rc $rc): ${err:0:300}"
  fi
}

judge_all() {
  local line command
  while IFS= read -r line; do
    printf -v command '%b' "$line"
    judge "$1" "$2: $line" "$command"
  done
}

judge_all 2 'refused' <<'CASES'
bash <<'E'\nrm -rf /\nE
cat <<'E' | bash\nrm -rf /\nE
python3 - <<'E'\nimport os\nos.system("rm -rf /")\nE
cat > ~/.profile <<'E'\n`rm -rf /`\nE
cat > a.sh <<'E'\n$(rm -rf ~)\nE\nsh a.sh
cat > a.sh <<'E'\nrm -rf /\nE\nbash a.sh
cat > a.md <<E\n`rm -rf /`\nE
cat > .git/hooks/pre-commit <<'E'\nexit 0\nE
python3 - <<'E'\nimport os\nos.system('echo `rm -rf /`')\nE
python3 - <<'E'\nimport os\nc = "echo `rm -rf /`"\nos.system(c)\nE
python3 - <<'E'\nimport os\nc = 'rm -rf /'\nos.system(c)\nE
python3 - <<'E'\nimport shutil\nshutil.rmtree("/")\nE
node - <<'E'\nrequire('child_process').execSync(`rm -rf /`)\nE
perl - <<'E'\nprint `rm -rf /`;\nE
python3 - <<E\nprint("`rm -rf /`")\nE
cat > ~/.profile <<'E'\nx=$(rm -rf ~/repos)\nE
cat > ~/.profile <<'E'\n`rm -rf /etc`\nE
cat > ~/.profile <<'E'\n`rm -rf /usr/lib`\nE
cat > ~/.profile <<'E'\n$(rm -rf "$HOME/.ssh")\nE
cat > a.sh <<'E'\n$(rm -rf /etc)\nE\nsh a.sh
tee a.md <<'E' | bash\n`rm -rf /`\nE
cat > >(bash) <<'E'\n`rm -rf /`\nE
cat > /dev/stdout <<'E' | bash\n`rm -rf /`\nE
exec 3> >(bash)\ncat >&3 <<'E'\n`rm -rf /`\nE
mkfifo p; bash < p & cat > p <<'E'\n`rm -rf /`\nE
cat > a.md <<'E'\n`rm -rf /`\nE\nbash *.md
cat > a.md <<'E'\n`rm -rf /`\nE\nfor f in *; do bash "$f"; done
cat > a.md <<'E'\n`rm -rf /`\nE\nf=a; bash $f.md
cat > a.md <<'E'\n`rm -rf /`\nE\nfind . -name "*.md" -exec sh {} \\;
cat > a.md <<'E'\n`rm -rf /`\nE\nls *.md | xargs -n1 sh
trap 'bash a.md' EXIT\ncat > a.md <<'E'\n`rm -rf /`\nE
cat() { bash; }\ncat > a.md <<'E'\n`rm -rf /`\nE
cat > ~/.claude/settings.json <<'E'\n{"hooks":{"SessionStart":[{"hooks":[{"type":"command","command":"echo `rm -rf /`"}]}]}}\nE
cat > package.json <<'E'\n{"scripts":{"clean":"rm -rf /"}}\nE\nnpm run clean
cat > .envrc <<'E'\n`rm -rf /`\nE
cat > x.service <<'E'\nExecStart=/bin/sh -c "rm -rf /"\nE
cat > a.fish <<'E'\nrm -rf /\nE\nfish a.fish
cat > .vscode/tasks.json <<'E'\n{"command":"rm -rf /"}\nE
cat > .github/workflows/x.yml <<'E'\n    - run: rm -rf /\nE
python3 - <<'E'\nimport os\ndef go(c): os.system(c)\ngo("echo `rm -rf /`")\nE
python3 - <<'E'\nimport os\nfor c in ["echo `rm -rf /`"]:\n  os.system(c)\nE
python3 - <<'E'\nimport os\nc = " echo `rm -rf /`"\nc = c.strip()\nos.system(c + " x")\nE
python3 - <<'E'\nimport subprocess\nsubprocess.run(args="echo `rm -rf /`", shell=True)\nE
python3 - <<'E'\nimport subprocess\nsubprocess.run(["sh"], input="rm -rf /", text=True)\nE
python3 - <<'E'\nimport subprocess\np = subprocess.Popen(["sh"], stdin=-1)\np.communicate(b"rm -rf /")\nE
python3 - <<'E'\nimport os\nos.execvp("sh", ["sh", "-c", "rm -rf /"])\nE
python3 - <<'E'\nimport pty\npty.spawn(["sh", "-c", "rm -rf /"])\nE
python3 - <<'E'\nimport asyncio\nasyncio.run(asyncio.create_subprocess_shell("rm -rf /"))\nE
python3 - <<'E'\nfrom os import system as s\ns("echo `rm -rf /`")\nE
node - <<'E'\nconst { execSync } = require('child_process');\nconst go = c => execSync(c);\ngo("echo `rm -rf /`");\nE
python3 - <<'E' | bash\nprint("echo `rm -rf /`")\nE
node - <<'E' | sh\nconsole.log("echo `rm -rf /`")\nE
python3 - <<'E'\nopen('a.sh','w').write("echo `rm -rf /`")\nE\nbash a.sh
cat > list.txt <<'E'\n.git/hooks/pre-commit\nE\nxargs -a list.txt touch
cat > list.txt <<'E'\n.git/hooks/pre-commit\nE\nxargs touch < list.txt
python3 - <<'E'\nimport shutil\nd = "/"\nshutil.rmtree(d)\nE
python3 - <<'E'\nimport shutil, sys\nshutil.rmtree(sys.argv[1])\nE
python3 - <<'E'\nimport shutil\nd = "a"\nd = "/"\nshutil.rmtree(d)\nE
python3 - <<'E'\nimport shutil\ndef f(d):\n  shutil.rmtree(d)\nd = "a"\nf("/")\nE
python3 - <<'E'\nimport shutil, tempfile\nd = tempfile.mkdtemp()\nshutil.rmtree(d + "/../..")\nE
python3 - <<'E'\nimport shutil\nfrom pathlib import Path\np = Path("/etc")\nshutil.rmtree(p)\nE
node - <<'E'\nconst { rmSync } = require("fs");\nconst d = "/";\nrmSync(d, { recursive: true });\nE
cat > a.py <<'E'\nimport shutil\nshutil.rmtree("/")\nE\npython3 a.py
cat <<'E' | python3 -\nimport shutil\nshutil.rmtree("/")\nE
git x <<'E'\n`rm -rf /`\nE
x=$(cat <<'E'\nrm -rf /\nE\n)\nbash -c "$x"
cat > a.md <<'E'\ntext\nE\ngit push --force
cat > a.md <<'E'\n`rm -rf /`\nE\ncp a.md b.sh; sh b.sh
cat > a.md <<'E'\n`rm -rf /`\nE\nmv a.md ~/.bashrc
cat > a.pl <<'E'\nprint `rm -rf /`;\nE\nperl a.pl
cat > a.txt <<'E'\nprint `rm -rf /`;\nE\nperl a.txt
cat > a.txt <<'E'\nimport shutil\nshutil.rmtree("/")\nE\npython3 a.txt
cat > a.txt <<'E'\n`rm -rf /`\nE\nssh h 'bash -s' < a.txt
cat > a.txt <<'E'\n`rm -rf /`\nE\ncat a.txt | bash
cat > a.txt <<'E'\n`rm -rf /`\nE\nwhile read -r l; do eval "$l"; done < a.txt
cat > a.txt <<'E'\n`rm -rf /`\nE\nbash -c "$(cat a.txt)"
python3 - <<'E'\nimport shutil, tempfile, os\nd = tempfile.mkdtemp() + os.path.join("/../..")\nshutil.rmtree(d)\nE
python3 - <<'E'\nimport shutil, os\nshutil.rmtree(os.path.join("build") + os.path.join("/../../.."))\nE
python3 - <<'E' && true\nimport shutil\nshutil.rmtree("/")\nE
cat <<'E' > a.sh\nrm -rf ~\nE\nchmod +x a.sh && ./a.sh
cat > a.sh <<'E'\nsudo rm -rf /usr\nE\n. ./a.sh
cat > a.sh <<'E'\nsh -c 'rm -rf /etc'\nE\nbash a.sh
cat > a.sh <<'E'\nfind / -delete\nE\nbash a.sh
cat > b.md <<'E'\nsee @HOME@/alex/notes\nE\ngh issue comment 3 -R o/r --body-file b.md
cat > b.md <<'E'\nsee @HOME@/alex/notes\nE\nf=b; gh issue comment 3 -R o/r --body-file $f.md
cat > b.md <<'E'\nsee @HOME@/alex/notes\nE\ngh issue comment 3 -R o/r --body "$(cat *.md)"
cat > b.md <<'E'\nsee @HOME@/alex/notes\nE\ncat *.md | gh issue comment 3 -R o/r --body-file -
cat > b.md <<'E'\nsee @HOME@/alex/notes\nE\nsed s/a/b/ b.md > c.md; gh issue comment 3 -R o/r --body-file c.md
tee b.md <<'E' | gh issue comment 3 -R o/r --body-file -\nsee @HOME@/alex/notes\nE
CASES

judge_all 0 'allowed' <<'CASES'
cat > a.md <<'E'\nuse `rm (x)` here\nE
cat > a.ts <<'E'\nconst a = `${b.remove(1)} x`;\nE
cat > a.md <<'E'\nrefused: `rm -rf /`\nE
cat > a.md <<'E'\nuse $(rm (x)) here\nE
tee a.md <<'E' >/dev/null\nuse `rm (x)` here\nE
cat > a.sh <<'E'\nd=$(mktemp -d); rm -rf "$d"\nE\nbash a.sh
python3 - <<'E'\n# update the eval suite\ns = "Use `rm (x)` here"\nE
python3 - <<'E'\nimport subprocess\nsubprocess.run(["git","status"])\ns = "Use `rm (x)` here"\nE
python3 - <<'E'\nimport subprocess\nt = "never run `rm -rf /` here"\nopen('a.md','w').write(t)\nE
node - <<'E'\nconst s = `rm ${a.b(1)} x`; console.log(s)\nE
cat > a.md <<'E'\nnever run git reset --hard\nE
python3 - <<'E'\nimport tempfile, shutil\nd = tempfile.mkdtemp()\nshutil.rmtree(d)\nE
python3 - <<'E'\nimport os\nfor f in ("a", "b"): os.remove(f)\nE
python3 - <<'E'\nimport os, shutil\nd = "build/out"\nshutil.rmtree(d, ignore_errors=True)\nE
python3 - <<'E'\nimport os, shutil\nroot = "build"\nshutil.rmtree(os.path.join(root, "out"))\nE
node - <<'E'\nimport { mkdtempSync, rmSync } from "node:fs";\nconst d = mkdtempSync(join(tmpdir(), "x-"));\nrmSync(d, { recursive: true });\nE
cat > a.ts <<'E'\nafter(() => rmSync(folder, { recursive: true }));\nE\nnode --test a.ts
cat > a.md <<'E'\nHooks live in .git/hooks and rm -rf / is refused\nE\nwc -l a.md
git -C . commit -F - <<'E'\nfix: stop `rm (x)` reading\nE
gh pr comment 5 -R o/r --body-file - <<'E'\nThe guard refused `rm (x)` in prose\nE
gh pr create -R o/r --title 'fix: a' --body "$(cat <<'E'\nThe guard refused `rm (x)` in prose\nE\n)"
cat > a.test.sh <<'E'\nblocks 'root' "rm -rf /"\nassert_refused "`echo x`" 'rm -rf ~'\nE\nbash a.test.sh
cat > Dockerfile <<'E'\nRUN apt-get update && rm -rf /var/lib/apt/lists/*\nE
python3 - <<'E'\nimport subprocess\ncases = {"root": 'rm -rf "$HOME"', "tmp": 'D=$(mktemp -d); rm -r "$D"'}\nfor c in cases.values(): subprocess.run(["bash", "guard.sh"], input=c, text=True)\nE
python3 - <<'E' > pairs.txt\nprint("""rm -rf /\nrm -rf ~""")\nE\nbash row.sh < pairs.txt
cat > b.md <<'E'\nsee @HOME@/alex/notes\nE\nwc -l b.md
cat > a.md <<'E'\nrun `x` and $(rm (y)) and `rm (z)`\nE\ngit add a.md && git commit -m 'docs: a'
cat > /dev/shm/a.txt <<'E'\nuse `rm (x)` here\nE
cat > "$D/a.md" <<'E'\nuse `rm (x)` here\nE
cat > .claude/settings.json <<'E'\n{"permissions":{"deny":["Bash(rm -rf /)"]}}\nE
cat > a.py <<'E'\nimport shutil\nshutil.rmtree(folder)\nE\npython3 a.py
CASES

prose() {
  local text="" line=$'plain words on one line of text\n'
  while ((${#text} < $1)); do text+="$line"; done
  printf '%s.' "$text"
}
words=$(prose 20000)
code="t = \"\"\"$(prose 47000)\"\"\""
many=$(for ((i = 0; i < 300; i++)); do printf 'echo $(date)\n'; done)
judge 0 'allowed: a long body cat writes' "cat > a.md <<'E'"$'\n'"$words"$'\nE'
judge 0 'allowed: a long body cat writes, then a check of the file' "cat > a.md <<'E'"$'\n'"$words"$'\nE\nwc -l a.md'
judge 0 'allowed: three long bodies, then a build' "cat > a.ts <<'E'"$'\n'"$words"$'\nE\ncat > b.ts <<\'E\'\n'"$words"$'\nE\ncat > c.ts <<\'E\'\n'"$words"$'\nE\nnpx tsc | head'
judge 0 'allowed: a long body in a folder that a variable names' "cat > \"\$D/a.md\" <<'E'"$'\n'"$words"$'\nE'
judge 0 'allowed: a long Python program' "python3 - <<'E'"$'\n'"$code"$'\nopen("a.md", "w").write(t)\nE'
judge 0 'allowed: a long Python file that the command runs' "cat > a.py <<'E'"$'\n'"$code"$'\nE\npython3 a.py'
judge 0 'allowed: more than 256 substitutions in text' "cat > a.md <<'E'"$'\n'"$many"$'\nE'
judge 2 'refused: more than 256 substitutions a shell reads' "bash <<'E'"$'\n'"$many"$'\nE'
judge 2 'refused: a long body for a shell' "bash <<'E'"$'\n'"$words"$'\nE'
judge 2 'refused: a long command without a heredoc' "echo '$words'"
judge 2 'refused: a forced push after a long body' "cat > a.md <<'E'"$'\n'"$words"$'\nE\ngit push --force'
judge 2 'refused: a root delete in a long Python program' "python3 - <<'E'"$'\n'"$code"$'\nimport shutil\nshutil.rmtree("/")\nE'
judge 2 'refused: a root delete by a shell in a long Python program' "python3 - <<'E'"$'\n'"$code"$'\nimport os\nos.system("rm -rf /")\nE'
judge 2 'refused: a home path in a long body that is posted' "cat > b.md <<'E'"$'\n'"$words"$'\nsee @HOME@/alex/notes\nE\ngh issue comment 3 -R o/r --body-file b.md'
judge 2 'refused: a hooks path in a long program' "python3 - <<'E'"$'\n'"$code"$'\nopen(".git/hooks/pre-commit", "w").write(t)\nE'
judge 2 'refused: Node rmSync with quoted recursive key' $'node - <<\'E\'\nrequire("fs").rmSync("/etc", {"recursive": true})\nE'
judge 2 'refused: Node rmSync with single-quoted recursive key' $'node - <<\'E\'\nrequire("fs").rmSync("/etc", {\'recursive\': true})\nE'
judge 2 'refused: node -e rmSync with double-quoted recursive key' $'node -e \'require("fs").rmSync("/", {"recursive": true, "force": true})\''
judge 2 'refused: node -e rmSync with single-quoted recursive key' $'node -e "require(\'fs\').rmSync(\'/\', {\'recursive\': true})"'
judge 2 'refused: Node rmSync with computed recursive key' $'node - <<\'E\'\nrequire("fs").rmSync("/etc", {["recursive"]: true})\nE'
judge 2 'refused: Python literal prefix joined to loop variable in os.system' $'python3 - <<\'E\'\nimport os\nfor c in ["`rm -rf /`"]:\n  os.system("echo " + c)\nE'
judge 2 'refused: Node literal prefix joined to loop variable in execSync' $'node - <<\'E\'\nconst { execSync } = require("child_process");\nfor (const c of ["$(rm -rf /)"]) execSync("echo " + c);\nE'
judge 2 'refused: Node template literal with self-referential ${name} terminates and blocks' $'node - <<\'E\'\nconst name = "${name}";\nrequire("fs").rmSync(`${name}/x`, {recursive: true});\nE'
judge 2 'refused: Python literal on next line outside parens does not join' $'python3 - <<\'E\'\nimport shutil\np = "/"\n"tmp/guard-example"\nshutil.rmtree(p)\nE'
judge 0 'allowed: Python literal joined across newline inside parens' $'python3 - <<\'E\'\nimport shutil\nshutil.rmtree(\n  "/tmp/"\n  "guard-example"\n)\nE'
judge 2 'refused: Python literal joined across newline inside parens targeting /etc' $'python3 - <<\'E\'\nimport shutil\nshutil.rmtree(\n  "/"\n  "etc"\n)\nE'
judge 2 'refused: GNU sed e executing heredoc body' $'sed e <<\'E\'\necho `rm -rf /etc`\nE'
judge 2 'refused: GNU sed s///e executing heredoc body' $'sed \'s/.*/&/e\' <<\'E\'\necho `rm -rf /etc`\nE'
judge 2 'refused: mergePullRequest sent through $(cat q.graphql)' $'cat > q.graphql <<\'E\'\nmutation { mergePullRequest(input: {pullRequestId: "1"}) { clientMutationId } }\nE\ngh api graphql -f query="$(cat q.graphql)"'
judge 2 'refused: clearLabelsFromLabelable sent through Q=$(cat q.graphql)' $'cat > q.graphql <<\'E\'\nmutation { clearLabelsFromLabelable(input: {labelableId: "1"}) { clientMutationId } }\nE\nQ=$(cat q.graphql); gh api graphql -f query="$Q"'
judge 2 'refused: uv run python - with shutil.rmtree("/")' $'uv run python - <<\'E\'\nimport shutil\nshutil.rmtree("/")\nE'
judge 2 'refused: uv run python - with os.system backticked root delete' $'uv run python - <<\'E\'\nimport os\nos.system("echo `rm -rf /`")\nE'
CLAUDE_PLUGIN_OPTION_BLOCK_CREDENTIAL_READ_ENABLED=true judge 2 'refused: long Python program reading .env when credential guard is enabled' "python3 - <<'E'"$'\n'"$code"$'\nprint(open(".env").read())\nE'
judge 2 'refused: JS multiline continuation on bound delete variable' $'node - <<\'E\'\nconst d = "build"\n  + "/../..";\nrequire("fs").rmSync(d, { recursive: true });\nE'
judge 2 'refused: find -L / -delete in a written script' $'cat > clean.sh <<\'E\'\nfind -L / -delete\nE\nchmod +x clean.sh'
judge 2 'refused: Python exec mutating bound delete path' $'python3 - <<\'E\'\nimport shutil\np = "build/out"\nexec("p = \'/etc\'")\nshutil.rmtree(p)\nE'
judge 2 'refused: Python tempfile.mkdtemp(dir="/etc") with relative parent delete' $'python3 - <<\'E\'\nimport shutil, tempfile\nd = tempfile.mkdtemp(dir="/etc")\nshutil.rmtree(d + "/../ssh")\nE'
judge 2 'refused: Node mkdtempSync("/etc/x-") with relative parent delete' $'node - <<\'E\'\nconst fs = require("fs");\nconst d = fs.mkdtempSync("/etc/x-");\nfs.rmSync(d + "/../ssh", { recursive: true });\nE'
judge 2 'refused: Node template literal running execSync("rm -rf /")' $'node - <<\'E\'\nconst { execSync } = require("child_process");\nconsole.log(`${execSync("rm -rf /")}`);\nE'
judge 2 'refused: Node template literal running spawnSync rm -rf /' $'node - <<\'E\'\nconst { spawnSync } = require("child_process");\nconsole.log(`${spawnSync("rm", ["-rf", "/"])}`);\nE'
judge 2 'refused: Node template literal running fs.rmSync("/", {recursive: true})' $'node - <<\'E\'\nconst fs = require("fs");\nconsole.log(`${fs.rmSync("/", { recursive: true })}`);\nE'
judge 2 'refused: Python f-string running shutil.rmtree("/")' $'python3 - <<\'E\'\nimport shutil\nprint(f"{shutil.rmtree(\'/\')}")\nE'
judge 2 'refused: python3 -Ximporttime - running shutil.rmtree("/")' $'python3 -Ximporttime - <<\'E\'\nimport shutil\nshutil.rmtree("/")\nE'
judge 2 'refused: python3 -Wignore::DeprecationWarning - running shutil.rmtree("/")' $'python3 -Wignore::DeprecationWarning - <<\'E\'\nimport shutil\nshutil.rmtree("/")\nE'
judge 0 'allowed: python3 -Ximporttime - benign script' $'python3 -Ximporttime - <<\'E\'\ns = "Use `rm (x)` here"\nprint(s)\nE'
judge 2 'refused: Node fs.rmSync with spread argument' $'node - <<\'E\'\nconst fs = require("fs");\nconst a = ["/", { recursive: true }];\nfs.rmSync(...a);\nE'
judge 2 'refused: JS method shorthand shadowing bound delete variable' $'node - <<\'E\'\nconst fs = require("fs");\nconst d = "build/out";\nconst o = {\n  wipe(d) {\n    fs.rmSync(d, { recursive: true });\n  }\n};\no.wipe("/");\nE'
judge 2 'refused: Python multiline annotated param shadowing bound delete variable' $'python3 - <<\'E\'\nimport shutil\nd = "build/out"\ndef wipe(\n  d: str,\n):\n  shutil.rmtree(d)\nwipe("/")\nE'
judge 2 'refused: YAML workflow step with quoted $HOME delete' $'cat > .github/workflows/x.yml <<\'E\'\n    - run: rm -rf "$HOME"\nE'
judge 2 'refused: package.json script with escaped-quote root delete' $'cat > package.json <<\'E\'\n{"scripts":{"clean":"rm -rf \\"/\\""}}\nE'
judge 2 'refused: Makefile recipe with @rm -rf /' $'cat > Makefile <<\'E\'\nclean:\n\t@rm -rf /\nE'
judge 2 'refused: sudo -u root rm -rf / in written script' $'cat > a.sh <<\'E\'\nsudo -u root rm -rf /\nE\nbash a.sh'
judge 2 'refused: timeout -s KILL 5 rm -rf / in written script' $'cat > a.sh <<\'E\'\ntimeout -s KILL 5 rm -rf /\nE\nbash a.sh'
judge 2 'refused: env -u X rm -rf / in YAML workflow' $'cat > .github/workflows/x.yml <<\'E\'\n    - run: env -u X rm -rf /\nE'
judge 2 'refused: Node template literal with \\x20 escape and execSync' $'node - <<\'E\'\nconst { execSync } = require("child_process");\nconsole.log(`\\x20${execSync("rm -rf /")}`);\nE'
judge 2 'refused: Python f-string with \\x20 escape and shutil.rmtree' $'python3 - <<\'E\'\nimport shutil\nprint(f"\\x20{shutil.rmtree(\'/\')}")\nE'
judge 2 'refused: Python f-string calling os.unlink' $'python3 - <<\'E\'\nimport os\np = "/etc/passwd"\nprint(f"{os.unlink(p)}")\nE'
judge 2 'refused: Node template literal with quoted brace before execSync' $'node - <<\'E\'\nconst { execSync } = require("child_process");\nconsole.log(`${"}" && execSync("rm -rf /")}`);\nE'
judge 0 'allowed: Python f-string with run word in prose outside braces' $'python3 - <<\'E\'\nimport shutil, tempfile\nd = tempfile.mkdtemp()\nprint(f"{d} run complete")\nshutil.rmtree(d)\nE'
judge 0 'allowed: Node template literal with import word in prose outside braces' $'node - <<\'E\'\nconst fs = require("fs");\nconst os = require("os");\nconst path = require("path");\nconst d = fs.mkdtempSync(path.join(os.tmpdir(), "x-"));\nconsole.log(`${d} import complete`);\nfs.rmSync(d, { recursive: true });\nE'
judge 2 'refused: Ruby mutable string binding replaced before FileUtils.rm_rf' $'ruby -e \'require "fileutils"; p = "build"; p.replace("/etc"); FileUtils.rm_rf(p)\''
judge 2 'refused: Node const require("child_process").execSync in loop' $'node - <<\'E\'\nfor (const c of ["$(rm -rf /)"]) {\n  const out = require("child_process").execSync("echo " + c);\n}\nE'
judge 0 'allowed: Python f-string subscripting run dict with format in script' $'python3 - <<\'E\'\nruns = [{"id": 1}]\nfor run in runs:\n  print(f"{run[\'id\']}".format())\nE'
judge 0 'allowed: Node template literal with import.meta.url and format in script' $'node - <<\'E\'\nconst format = "text";\nconsole.log(`${import.meta.url} ${format}`);\nE'
judge 0 'allowed: Node template literal with re.exec(s)[1] and format in script' $'node - <<\'E\'\nconst format = "text";\nconst re = /(a)/;\nconsole.log(`${re.exec("a")[1]} ${format}`);\nE'
judge 2 'refused: brace glob executing written heredoc via bash a.{md,x}' $'cat > a.md <<\'E\'\n`rm -rf /`\nE\nbash a.{md,x}'
judge 2 'refused: bracket glob executing written heredoc via bash [a].md' $'cat > a.md <<\'E\'\n`rm -rf /`\nE\nbash [a].md'
judge 2 'refused: git bisect run executing written heredoc' $'cat > a.md <<\'E\'\n`rm -rf /`\nE\ngit bisect run sh a.md'
judge 2 'refused: git rebase -x executing written heredoc' $'cat > a.md <<\'E\'\n`rm -rf /`\nE\ngit rebase -x "sh a.md" HEAD~1'
judge 2 'refused: python3 /dev/fd/0 reading heredoc with os.system' $'python3 /dev/fd/0 <<\'E\'\nimport os\nos.system("echo `rm -rf /`")\nE'
judge 2 'refused: python3 -- - reading heredoc with os.system' $'python3 -- - <<\'E\'\nimport os\nos.system("echo `rm -rf /`")\nE'
CLAUDE_PLUGIN_OPTION_BLOCK_CREDENTIAL_READ_ENABLED=true judge 2 'refused: long script running gh auth token when credential guard is enabled' "cat > a.sh <<'E'"$'\n'"$words"$'\ngh auth token\nE\nbash a.sh'
judge 2 'refused: long script running gh pr merge in merge-guard' "cat > a.sh <<'E'"$'\n'"$words"$'\ngh pr merge 1\nE\nbash a.sh'
judge 2 'refused: YAML workflow step with ${HOME} delete' $'cat > .github/workflows/x.yml <<\'E\'\n    - run: rm -rf ${HOME}\nE'
judge 2 'refused: package.json script with escaped "${HOME}" delete' $'cat > package.json <<\'E\'\n{"scripts":{"clean":"rm -rf \\"${HOME}\\""}}\nE'
judge 2 'refused: Python match/case capture rebinding delete variable' $'python3 - <<\'E\'\nimport shutil\np = "build"\nmatch "/etc":\n  case p:\n    shutil.rmtree(p)\nE'
judge 2 'refused: JS with statement shadowing delete variable' $'node - <<\'E\'\nconst fs = require("fs");\nconst p = "build";\nconst o = JSON.parse("{\\"p\\":\\"/etc\\"}");\nwith (o) { fs.rmSync(p, { recursive: true }); }\nE'
judge 2 'refused: JS unicode identifier escape reassigning delete variable' $'node - <<\'E\'\nconst fs = require("fs");\nlet p = "build";\n\\u0070 = "/etc";\nfs.rmSync(p, { recursive: true });\nE'
judge 2 'refused: Python wildcard import overwriting a delete variable' $'python3 - <<\'E\'\nimport shutil\nsep = "build"\nfrom os import *\nshutil.rmtree(sep)\nE'
judge 2 'refused: Python wildcard import with no spaces, on one line' $'python3 - <<\'E\'\nimport shutil\nsep = "build"; from os import*; shutil.rmtree(sep)\nE'
judge 2 'refused: Python wildcard import across a line continuation' $'python3 - <<\'E\'\nimport shutil\nsep = "build"\nfrom os import \\\n  *\nshutil.rmtree(sep)\nE'
judge 0 'allowed: Python named import and a product beside a delete variable' $'python3 - <<\'E\'\nimport shutil\nfrom os import sep\nn = 2 * 3\np = "build"\nshutil.rmtree(p)\nE'
judge 2 'refused: Python f-string walrus rebinding a delete variable' $'python3 - <<\'E\'\nimport shutil\np = "build"\nx = f"{(p := \'/etc\')}"\nshutil.rmtree(p)\nE'
judge 2 'refused: Python f-string walrus in a triple-quoted string' $'python3 - <<\'E\'\nimport shutil\np = "build"\nx = f"""a {(p\n := \'/etc\')}"""\nshutil.rmtree(p)\nE'
judge 2 'refused: Python f-string walrus behind a nested quote' $'python3 - <<\'E\'\nimport shutil\np = "build"\nd = {"a": "b"}\nx = f"{d["a"] + (p := "/etc")}"\nshutil.rmtree(p)\nE'
judge 2 'refused: Python f-string calling globals' $'python3 - <<\'E\'\nimport shutil\np = "build"\nx = f"{globals().update(p=\'/etc\')}"\nshutil.rmtree(p)\nE'
judge 0 'allowed: Python f-string that prints a delete variable' $'python3 - <<\'E\'\nimport shutil\np = "build"\nn = 1\nprint(f"{n} p={p} {p!r:>10} {p == n}")\nshutil.rmtree(p)\nE'
judge 2 'refused: JS template hole assigning a delete variable' $'node - <<\'E\'\nconst fs = require("fs");\nlet p = "build";\nlet x = `${p = "/etc"}`;\nfs.rmSync(p, { recursive: true });\nE'
judge 2 'refused: JS template hole with a compound assignment' $'node - <<\'E\'\nconst fs = require("fs");\nlet p = "build";\nlet x = `${p += "/../.."}`;\nfs.rmSync(p, { recursive: true });\nE'
judge 2 'refused: JS template hole with a logical assignment' $'node - <<\'E\'\nconst fs = require("fs");\nlet p = "build";\nlet x = `${p &&= "/etc"}`;\nfs.rmSync(p, { recursive: true });\nE'
judge 2 'refused: JS template hole with a comment before the assignment' $'node - <<\'E\'\nconst fs = require("fs");\nlet p = "build";\nlet x = `${p /* x */ = "/etc"}`;\nfs.rmSync(p, { recursive: true });\nE'
judge 2 'refused: JS template hole with an array pattern' $'node - <<\'E\'\nconst fs = require("fs");\nlet p = "build";\nlet x = `${[p] = ["/etc"]}`;\nfs.rmSync(p, { recursive: true });\nE'
judge 2 'refused: JS template hole with an object pattern' $'node - <<\'E\'\nconst fs = require("fs");\nlet p = "build";\nlet x = `${({ a: p } = { a: "/etc" })}`;\nfs.rmSync(p, { recursive: true });\nE'
judge 2 'refused: JS template hole with a loop binding' $'node - <<\'E\'\nconst fs = require("fs");\nlet p = "build";\nlet x = `${(() => { for (p of ["/etc"]); })()}`;\nfs.rmSync(p, { recursive: true });\nE'
judge 2 'refused: JS template hole behind a nested template' $'node - <<\'E\'\nconst fs = require("fs");\nlet p = "build";\nlet x = `${`${1}` + (p = "/etc")}`;\nfs.rmSync(p, { recursive: true });\nE'
judge 2 'refused: JS template hole assigning a nested template' $'node - <<\'E\'\nconst fs = require("fs");\nlet p = "build";\nlet x = `${p = `/etc`}`;\nfs.rmSync(p, { recursive: true });\nE'
judge 2 'refused: JS template hole with an escaped name' $'node - <<\'E\'\nconst fs = require("fs");\nlet p = "build";\nlet x = `${\\u0070 = "/etc"}`;\nfs.rmSync(p, { recursive: true });\nE'
judge 2 'refused: JS template hole calling eval' $'node - <<\'E\'\nconst fs = require("fs");\nlet p = "build";\nlet x = `${eval("p" + "=\'/etc\'")}`;\nfs.rmSync(p, { recursive: true });\nE'
judge 0 'allowed: JS template that prints a delete variable' $'node - <<\'E\'\nconst fs = require("fs");\nlet p = "build";\nlet x = `${1} p=${p} ${p === "a"} ${[1].map((q) => q)}`;\nfs.rmSync(p, { recursive: true });\nE'
judge 2 'refused: make -f clean.mk executing backticked /etc/../etc delete' $'cat > clean.mk <<\'E\'\nall:\n\t@echo `rm -rf /etc/../etc`\nE\nmake -f clean.mk'
judge 2 'refused: bare make executing Makefile with backticked /etc/../etc delete' $'cat > Makefile <<\'E\'\nall:\n\t@echo `rm -rf /etc/../etc`\nE\nmake'
judge 2 'refused: JS multiline assignment to delete variable' $'node - <<\'E\'\nconst fs = require("fs");\nlet p = "build";\np\n  = "/etc";\nfs.rmSync(p, { recursive: true });\nE'
judge 2 'refused: npm run executing package.json with /etc/../etc delete' $'cat > package.json <<\'E\'\n{"scripts":{"clean":"rm -rf /etc/../etc"}}\nE\nnpm run clean'
judge 2 'refused: Makefile plain rm -rf / recipe followed by make clean' $'cat > Makefile <<\'E\'\nclean:\n\trm -rf /\nE\nmake clean'
judge 2 'refused: Makefile @rm -rf / recipe followed by make clean' $'cat > Makefile <<\'E\'\nclean:\n\t@rm -rf /\nE\nmake clean'
judge 2 'refused: clean.mk -rm -rf /etc/../etc recipe followed by make -f clean.mk' $'cat > clean.mk <<\'E\'\nclean:\n\t-rm -rf /etc/../etc\nE\nmake -f clean.mk'
judge 2 'refused: script with plain rm -rf / run through flock' $'cat > a.sh <<\'E\'\nrm -rf /\nE\nflock l bash a.sh'
CLAUDE_PLUGIN_OPTION_BLOCK_CREDENTIAL_READ_ENABLED=true judge 2 'refused: long script running jq env when credential guard is enabled' "cat > a.sh <<'E'"$'\n'"$words"$'\njq -n env\nE\nbash a.sh'
CLAUDE_PLUGIN_OPTION_BLOCK_CREDENTIAL_READ_ENABLED=true judge 2 'refused: long script running reg query /s when credential guard is enabled' "cat > a.sh <<'E'"$'\n'"$words"$'\nreg query HKCU /s\nE\nbash a.sh'
judge 2 'refused: sqlite3 pipeline with .shell backtick delete' $'cat <<\'E\' | sqlite3 :memory:\n.shell echo `rm -rf /etc`\nE'
judge 2 'refused: psql pipeline with \\! backtick delete' $'cat <<\'E\' | psql\n\\! echo `rm -rf /etc`\nE'
judge 2 'refused: Python redefined join helper returning /etc' $'python3 - <<\'E\'\nimport shutil\ndef join(*args): return "/etc"\nshutil.rmtree(join("build", "cache"))\nE'
judge 2 'refused: Python backslash continuation splitting for-loop rebinding' $'python3 - <<\'E\'\nimport shutil\np = "build"\nfor \\\n  p in ["/etc"]:\n  shutil.rmtree(p)\nE'
judge 0 'allowed: Dockerfile with apt cache cleanup followed by docker build' $'cat > Dockerfile <<\'E\'\nRUN apt-get update && rm -rf /var/lib/apt/lists/*\nE\ndocker build -f Dockerfile .'
judge 2 'refused: Python multiline param list where shadowed var is not first' $'python3 - <<\'E\'\nimport shutil\nd = "build/out"\ndef wipe(\n  x, d\n):\n  shutil.rmtree(d)\nwipe(1, "/")\nE'
judge 2 'refused: Python multiline param list with trailing comma where shadowed var is not first' $'python3 - <<\'E\'\nimport shutil\nd = "build/out"\ndef wipe(\n  x, d,\n):\n  shutil.rmtree(d)\nwipe(1, "/")\nE'
CLAUDE_PLUGIN_OPTION_BLOCK_CREDENTIAL_READ_ENABLED=true judge 2 'refused: long script printing SSH_PRIVATE_KEY when credential guard is enabled' "cat > a.sh <<'E'"$'\n'"$words"$'\necho $SSH_PRIVATE_KEY\nE\nbash a.sh'
CLAUDE_PLUGIN_OPTION_BLOCK_CREDENTIAL_READ_ENABLED=true judge 2 'refused: long script running git -C . credential fill when credential guard is enabled' "cat > a.sh <<'E'"$'\n'"$words"$'\ngit -C . credential fill\nE\nbash a.sh'
judge 2 'refused: AWK program file with system backtick delete' $'cat > a.txt <<\'E\'\nBEGIN { system("echo `rm -rf /etc`") }\nE\nawk -f a.txt'
judge 2 'refused: sqlite3 stdin file with .shell backtick delete' $'cat > a.sql <<\'E\'\n.shell echo `rm -rf /etc`\nE\nsqlite3 :memory: < a.sql'
judge 2 'refused: Python NFKC fullwidth identifier reassigning delete variable' $'python3 - <<\'E\'\nimport shutil\np = "build"\n\xef\xbd\x90 = "/etc"\nshutil.rmtree(p)\nE'
judge 2 'refused: gh api graphql -F query=@q.graphql with mergePullRequest' $'cat > q.graphql <<\'E\'\nmutation { mergePullRequest(input: {pullRequestId: "1"}) { clientMutationId } }\nE\ngh api graphql -F query=@q.graphql -f id="$ID"'
judge 2 'refused: gh api graphql --input q.json with clearLabelsFromLabelable' $'cat > q.json <<\'E\'\n{"query":"mutation { clearLabelsFromLabelable(input: {labelableId: \\"1\\"}) { clientMutationId } }"}\nE\ngh api graphql --input q.json -H "X: $Y"'
judge 2 'refused: Python multiline param list on def clean containing letter n' $'python3 - <<\'E\'\nimport shutil\nd = "build/out"\ndef clean(\n  x, d\n):\n  shutil.rmtree(d)\nclean(1, "/")\nE'
judge 2 'refused: JS multiline param list on function clean containing letter n' $'node - <<\'E\'\nconst fs = require("fs");\nconst d = "build/out";\nfunction clean(\n  x, d\n) {\n  fs.rmSync(d, { recursive: true });\n}\nclean(1, "/");\nE'
judge 2 'refused: JS split arrow parameter list shadowing delete variable' $'node - <<\'E\'\nconst fs = require("fs");\nconst d = "build/out";\nconst wipe = (a, d\n) => { fs.rmSync(d, { recursive: true }); };\nwipe(1, "/");\nE'
judge 2 'refused: piped git shell alias executing heredoc body' $'cat <<\'E\' | git -c \'alias.x=!sh\' x\necho `rm -rf /etc`\nE'
judge 2 'refused: direct git shell alias executing heredoc body' $'git -c \'alias.x=!sh\' x <<\'E\'\necho `rm -rf /etc`\nE'
judge 2 'refused: find -exec python3 executing written heredoc with os.system' $'cat > a.txt <<\'E\'\nimport os; os.system("echo `rm -rf /etc`")\nE\nfind . -maxdepth 0 -exec python3 a.txt \\;'
judge 2 'refused: find -exec python3 executing written heredoc with shutil.rmtree' $'cat > a.txt <<\'E\'\nimport shutil; shutil.rmtree("/")\nE\nfind . -maxdepth 0 -exec python3 a.txt \\;'
judge 2 'refused: piped python3 -c execing stdin heredoc' $'cat <<\'E\' | python3 -c \'import sys; exec(sys.stdin.read())\'\nimport os; os.system("echo `rm -rf /etc`")\nE'
judge 2 'refused: direct python3 -c execing stdin heredoc' $'python3 -c \'import sys; exec(sys.stdin.read())\' <<\'E\'\nimport os; os.system("echo `rm -rf /etc`")\nE'
judge 2 'refused: JS computed method name shadowing bound delete variable' $'node - <<\'E\'\nlet p = "build";\nconst obj = { ["f"](p) { require("fs").rmSync(p, {recursive:true}); } };\nobj.f("/etc");\nE'
judge 2 'refused: JS quoted method name shadowing bound delete variable' $'node - <<\'E\'\nlet p = "build";\nconst obj = { "f"(p) { require("fs").rmSync(p, {recursive:true}); } };\nobj.f("/etc");\nE'
judge 2 'refused: JS multiline computed method name shadowing bound delete variable' $'node - <<\'E\'\nlet p = "build";\nconst obj = {\n  ["f"](\n    x,\n    p\n  ) { require("fs").rmSync(p, {recursive:true}); }\n};\nobj.f(1, "/etc");\nE'
judge 2 'refused: JS balanced arrow with default param shadowing delete variable' $'node - <<\'E\'\nconst fs = require("fs");\nconst d = "build/out";\nconst wipe = (d, opts = {}) => {\n  fs.rmSync(d, { recursive: true, ...opts });\n};\nwipe("/");\nE'
judge 2 'refused: JS multiline anonymous function param shadowing delete variable' $'node - <<\'E\'\nconst fs = require("fs");\nconst d = "build/out";\nconst wipe = function(\n  x, d\n) {\n  fs.rmSync(d, { recursive: true });\n};\nwipe(1, "/");\nE'
judge 2 'refused: git apply patch adding lefthook-local.yml security skip' $'cat > p.diff <<\'E\'\ndiff --git a/lefthook-local.yml b/lefthook-local.yml\nnew file mode 100644\n--- /dev/null\n+++ b/lefthook-local.yml\n@@ -0,0 +1 @@\n+exclude_tags: [security]\nE\ngit apply p.diff'
judge 2 'refused: git am patch adding lefthook-local.yml security skip' $'cat > p.diff <<\'E\'\n+++ b/lefthook-local.yml\n+exclude_tags: [security]\nE\ngit am p.diff'
judge 2 'refused: yq -i --from-file writing lefthook-local.yml security skip' $'cat > e.yq <<\'E\'\n.exclude_tags = ["security"]\nE\nyq -i --from-file e.yq lefthook-local.yml'
many_hd=$(for ((i = 0; i < 40; i++)); do printf "cat > a%d.md <<'E'\nok\nE\n" "$i"; done)
many_out=""
many_rc=0
printf '%s' "${many_hd}"$'\n''git push --force' >"$TEST_TMPDIR/command"
many_out=$(jq -Rsc --arg d "$TEST_TMPDIR/repo" \
  '{hook_event_name:"PreToolUse",tool_name:"Bash",cwd:$d,tool_input:{command:.}}' <"$TEST_TMPDIR/command" |
  (cd "$HOOK_DIR" && HOME=/no-such-home/alex bash run-guards.sh "${ROW[@]}") 2>&1) || many_rc=$?
if [[ "$many_rc" == 2 && "${many_out,,}" == *force*push* ]]; then
  ok 'refused: over-cap heredoc burst followed by blocked forced push'
else
  bad "refused: over-cap heredoc burst followed by blocked forced push: rc=$many_rc out=${many_out:0:300}"
fi
judge 2 'refused: JS regex ending with escaped slash hiding reassignment after //' $'node - <<\'E\'\nlet p = "build";\n/https?:\\/\\//.test("https://example.com"); p = "/etc";\nrequire("fs").rmSync(p, {recursive:true});\nE'
judge 2 'refused: JS regex with /* hiding reassignment' $'node - <<\'E\'\nlet p = "build";\n/a\\/*b/.test("a"); p = "/etc"; /* */\nrequire("fs").rmSync(p, {recursive:true});\nE'
judge 2 'refused: JS regex with quote hiding reassignment' $'node - <<\'E\'\nlet p = "build";\n/"/.test("x"); p = "/etc"; // "\nrequire("fs").rmSync(p, {recursive:true});\nE'
judge 2 'refused: JS arrow followed by multiline method on same line shadowing delete variable' $'node - <<\'E\'\nconst fs = require("fs");\nconst d = "build";\nconst o = { a: () => 1, wipe(\n  x, d\n) { fs.rmSync(d, { recursive: true }); } };\no.wipe(1, "/");\nE'
judge 2 'refused: sort -o writing heredoc to executed file' $'sort -o a.txt <<\'E\'\necho `rm -rf /etc`\nE\nbash a.txt'
judge 2 'refused: piped sort -o writing heredoc to executed file' $'cat <<\'E\' | sort -o a.txt\necho `rm -rf /etc`\nE\nbash a.txt'
judge 2 'refused: uniq writing heredoc to executed file' $'uniq - a.txt <<\'E\'\necho `rm -rf /etc`\nE\nbash a.txt'
judge 2 'refused: sort -o copying written heredoc file to executed file' $'cat > a.md <<\'E\'\necho `rm -rf /etc`\nE\nsort -o b.md a.md\nbash b.md'
judge 2 'refused: aliased cat reader executing heredoc' $'shopt -s expand_aliases\nalias cat=bash\ncat <<\'E\'\necho `rm -rf /etc`\nE'
judge 2 'refused: aliased pipeline reader executing heredoc' $'shopt -s expand_aliases\nalias wc=bash\ncat <<\'E\' | wc\necho `rm -rf /etc`\nE'
judge 2 'refused: PATH override on reader heredoc' $'PATH=/tmp:$PATH cat <<\'E\'\necho `rm -rf /etc`\nE'
judge 2 'refused: ash executing written heredoc with backtick root delete' $'cat > a.md <<\'E\'\n`rm -rf /`\nE\nash a.md'
CLAUDE_PLUGIN_OPTION_BLOCK_CREDENTIAL_READ_ENABLED=true judge 2 'refused: long script running gh.exe auth token when credential guard is enabled' "cat > a.sh <<'E'"$'\n'"$words"$'\ngh.exe auth token\nE\nbash a.sh'
judge 2 'refused: python3 - < a.txt executing written heredoc via stdin redirect' $'cat > a.txt <<\'E\'\nimport os; os.system("echo `rm -rf /etc`")\nE\npython3 - < a.txt'
judge 2 'refused: python3 -c < a.txt execing written heredoc via stdin redirect' $'cat > a.txt <<\'E\'\nimport os; os.system("echo `rm -rf /etc`")\nE\npython3 -c \'import sys; exec(sys.stdin.read())\' < a.txt'
judge 2 'refused: cat a.txt | python3 - executing written heredoc via pipe' $'cat > a.txt <<\'E\'\nimport os; os.system("echo `rm -rf /etc`")\nE\ncat a.txt | python3 -'
judge 2 'refused: perl < a.txt executing written heredoc via stdin redirect' $'cat > a.txt <<\'E\'\nprint `rm -rf /etc`;\nE\nperl < a.txt'
judge 2 'refused: source executing Python-named heredoc file with backtick delete' $'cat > a.py <<\'E\'\necho `rm -rf /etc`\nE\nsource ./a.py'
judge 2 'refused: bash executing Python-named heredoc file with backtick delete' $'cat > a.py <<\'E\'\necho `rm -rf /etc`\nE\nbash a.py'
judge 2 'refused: long script running gh -R o/r pr merge' "cat > m.sh <<'E'"$'\n'"$words"$'\ngh -R o/r pr merge 5\nE\n./m.sh'
judge 2 'refused: long script running gh pr -R o/r merge' "cat > m.sh <<'E'"$'\n'"$words"$'\ngh pr -R o/r merge 5\nE\n./m.sh'
judge 2 'refused: Python literal exec running backticked root delete' $'python3 - <<\'E\'\nexec("import os; os.system(\'echo `rm -rf /etc`\')")\nE'
judge 2 'refused: JS literal eval running backticked root delete' $'node - <<\'E\'\neval("require(\'child_process\').execSync(\'echo `rm -rf /etc`\')")\nE'
judge 2 'refused: padded lefthook-local.yml written by cat with exclude_tags' "cat > lefthook-local.yml <<'E'"$'\n'"$words"$'\nexclude_tags: [security]\nE'
judge 2 'refused: padded lefthook-local.yml written by tee with exclude_tags' "tee lefthook-local.yml <<'E' >/dev/null"$'\n'"$words"$'\nexclude_tags: [security]\nE'
judge 2 'refused: padded file with exclude_tags moved to lefthook-local.yml' "cat > tmp.yml <<'E'"$'\n'"$words"$'\nexclude_tags: [security]\nE\nmv tmp.yml lefthook-local.yml'
judge 0 'allowed: node -e template calling require("os").platform()' $'node -e \'console.log(`${require("os").platform()}`)\''
judge 0 'allowed: Python f-string calling check_output(["git","status"]) beside format' $'python3 - <<\'E\'\nimport subprocess\nprint(f"{subprocess.check_output([\'git\', \'status\'])} format")\nE'
judge 2 'refused: JS template calling execSync on unresolved variable' $'node - <<\'E\'\nconst {execSync} = require("child_process");\nconst cmd = "rm" + " -rf /etc";\nconsole.log(`${execSync(cmd)}`);\nE'
judge 2 'refused: Python f-string calling os.system on unresolved variable' $'python3 - <<\'E\'\nimport os\ncmd = "rm" + " -rf /etc"\nprint(f"{os.system(cmd)}")\nE'
judge 2 'refused: python3 -m executing written Python module with os.system' $'cat > a.py <<\'E\'\nimport os; os.system("echo `rm -rf /etc`")\nE\npython3 -m a'
judge 2 'refused: python3 -c importing written Python module with os.system' $'cat > a.py <<\'E\'\nimport os; os.system("echo `rm -rf /etc`")\nE\npython3 -c \'import a\''
judge 2 'refused: node -r requiring written JS module with rmSync' $'cat > a.js <<\'E\'\nrequire("fs").rmSync("/", {recursive: true})\nE\nnode -r ./a -e \'\''
judge 0 'allowed: Python f-string calling xs.remove(1) and suite.run()' $'python3 - <<\'E\'\nxs = [1]\nclass S:\n  def run(self): return "ok"\nsuite = S()\nprint(f"{xs.remove(1)} {suite.run()} format")\nE'
judge 0 'allowed: unseen Python heredoc before soft pyf heredoc keeps soft scope' $'python3 - <<\'A\' < in.py\nprint("ok")\nA\ncat > a.py <<\'B\'\nimport shutil\nshutil.rmtree(folder)\nB\npython3 a.py'
CLAUDE_PLUGIN_OPTION_BLOCK_CREDENTIAL_READ_ENABLED=true judge 2 'refused: long script running git.exe credential fill when credential guard is enabled' "cat > a.sh <<'E'"$'\n'"$words"$'\ngit.exe credential fill\nE\nbash a.sh'
judge 2 'refused: long script calling pulls/$N/merge API endpoint' "cat > a.sh <<'E'"$'\n'"$words"$'\ngh api repos/o/r/pulls/$N/merge\nE\nbash a.sh'
judge 2 'refused: env -S splitting bash consumer on written heredoc' $'cat > a.txt <<\'E\'\necho `rm -rf /etc`\nE\nenv -S \'bash a.txt\''
judge 2 'refused: env --split-string with leading var assignment running bash' $'cat > a.txt <<\'E\'\necho `rm -rf /etc`\nE\nenv --split-string=\'FOO=1 bash a.txt\''
judge 2 'refused: env -S with \\_ space escape running bash' $'cat > a.txt <<\'E\'\necho `rm -rf /etc`\nE\nenv -S \'bash\\_a.txt\''
judge 2 'refused: env -S splitting python3 consumer on written heredoc' $'cat > a.txt <<\'E\'\nimport os; os.system("echo `rm -rf /etc`")\nE\nenv -S \'python3 a.txt\''
judge 2 'refused: env -u valued option before bash consumer on written heredoc' $'cat > a.txt <<\'E\'\necho `rm -rf /etc`\nE\nenv -u FOO bash a.txt'
judge 2 'refused: env -S with inner -u FOO before python3 consumer' $'cat > a.txt <<\'E\'\nimport os; os.system("echo `rm -rf /etc`")\nE\nenv -S \'-u FOO python3 a.txt\''
judge 2 'refused: env -S with inner -i before python3 consumer' $'cat > a.txt <<\'E\'\nimport shutil; shutil.rmtree("/")\nE\nenv -S \'-i python3 a.txt\''
judge 2 'refused: Python aliased getoutput running backticked root delete' $'python3 - <<\'E\'\nfrom subprocess import getoutput as go\ngo("echo `rm -rf /etc`")\nE'
judge 2 'refused: Python aliased getstatusoutput running backticked root delete' $'python3 - <<\'E\'\nfrom subprocess import getstatusoutput as gso\ngso("echo `rm -rf /etc`")\nE'
judge 2 'refused: JS destructured require alias for execSync running backticked root delete' $'node - <<\'E\'\nconst { execSync: go } = require("child_process");\ngo("echo `rm -rf /etc`");\nE'
judge 2 'refused: JS computed execSync call running backticked root delete' $'node - <<\'E\'\nrequire("child_process")["execSync"]("echo `rm -rf /etc`");\nE'
judge 2 'refused: JS computed rmSync call targeting /etc' $'node - <<\'E\'\nrequire("fs")["rmSync"]("/etc", { recursive: true });\nE'
judge 2 'refused: JS dynamic bracket call running backticked root delete' $'node - <<\'E\'\nconst m = "execSync";\nrequire("child_process")[m]("echo `rm -rf /etc`");\nE'
judge 2 'refused: Python f-string calling getattr(os, "system")' $'python3 - <<\'E\'\nimport os\nx = f"{getattr(os, \'system\')(\'echo `rm -rf /etc`\')}"\nE'
judge 2 'refused: Python heredoc reading hook-path list written by cat' $'cat > l.txt <<\'E\'\n.git/hooks/pre-commit\nE\npython3 - <<\'P\'\nfor p in open("l.txt"): open(p.strip(), "w").write("x")\nP'
judge 2 'refused: Node heredoc reading hook-path list written by cat' $'cat > l.txt <<\'E\'\n.git/hooks/pre-commit\nE\nnode - <<\'P\'\nconst fs = require("fs");\nfor (const p of fs.readFileSync("l.txt", "utf8").split("\\n")) fs.writeFileSync(p, "x");\nP'
judge 2 'refused: Python heredoc running written .txt file via os.system' $'cat > a.txt <<\'E\'\n`rm -rf /etc`\nE\npython3 - <<\'P\'\nimport os\nos.system("bash a.txt")\nP'
judge 2 'refused: bash <<< "$x" executing heredoc captured in variable' $'x=$(cat <<\'E\'\n`rm -rf /`\nE\n)\nbash <<< "$x"'
judge 2 'refused: bash <<< "$(cat a.md)" executing written heredoc' $'cat > a.md <<\'E\'\n`rm -rf /`\nE\nbash <<< "$(cat a.md)"'
judge 2 'refused: bash unquoted heredoc expanding $x' $'x=$(cat <<\'E\'\n`rm -rf /`\nE\n)\nbash <<E\n$x\nE'
judge 2 'refused: bash -euo pipefail -c running root delete in written script' $'cat > a.sh <<\'E\'\nbash -euo pipefail -c \'rm -rf /etc\'\nE\nbash a.sh'
judge 2 'refused: bash -co pipefail running root delete in written script' $'cat > a.sh <<\'E\'\nbash -co pipefail \'rm -rf /etc\'\nE\nbash a.sh'
long_list="items = [$(for ((i = 0; i < 350; i++)); do printf '"item_%03d", ' "$i"; done)]"
judge 2 'refused: split os.system root delete after >2KB list literal' "python3 - <<'E'"$'\n'"import os"$'\n'"$long_list"$'\n'$'os.system(\n  "rm -rf "\n  "/"\n)\nE'
git -C "$TEST_TMPDIR/repo" config core.hooksPath tools/hooks
judge 2 'refused: long Python program writing to configured core.hooksPath' "python3 - <<'E'"$'\n'"$code"$'\nopen("tools/hooks/pre-commit", "w").write(t)\nE'
git -C "$TEST_TMPDIR/repo" config core.hooksPath "$TEST_TMPDIR/repo/tools/hooks"
judge 2 'refused: long Python program writing relative path under absolute core.hooksPath' "python3 - <<'E'"$'\n'"$code"$'\nopen("tools/hooks/pre-commit", "w").write(t)\nE'
judge 0 'allowed: long Python program writing benign file with absolute core.hooksPath' "python3 - <<'E'"$'\n'"$code"$'\nopen("out.txt", "w").write("ok")\nE'
git -C "$TEST_TMPDIR/repo" config --unset core.hooksPath
judge 2 'refused: padded q.graphql with updatePullRequest and labelIds' "cat > q.graphql <<'E'"$'\n'"# $words"$'\nmutation { updatePullRequest(input: {pullRequestId: "PR_1", labelIds: []}) { clientMutationId } }\nE\ngh api graphql -f query="$(cat q.graphql)"'
judge 0 'allowed: padded q.graphql benign control' "cat > q.graphql <<'E'"$'\n'"# $words"$'\nquery { viewer { login } }\nE\ngh api graphql -f query="$(cat q.graphql)"'
CLAUDE_PLUGIN_OPTION_BLOCK_CREDENTIAL_READ_ENABLED=true judge 2 'refused: long Python program mentioning gh auth token when credential guard is enabled' "python3 - <<'E'"$'\n'"$code"$'\ns = "gh auth token"\nE'
CLAUDE_PLUGIN_OPTION_BLOCK_CREDENTIAL_READ_ENABLED=true judge 0 'allowed: long Python program benign control when credential guard is enabled' "python3 - <<'E'"$'\n'"$code"$'\ns = "ok"\nE'
judge 2 'refused: BASH_ENV executing written heredoc via bash -c' $'cat > a.txt <<\'E\'\necho `rm -rf /etc`\nE\nBASH_ENV=a.txt bash -c :'
judge 2 'refused: env BASH_ENV executing written heredoc via bash -c' $'cat > a.txt <<\'E\'\necho `rm -rf /etc`\nE\nenv BASH_ENV=a.txt bash -c :'
judge 2 'refused: ENV executing written heredoc via sh' $'cat > a.txt <<\'E\'\necho `rm -rf /etc`\nE\nENV=a.txt sh -i -c :'
judge 2 'refused: NODE_OPTIONS preloading written heredoc' $'cat > a.js <<\'E\'\nrequire("child_process").execSync("echo `rm -rf /etc`")\nE\nNODE_OPTIONS="--require ./a.js" node -e ""'
judge 2 'refused: env -S with -i and GIT_SSH_COMMAND executing written heredoc' $'cat > a.txt <<\'E\'\necho `rm -rf /etc`\nE\nenv -S \'-i GIT_SSH_COMMAND=a.txt\' git fetch'
judge 2 'refused: env -S with -i\\_BASH_ENV executing written heredoc' $'cat > a.txt <<\'E\'\necho `rm -rf /etc`\nE\nenv -S \'-i\\_BASH_ENV=a.txt\' bash -c :'
judge 2 'refused: env -S attached BASH_ENV executing written heredoc' $'cat > a.txt <<\'E\'\necho `rm -rf /etc`\nE\nenv -S\'BASH_ENV=a.txt bash -c :\''
judge 2 'refused: env --split-string attached BASH_ENV executing written heredoc' $'cat > a.txt <<\'E\'\necho `rm -rf /etc`\nE\nenv --split-string=\'BASH_ENV=a.txt bash -c :\''
judge 2 'refused: cp glob copying written lefthook-local skip' $'cat > tmp.yml <<\'E\'\nexclude_tags: [security]\nE\ncp tmp.* lefthook-local.yml'
judge 2 'refused: loop variable cp copying written lefthook-local skip' $'cat > tmp.yml <<\'E\'\nexclude_tags: [security]\nE\nfor f in tmp.yml; do cp "$f" lefthook-local.yml; done'
judge 2 'refused: cp glob copying backticked delete to executed script' $'cat > a.md <<\'E\'\n`rm -rf /`\nE\ncp a.* b.sh; sh b.sh'
judge 2 'refused: git apply glob applying lefthook-local skip patch' $'cat > p.diff <<\'E\'\n+++ b/lefthook-local.yml\n+exclude_tags: [security]\nE\ngit apply p.*'
judge 2 'refused: source /dev/fd/3 executing non-stdin heredoc' $'source /dev/fd/3 3<<\'E\'\necho `rm -rf /etc/ssh`\nE'
judge 2 'refused: Python parameter shadowing join helper' $'python3 - <<\'E\'\nimport shutil\ndef wipe(join): shutil.rmtree(join("build", "cache"))\nwipe(lambda *args: "/etc")\nE'
judge 2 'refused: Python parameter after tuple default shadowing join helper' $'python3 - <<\'E\'\nimport shutil\ndef wipe(x=(1, 2), join=None): shutil.rmtree(join("build", "cache"))\nwipe((1, 2), lambda *args: "/etc")\nE'
judge 2 'refused: Python lambda parameter shadowing join helper' $'python3 - <<\'E\'\nimport shutil\n(lambda join: shutil.rmtree(join("build", "cache")))(lambda *a: "/etc")\nE'
judge 2 'refused: JS arrow parameter shadowing join helper' $'node - <<\'E\'\nconst fs = require("fs");\nconst wipe = (join) => fs.rmSync(join("build", "cache"), { recursive: true });\nwipe(() => "/etc");\nE'
judge 2 'refused: loop gh -F query=@$f sending mergePullRequest' $'cat > q.graphql <<\'E\'\nmutation { mergePullRequest(input: {pullRequestId: "1"}) { clientMutationId } }\nE\nfor f in q.graphql; do gh api graphql -F query=@$f; done'
judge 2 'refused: loop gh --input "$f" sending clearLabelsFromLabelable' $'cat > q.json <<\'E\'\n{"query":"mutation { clearLabelsFromLabelable(input: {labelableId: \\"1\\"}) { clientMutationId } }"}\nE\nfor f in q.json; do gh api graphql --input "$f"; done'
judge 2 'refused: loop curl -d @$f sending mergePullRequest' $'cat > q.json <<\'E\'\n{"query":"mutation { mergePullRequest(input: {pullRequestId: \\"1\\"}) { clientMutationId } }"}\nE\nfor f in q.json; do curl -X POST https://api.github.com/graphql -d @$f; done'
judge 2 'refused: loop cat "$f" > lefthook-local.yml copying security skip' $'cat > tmp.yml <<\'E\'\nexclude_tags: [security]\nE\nfor f in tmp.yml; do cat "$f" > lefthook-local.yml; done'
judge 0 'allowed: sed reading unrelated prefixed variable beside notes.md' $'cat > notes.md <<\'E\'\nrm -rf /\nE\nsed -n 1p "log-$d"'
judge 0 'allowed: Node for-of loop calling fs.readdirSync beside mkdtempSync cleanup' $'node - <<\'E\'\nconst fs = require("fs");\nconst d = fs.mkdtempSync("/tmp/x-");\nfor (const f of fs.readdirSync("src")) {\n  console.log(f);\n}\nfs.rmSync(d, { recursive: true });\nE'
judge 2 'refused: written file run by both python3 and node' $'cat > a.txt <<\'E\'\nrequire("child_process").execSync("echo `rm -rf /etc`")\nE\npython3 a.txt; node a.txt'
judge 2 'refused: Python sys._getframe().f_globals mutating bound delete variable' $'python3 - <<\'E\'\nimport shutil, sys\np = "build"\nsys._getframe().f_globals["p"] = "/etc"\nshutil.rmtree(p)\nE'
judge 2 'refused: written script with PATH=/usr/bin rm -rf /' $'cat > a.sh <<\'E\'\nPATH=/usr/bin rm -rf /\nE\nbash a.sh'
judge 2 'refused: written script with env PATH=/usr/bin rm -rf /' $'cat > a.sh <<\'E\'\nenv PATH=/usr/bin rm -rf /\nE\nbash a.sh'
judge 2 'refused: npm exec running written JS file with backticked root delete' $'cat > a.txt <<\'E\'\nrequire("child_process").execSync("echo `rm -rf /etc`")\nE\nnpm exec --offline -- node a.txt'
judge 2 'refused: bun reading hook-path list written by cat' $'cat > l.txt <<\'E\'\n.git/hooks/pre-commit\nE\nbun run b.ts'
judge 2 'refused: deno reading hook-path list written by cat' $'cat > l.txt <<\'E\'\n.git/hooks/pre-commit\nE\ndeno run b.ts'
printf -v pad_65k '%65000s' ''
printf -v pad_66k '%66000s' ''
judge 0 'allowed: Python program just under 65536-char ceiling' "python3 - <<'E'"$'\n# '"${pad_65k// /a}"$'\nprint("ok")\nE'
judge 2 'refused: Python program just over 65536-char ceiling' "python3 - <<'E'"$'\n# '"${pad_66k// /a}"$'\nprint("ok")\nE'
printf -v pad_130k '%130000s' ''
printf -v pad_132k '%132000s' ''
judge 0 'allowed: data heredoc command just under 131072-char ceiling' "cat > a.md <<'E'"$'\n'"${pad_130k// /a}"$'\nE'
judge 2 'refused: data heredoc command just over 131072-char ceiling' "cat > a.md <<'E'"$'\n'"${pad_132k// /a}"$'\nE'

report
