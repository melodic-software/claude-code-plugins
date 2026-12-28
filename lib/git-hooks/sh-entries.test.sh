#!/usr/bin/env bash
# test-scope: plugins/*/lib/check-lib.sh plugins/*/lib/git-hooks/standards-check-lib.sh plugins/*/lib/git-hooks/missing-tool.sh plugins/*/lib/git-hooks/*.awk plugins/code-tidying/lib/automation-conventions.sh plugins/code-tidying/lib/standards-checkout.sh plugins/*/reference/ecosystem-org-record.sh scripts/plugin-bundles.d/*.txt
# test-scope: plugins/instruction-placement/scripts/lib/discover.sh plugins/instruction-placement/scripts/render-index.sh plugins/instruction-placement/scripts/check-rule-globs.sh plugins/instruction-placement/scripts/glob-tools.sh
# test-scope: plugins/*/git-hooks/* plugins/*/lib/git-hooks/check-lib.sh lib/git-hooks/install.mjs lib/git-hooks/common.mjs lib/git-hooks/manifest.mjs lib/git-hooks/retirement.mjs lib/git-hooks/detection.mjs lib/git-hooks/dispatcher.mjs lib/git-hooks/remote.mjs lib/git-hooks/machine.mjs lib/git-hooks/refresh.mjs lib/git-hooks/check-lib.sh lib/resolve-convention-pattern.sh plugins/guardrails/hooks/resolve-convention-pattern.sh .lefthook/* plugins/guardrails/hooks/*.sh plugins/guardrails/lib/*/*.sh plugins/code-tidying/scripts/comment-settings.sh plugins/code-tidying/lib/parse-concern-value.sh plugins/code-tidying/lib/resolve-convention-home.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG CLAUDECODE AI_AGENT

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOP="$(cd "$HERE/../.." && pwd)"
WORK="$(mktemp -d)" || exit 2
trap 'rm -rf "$WORK"' EXIT
export GIT_CONFIG_GLOBAL="$WORK/no-global" GIT_CONFIG_NOSYSTEM=1

PASS=0
FAIL=0
expect() {
  if [[ "$2" == "$3" ]]; then
    echo "ok: $1"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $1: want [$2] got [$3]" >&2
    FAIL=$((FAIL + 1))
  fi
}

CMD_BASH='(^|[;&|(){!`]|\$\()[[:space:]]*((then|do|else|if|elif|while|until|exec|env|time|xargs|nohup|command|feed|[[:alnum:]_]+=[^[:space:]]*)[[:space:]]+)*bash([[:space:]]|;|\)|$)'

matching_lines() {
  grep -naE -- "$1" "$2" | sed -E '/^1:/d; /^[0-9]+:[[:space:]]*#/d; s/^([0-9]+):/\1: /'
}
bash_commands() { matching_lines "$CMD_BASH" "$1"; }

printf '%s\n' '#!/bin/sh' 'x=$(bash y)' '  feed bash "$f"' 'exec bash z' '  ROOT="$r" bash "$g" |' \
  '*) bash w ;;' 'if bash v; then :; fi' '# bash in a comment' 'echo "run: bash y"' \
  'echo "skip only while bash is missing"' '[ -x "$d/bash" ]' '"$BASH" y' >"$WORK/sample"
expect "the command pattern catches bash run by name, and only that" \
  $'2: x=$(bash y)\n3:   feed bash "$f"\n4: exec bash z\n5:   ROOT="$r" bash "$g" |\n6: *) bash w ;;\n7: if bash v; then :; fi' \
  "$(bash_commands "$WORK/sample")"

sh_only() {
  expect "$1: line 1 is #!/bin/sh" "#!/bin/sh" "$(head -n 1 "$2")"
  expect "$1: names bash as no command" "" "$(bash_commands "$2")"
}

entry_scripts() {
  node -e 'for (const e of JSON.parse(require("fs").readFileSync(process.argv[1], "utf8")).entries) console.log(e.script)' "$1"
}

