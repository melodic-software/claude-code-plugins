#!/usr/bin/env bash

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT
# shellcheck source=block-root-delete-target-fixtures.sh
source "$HOOK_DIR/block-root-delete-target-fixtures.sh"

while IFS='~' read -r rdt_want rdt_cwd rdt_name rdt_cmd; do
  [[ "$rdt_cwd" != @ ]] || rdt_cwd="$RDT_TOP"
  printf -v rdt_cmd '%b' "$rdt_cmd"
  expect_both "folder of a relative delete: $rdt_name" "$rdt_want" --cwd "$rdt_cwd" --command "$rdt_cmd"
done <<'LIST'
0~@~a subshell that has ended~(cd /; ls); rm -rf out
0~@~a cd chained to the delete~cd /; cd /tmp/x && rm -rf b
0~/~a cd chained to the delete, from the root~cd /tmp/x && rm -rf b
0~@~a cd that ends the shell when it fails~cd /; cd /tmp/x || exit 1; rm -rf b
0~@~a cd whose failure block ends the shell~cd /; cd /tmp/x || { echo no; exit 1; }; rm -rf b
0~@~a cd as the condition~cd /; if cd /tmp/x; then rm -rf b; fi
0~@~a group chained to the delete~cd /; { cd /tmp/x && ls; } && rm -rf b
0~@~a substitution that has ended~x=$(cd / && ls); rm -rf out
0~@~a subshell before a loop~(cd /; ls); for d in a b; do rm -rf out; done
0~@~a subshell inside a loop that has ended~for d in a b; do (cd /; ls); done; rm -rf out
0~@~a subshell in a child shell~bash -c '(cd /; ls); rm -rf out'
0~@~a subshell before a program on stdin~(cd /; ls); bash <<'E'\nrm -rf out\nE
0~@~a subshell before Python on stdin~(cd /; ls); python3 - <<'E'\nimport shutil; shutil.rmtree("out")\nE
0~@~a subshell whose glob names no single folder~(cd rdt-none?; ls); rm -rf out
2~@~a plain sequence~cd /; rm -rf etc
2~@~a chain that ends before the delete~cd / && ls; rm -rf etc
2~@~a delete inside the subshell~(cd /; rm -rf etc)
2~@~a subshell inside the subshell~(cd /; (cd /tmp/x && ls); rm -rf etc)
2~@~a delete inside the substitution~x=$(cd / && rm -rf etc)
2~/~a cd that can fail~cd /tmp/x; rm -rf etc
2~@~a cd that can fail, then a chain~cd /; cd /tmp/x || echo no; rm -rf etc
2~@~a delete that runs when the cd fails~cd /; cd /tmp/x || rm -rf etc
2~/~a negated cd~! cd /tmp/x && rm -rf etc
2~@~a cd in the background~cd /; cd /tmp/x & rm -rf etc
2~@~a second cd in the chain~cd /tmp/x && cd / && rm -rf etc
2~@~a group~{ cd /; }; rm -rf etc
2~@~a branch~if true; then cd /; fi; rm -rf etc
2~@~a case that falls through~case x in x) cd / ;& y) rm -rf etc ;; esac
2~@~the last command of a pipeline, which zsh runs in the shell~ls | cd /; rm -rf etc
2~@~the other branch of a loop that runs again~for i in 1 2; do if a; then cd /; else rm -rf etc; fi; done
2~@~a loop that has ended~for i in 1 2; do cd /; done; rm -rf etc
2~@~eval in the chain~cd /tmp/x && eval "cd /" && rm -rf etc
2~@~a function in the chain~f() { cd /; }; cd /tmp/x && f && rm -rf etc
2~@~a function named cd~cd() { command cd /; }; cd /tmp/x && rm -rf etc
2~@~a substitution that runs in the shell~cd /tmp/x && ${ cd /; } && rm -rf etc
2~@~an exit that bash refuses~cd / || exit 1 2; rm -rf etc
2~@~an exit whose redirection can fail~cd /; cd /tmp/x || exit 1 >/rdt-none/f; rm -rf etc
2~/~a cd in a child process~env cd /tmp/x && rm -rf etc
2~/~a pushd that only edits the stack~pushd -n /tmp/x && rm -rf etc
2~/~the zsh form that replaces a part of the path~cd /tmp /x && rm -rf etc
2~@~a glob that names no single folder~cd rdt-none? && rm -rf out
2~@~a program on stdin after a cd~cd /; bash <<'E'\nrm -rf etc\nE
2~@~Python on stdin after a cd~cd /; python3 - <<'E'\nimport shutil; shutil.rmtree("etc")\nE
2~@~an arithmetic command in the chain~cd /; ((i)) && ls; rm -rf etc
LIST

rdt_long=""
for ((rdt_i = 0; rdt_i < 300; rdt_i++)); do rdt_long+="true; "; done
expect_both 'folder of a relative delete: too many commands to follow counts every folder' 2 "${RDT_CWD[@]}" \
  --command "${rdt_long}(cd /; ls); rm -rf out"

rdt_finish