ASSEMBLED_TOP="$TOP"
if [[ -f "$TOP/scripts/ensure-assembled-plugins.sh" ]] &&
  bash "$TOP/scripts/ensure-assembled-plugins.sh" --should-use 2>/dev/null; then
  bash "$TOP/scripts/ensure-assembled-plugins.sh" --all >/dev/null || exit 2
  ASSEMBLED_TOP="$TOP/$(bash "$TOP/scripts/ensure-assembled-plugins.sh" --print-root)"
fi
entries=0
for manifest in "$ASSEMBLED_TOP"/plugins/*/git-hooks/entries.json; do
  dir="${manifest%/entries.json}"
  while IFS= read -r script; do
    entries=$((entries + 1))
    sh_only "entry ${dir#"$ASSEMBLED_TOP"/}/$script" "$dir/$script"
  done < <(entry_scripts "$manifest")
done
expect "every plugin's entries were read" yes "$( ((entries >= 12)) && echo yes)"

sh_only "check lib" "$HERE/check-lib.sh"
for lib in "$ASSEMBLED_TOP"/plugins/*/lib/git-hooks/check-lib.sh; do
  sh_only "check lib copy ${lib#"$ASSEMBLED_TOP"/}" "$lib"
done
lib_parts=("$HERE"/{standards-check-lib,missing-tool}.sh "$ASSEMBLED_TOP"/plugins/*/lib/git-hooks/{standards-check-lib,missing-tool}.sh)
for lib in "${lib_parts[@]}"; do
  expect "${lib#"$ASSEMBLED_TOP"/}: names bash as no command" "" "$(bash_commands "$lib")"
done
sh_only "convention resolver" "$TOP/lib/resolve-convention-pattern.sh"
sh_only "convention resolver copy" "$ASSEMBLED_TOP/plugins/guardrails/hooks/resolve-convention-pattern.sh"
for wrapper in "$TOP"/.lefthook/*/*.sh; do
  sh_only "lefthook remote wrapper ${wrapper#"$TOP"/}" "$wrapper"
done

NEWER_THAN_BASH_3_2='(declare|local|typeset)[[:space:]]+-[[:alpha:]]*[An]|(^|[^[:alnum:]_])(mapfile|readarray|coproc)([[:space:]]|$)|\$\{[!#]?[[:alpha:]_][[:alnum:]_]*(\[[^]]*\])?(\^|,)|\$\{[[:alpha:]_][[:alnum:]_]*(\[[^]]*\])?@[QEPAaKkUuL]\}|\|&|&>>|;;&|;&[[:space:]]*$|\[\[[[:space:]]+-v[[:space:]]|wait[[:space:]]+-n|\$\{[[:alpha:]_][[:alnum:]_]*\[-[0-9]+\]\}|shopt[[:space:]]+-s[[:space:]]+(globstar|lastpipe|autocd|dirspell|checkjobs|direxpand|globasciiranges)|\$\{?(EPOCHSECONDS|EPOCHREALTIME|BASHPID)|%\([^)]*\)T|\{-?[0-9]+\.\.-?[0-9]+\.\.-?[0-9]+\}'

bash4_syntax() { matching_lines "$NEWER_THAN_BASH_3_2" "$1"; }

printf '%s\n' '#!/bin/sh' 'declare -A m' 'local -n ref=x' 'mapfile -t a <f' 'echo "${x,,}"' 'echo "${x^}"' \
  'echo "${x@Q}"' 'cmd |& tee' 'cmd &>>log' '  a) x ;;&' '[[ -v name ]]' 'wait -n' 'echo "${a[-1]}"' \
  'shopt -s globstar' 'echo $EPOCHSECONDS' "printf '%(%F)T'" 'echo {1..9..2}' \
  '# declare -A in a comment' 'local -a list=()' 'echo "${#x}" "${x:-d}" "${x%,*}" "${!x}"' \
  'read -r -d "" f' 'cmd >&2 && x' 'echo {1..9}' 'local IFS=,' >"$WORK/sample4"
expect "the bash 4 pattern catches syntax newer than bash 3.2, and only that" \
  "$(printf '%s\n' '2: declare -A m' '3: local -n ref=x' '4: mapfile -t a <f' '5: echo "${x,,}"' '6: echo "${x^}"' \
    '7: echo "${x@Q}"' '8: cmd |& tee' '9: cmd &>>log' '10:   a) x ;;&' '11: [[ -v name ]]' '12: wait -n' \
    '13: echo "${a[-1]}"' '14: shopt -s globstar' '15: echo $EPOCHSECONDS' "16: printf '%(%F)T'" '17: echo {1..9..2}')" \
  "$(bash4_syntax "$WORK/sample4")"

entry_shell_assets() {
  TOP_DIR="$ASSEMBLED_TOP" node --input-type=module -e '
    import { readdirSync, readFileSync, existsSync } from "node:fs";
    const top = process.env.TOP_DIR;
    for (const p of readdirSync(`${top}/plugins`).sort()) {
      const m = `${top}/plugins/${p}/git-hooks/entries.json`;
      if (!existsSync(m)) continue;
      const seen = new Set();
      for (const e of JSON.parse(readFileSync(m, "utf8")).entries) {
        const files = [`git-hooks/${e.script}`, ...(e.assets ?? []).filter((a) => a.endsWith(".sh"))];
        for (const f of files) {
          if (seen.has(f)) continue;
          seen.add(f);
          console.log(`plugins/${p}/${f}\t${top}/plugins/${p}/${f}`);
        }
      }
    }'
}

KNOWN_FAILING_SCANS=" plugins/bash-format/git-hooks/shfmt-rewrite.sh:bash plugins/guardrails/lib/path-detection/hardcoded-path-patterns.sh:bash4 plugins/guardrails/hooks/run-guards.sh:bash4 plugins/guardrails/hooks/hook-json.sh:bash4 plugins/guardrails/hooks/hook-path.sh:bash4 plugins/guardrails/hooks/cli-flag-verify.sh:bash4 plugins/guardrails/hooks/skill-reference-verify.sh:bash4 plugins/guardrails/hooks/stale-path-verify.sh:bash4 plugins/guardrails/lib/verification/verify-cli-flag.sh:bash plugins/guardrails/lib/verification/verify-cli-flag.sh:bash4 "
scan() {
  local label="$1" kind="$2" text="$3" what="$4"
  if [[ "$KNOWN_FAILING_SCANS" == *" $label:$kind "* ]]; then
    expect "$label: still $what, as the known list says" yes "$([[ -n "$text" ]] && echo yes)"
  else
    expect "$label: $what: none" "" "$text"
  fi
}
shell_files=0
while IFS=$'\t' read -r label path; do
  shell_files=$((shell_files + 1))
  scan "$label" bash "$(bash_commands "$path")" "names bash as a command"
  scan "$label" bash4 "$(bash4_syntax "$path")" "uses syntax newer than bash 3.2"
done < <(entry_shell_assets)
expect "every entry's shell assets were read" yes "$( ((shell_files > entries)) && echo yes)"
for lib in "$HERE/check-lib.sh" "$ASSEMBLED_TOP"/plugins/*/lib/git-hooks/check-lib.sh "${lib_parts[@]}"; do
  expect "${lib#"$ASSEMBLED_TOP"/}: no syntax newer than bash 3.2" "" "$(bash4_syntax "$lib")"
done

remotes=0
for remote in "$TOP"/plugins/*/git-hooks/lefthook-remote.yml; do
  [[ -f "$remote" ]] || continue
  remotes=$((remotes + 1))
  scripts="$(grep -cE '^[[:space:]]*script:' "$remote")"
  expect "${remote#"$TOP"/}: the lefthook remote runs every script with sh" "$scripts|0" \
    "$(grep -cE '^[[:space:]]*runner:[[:space:]]*sh[[:space:]]*$' "$remote")|$(grep -E '^[[:space:]]*runner:' "$remote" | grep -cvE 'runner:[[:space:]]*sh[[:space:]]*$')"
done
expect "every plugin's lefthook remote was read" yes "$( ((remotes >= 2)) && echo yes)"

INSTALL_MJS="$HERE/install.mjs" node --input-type=module -e '
  import { pathToFileURL } from "node:url";
  const { DISPATCHER } = await import(pathToFileURL(process.env.INSTALL_MJS).href);
  process.stdout.write(DISPATCHER);
' >"$WORK/dispatcher"
expect "the dispatcher was read from install.mjs" yes "$(grep -q 'checks-dispatcher' "$WORK/dispatcher" && echo yes)"
sh_only "plain dispatcher" "$WORK/dispatcher"
expect "the dispatcher runs each entry with sh" yes "$(grep -qF 'feed sh "$base/$rel"' "$WORK/dispatcher" && echo yes)"

mkdir -p "$WORK/outside" "$WORK/probe" "$WORK/Windows/System32" "$WORK/c/WINDOWS/system32" \
  "$WORK/good" "$WORK/tools" "$WORK/as-sh"
export GIT_CEILING_DIRECTORIES="$WORK"
cp "$HERE"/{check-lib,standards-check-lib,missing-tool}.sh "$HERE"/*.awk "$WORK/probe/"
cat >"$WORK/probe/probe.sh" <<'EOF'
#!/bin/sh
case "$0" in */*) here="${0%/*}" ;; *) here=. ;; esac
lib="$here/check-lib.sh"
. "$lib" || exit 1
case ":$SHELLOPTS:" in *:posix:*) mode=posix ;; *) mode=bash ;; esac
printf '%s|%s|%s|%s\n' "$BASH" "$*" "$mode" "$CHECKS_CHILD_BASH"
EOF
cat >"$WORK/child.sh" <<'EOF'
case ":$SHELLOPTS:" in *:posix:*) mode=posix ;; *) mode=bash ;; esac
printf '%s|%s|%s\n' "$mode" "$BASH" "$*"
EOF
for fake in "$WORK/Windows/System32/bash" "$WORK/c/WINDOWS/system32/bash"; do
  printf '#!/bin/sh\necho wsl\n' >"$fake"
  chmod +x "$fake"
done
ln -s "$BASH" "$WORK/good/bash"
ln -s "$BASH" "$WORK/as-sh/sh"
ln -s "$(command -v git)" "$WORK/tools/git"
ln -s "$(command -v tr)" "$WORK/tools/tr"
SYS32="$WORK/c/WINDOWS/system32:$WORK/Windows/System32"
AS_SH="$WORK/as-sh/sh"

expect "bash named sh starts in POSIX mode, so it stands in for a sh that is bash" "posix|$AS_SH|" \
  "$(cd "$WORK/outside" && PATH="$SYS32:$WORK/good" "$AS_SH" "$WORK/child.sh")"
out="$(cd "$WORK/outside" && PATH="$SYS32:$WORK/good" "$AS_SH" "$WORK/probe/probe.sh" a b 2>&1)"
expect "bash started as sh: POSIX mode goes off, and children get the bash on PATH outside System32" \
  "0:$AS_SH|a b|bash|$WORK/good/bash" "$?:$out"
out="$(cd "$WORK/outside" && PATH="$SYS32:$WORK/tools" "$AS_SH" "$WORK/probe/probe.sh" a b 2>&1)"
expect "bash started as sh, no bash outside System32: it goes on with POSIX mode off" \
  "0:$AS_SH|a b|bash|" "$?:$out"

run_child() {
  (cd "$WORK/outside" && PATH="$1" "$AS_SH" -c 'lib="$1" && . "$lib" && checks_bash_run "$2" c d' x \
    "$WORK/probe/check-lib.sh" "$WORK/child.sh" 2>&1)
}
expect "checks_bash_run starts the child under the bash on PATH outside System32" \
  "bash|$WORK/good/bash|c d" "$(run_child "$SYS32:$WORK/good")"
expect "checks_bash_run with no bash outside System32: the child turns POSIX mode off" \
  "bash|$AS_SH|c d" "$(run_child "$SYS32:$WORK/tools")"

if ! DASH="$(command -v dash)"; then
  echo "SKIP: dash not on PATH -- the cases that run entries under a sh other than bash are skipped"
  echo "sh-entries: $PASS passed, $FAIL failed"
  ((FAIL == 0))
  exit
fi

for manifest in "$ASSEMBLED_TOP"/plugins/*/git-hooks/entries.json; do
  dir="${manifest%/entries.json}"
  while IFS= read -r script; do
    out="$(cd "$WORK/outside" && "$DASH" "$dir/$script" --worktree 2>&1)"
    expect "dash runs ${dir#"$ASSEMBLED_TOP"/}/$script outside a repository" "0:" "$?:$out"
  done < <(entry_scripts "$manifest")
done

if [[ -f "$TOP/.lefthook/remote-entry.sh" ]]; then
  RF="$WORK/remote-fixture"
  mkdir -p "$RF/.lefthook" "$RF/scripts/plugin-bundles.d" "$RF/lib/git-hooks" "$RF/plugins/demo/git-hooks"
  cp "$TOP/.lefthook/remote-entry.sh" "$RF/.lefthook/remote-entry.sh"
  cp "$HERE/check-lib.sh" "$HERE/standards-check-lib.sh" "$HERE/missing-tool.sh" "$HERE"/*.awk "$RF/lib/git-hooks/"
  printf 'lib/git-hooks/check-lib.sh plugins/other/lib/git-hooks/check-lib.sh\n' >"$RF/scripts/plugin-bundles.d/a-other.txt"
  printf 'lib/git-hooks/check-lib.sh plugins/demo/lib/git-hooks/check-lib.sh\n' >"$RF/scripts/plugin-bundles.d/b-demo.txt"
  printf 'lib/git-hooks/check-lib.sh lib/git-hooks/%s\n' standards-check-lib.sh missing-tool.sh changed-ranges.awk nul-blob-paths.awk >"$RF/scripts/plugin-bundle-parts.txt"
  cat >"$RF/plugins/demo/git-hooks/a.sh" <<'EOF'
#!/bin/sh
here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
lib="$here/../lib/git-hooks/check-lib.sh"
. "$lib"
printf 'ok-a:%s\n' "$(basename -- "$(dirname -- "$(dirname -- "$here")")")"
EOF
  cat >"$RF/plugins/demo/git-hooks/b.sh" <<'EOF'
#!/bin/sh
here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
lib="$here/../lib/git-hooks/check-lib.sh"
. "$lib"
printf 'ok-b\n'
EOF
  chmod +x "$RF/plugins/demo/git-hooks/a.sh" "$RF/plugins/demo/git-hooks/b.sh"
  git init -q -b main "$RF"
  git -C "$RF" add -A
  git -C "$RF" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q -m init --no-verify
  rf_sha1="$(git -C "$RF" rev-parse HEAD)"

  out="$(cd "$WORK/outside" && "$DASH" "$RF/.lefthook/remote-entry.sh" pre-commit demo-remote-a "$RF/plugins/demo/git-hooks/a.sh" 2>&1)"
  expect "remote-entry.sh assembles zero-copy plugin under dash into HEAD-keyed cache" "0:ok-a:plugins" "$?:$out"
  expect "remote-entry.sh caches assembled plugin under .dist/remote-hooks/<sha>" "yes" \
    "$([[ -f "$RF/.dist/remote-hooks/$rf_sha1/plugins/demo/lib/git-hooks/check-lib.sh" && -f "$RF/.dist/remote-hooks/$rf_sha1/plugins/demo/lib/git-hooks/missing-tool.sh" ]] && echo yes)"

  out="$(cd "$WORK/outside" && GIT_DIR="$WORK/outside/.git" "$DASH" "$RF/.lefthook/remote-entry.sh" pre-commit demo-remote-a "$RF/plugins/demo/git-hooks/a.sh" 2>&1)"
  expect "remote-entry.sh ignores inherited GIT_DIR and reuses HEAD-keyed cache" "0:ok-a:plugins" "$?:$out"

  printf '# v2\n' >>"$RF/plugins/demo/git-hooks/a.sh"
  git -C "$RF" add plugins/demo/git-hooks/a.sh
  git -C "$RF" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q -m v2 --no-verify
  rf_sha2="$(git -C "$RF" rev-parse HEAD)"
  (cd "$WORK/outside" && "$DASH" "$RF/.lefthook/remote-entry.sh" pre-commit demo-remote-a "$RF/plugins/demo/git-hooks/a.sh") >"$WORK/par-a.out" 2>&1 &
  pid_a=$!
  (cd "$WORK/outside" && "$DASH" "$RF/.lefthook/remote-entry.sh" pre-commit demo-remote-b "$RF/plugins/demo/git-hooks/b.sh") >"$WORK/par-b.out" 2>&1 &
  pid_b=$!
  wait "$pid_a"
  rc_a=$?
  wait "$pid_b"
  rc_b=$?
  expect "remote-entry.sh rebuilds on new HEAD and handles parallel jobs cleanly" "0:ok-a:plugins|0:ok-b|yes" \
    "$rc_a:$(cat "$WORK/par-a.out")|$rc_b:$(cat "$WORK/par-b.out")|$([[ -f "$RF/.dist/remote-hooks/$rf_sha2/plugins/demo/lib/git-hooks/check-lib.sh" ]] && echo yes)"

  mkdir -p "$WORK/outside/.git/info/lefthook-remotes" "$WORK/nogit-bin"
  ln -s "$RF" "$WORK/outside/.git/info/lefthook-remotes/plugins"
  cat >"$WORK/nogit-bin/git" <<'EOF'
#!/bin/sh
echo "UNEXPECTED_GIT_CALL" >&2
exit 99
EOF
  chmod +x "$WORK/nogit-bin/git"
  out="$(cd "$WORK/outside" && PATH="$WORK/nogit-bin:$PATH" "$DASH" "$WORK/outside/.git/info/lefthook-remotes/plugins/.lefthook/remote-entry.sh" pre-commit demo-remote-a "$WORK/outside/.git/info/lefthook-remotes/plugins/plugins/demo/git-hooks/a.sh" 2>&1)"
  expect "remote-entry.sh lefthook-remotes cache hit runs with zero git spawns" "0:ok-a:plugins" "$?:$out"
fi

out="$(cd "$WORK/outside" && PATH="$SYS32:$WORK/good" "$DASH" "$WORK/probe/probe.sh" a b 2>&1)"
expect "under dash, the probe reruns under the first bash on PATH outside System32" \
  "0:$WORK/good/bash|a b|bash|$WORK/good/bash" "$?:$out"

probe_run() {
  local path="$1"
  shift
  RUN_OUT="$(cd "$WORK/outside" && env "PATH=$path" "$@" "$DASH" "$WORK/probe/probe.sh" 2>"$WORK/err")"
  RUN_EXIT=$?
  RUN_ERR="$(cat "$WORK/err")"
}
has_err() { grep -q -- "$1" <<<"$RUN_ERR" && echo yes || echo no; }
probe_run "$SYS32:$WORK/tools"
expect "no bash outside System32, a person: a notice, exit 0, and System32's bash never runs" "0||yes" \
  "$RUN_EXIT|$RUN_OUT|$(has_err '^NOTICE: bash missing')"
probe_run "$SYS32:$WORK/tools" CLAUDECODE=1
expect "no bash outside System32, an agent: FAIL with the skip line, exit 1" "1||yes|yes" \
  "$RUN_EXIT|$RUN_OUT|$(has_err '^FAIL: bash missing')|$(has_err 'checks.skipmissing=bash')"
probe_run "$SYS32:$WORK/tools" CLAUDECODE=1 GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=checks.skipmissing "GIT_CONFIG_VALUE_0=jq, bash"
expect "checks.skipmissing names bash: SKIPPED, exit 0" "0||yes" \
  "$RUN_EXIT|$RUN_OUT|$(has_err '^SKIPPED: bash (missing)')"

if TIMEOUT="$(command -v timeout)"; then
  mkdir -p "$WORK/notbash"
  ln -s "$DASH" "$WORK/notbash/bash"
  probe_run "$WORK/notbash:$WORK/tools" "$TIMEOUT" 20
  expect "a bash that is not bash is rerun once, then bash counts as missing" "0||yes" \
    "$RUN_EXIT|$RUN_OUT|$(has_err '^NOTICE: bash missing')"
else
  echo "SKIP: timeout not on PATH -- the rerun-once case is skipped"
fi

echo "sh-entries: $PASS passed, $FAIL failed"
((FAIL == 0))
