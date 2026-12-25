#!/usr/bin/env bash
# test-scope: plugins/guardrails/hooks/block-dangerous-git.sh plugins/guardrails/hooks/dangerous-git-printed-shell.sh plugins/guardrails/hooks/printed-shell.sh
# test-scope: plugins/guardrails/hooks/command-lex.sh plugins/guardrails/hooks/block-root-delete-target-interp-lex.sh plugins/guardrails/hooks/block-root-delete-target-state.sh
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf -- "${TEST_TMPDIR:?}"' EXIT
# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
jq_crlf_free
# shellcheck disable=SC2034 # false-positive: read by guard_invoke in guardrails-test-helpers.sh
GUARD_UNDER_TEST="$HOOK_DIR/block-dangerous-git.sh"

run() { expect_both "$1" "$3" --command "$2" --cwd "$HOOK_DIR"; }

run "printed: echo into sh (blocked)" "echo 'git push --force' | sh" 2
run "printed: printf into sh (blocked)" "printf '%s' 'git push --force' | sh" 2
run "printed: zsh print into sh (blocked)" "print 'git push --force' | sh" 2
run "printed: print -l prints a line per word (blocked)" "print -l ls 'git push --force' | zsh" 2
run "printed: print -f formats like printf (blocked)" "print -f '%s\n' 'git push --force' | zsh" 2
run "printed: a variable into sh (blocked)" "o='git push --force'; echo \$o | sh" 2
run "printed: a braced, exported variable into sh (blocked)" "export o='git push --force'; echo \"\${o}\" | sh" 2
run "printed: a variable added to with += (blocked)" "o='git push'; o+=' --force'; echo \$o | sh" 2
run "printed: a variable as a printf argument (blocked)" "o='git push'; printf '%s --force\n' \"\$o\" | sh" 2
run "printed: an escape echo may expand (blocked)" "echo 'true\ngit push --force' | sh" 2
run "printed: a heredoc through cat (blocked)" $'cat <<\'E\' | sh\ngit push --force\nE' 2
run "printed: into a shell behind sudo (blocked)" "echo 'git push --force' | sudo -u root bash -s" 2
run "printed: into source /dev/stdin (blocked)" "echo 'git push --force' | source /dev/stdin" 2
run "printed: inside bash -c (blocked)" "bash -c \"echo 'git push --force' | sh\"" 2
run "printed: a python heredoc (blocked)" $'python3 - <<\'E\' | bash\nprint(\'git push --force\')\nE' 2
run "printed: a python string bound to a name (blocked)" $'python3 - <<\'E\' | bash\nx = "git push --force"\nprint(x)\nE' 2
run "printed: one line of a python string that is no shell program (blocked)" \
  $'python3 - <<\'E\' | bash\nprint("""echo it\'s\ngit push --force\n""")\nE' 2
run "printed: python -c (blocked)" "python3 -c 'print(\"git push --force\")' | sh" 2
run "printed: node -e (blocked)" "node -e 'console.log(\"git push --force\")' | sh" 2
run "printed: perl -e (blocked)" "perl -e 'print qq(git push --force)' | sh" 2
run "printed: ruby -e (blocked)" "ruby -e 'puts \"git push --force\"' | sh" 2
run "printed: a program with more strings than are read (blocked)" \
  "python3 -c '$(printf 'print("git status %s");' {1..33})' | sh" 2
assert_contains "printed: the too-long refusal says so" "$GUARD_ERR" "prints into a shell is too long to check"
run "printed: an assignment alone after an echo keeps the check going (blocked)" \
  "echo start; X=1; git push --force 2>&1 | jq ." 2
run "printed: an assignment alone after an echo (allowed)" "echo start; X=1; git status | jq ." 0
run "printed: a quote closed by the variable (blocked)" "x=\"'; git push --force #'\"; echo \"echo '\$x\" | sh" 2
run "printed: an option from a variable (blocked)" "o=--force; echo \"git push \$o\" | sh" 2
run "printed: a harmless option from a variable (allowed)" "o=--short; echo \"git status \$o\" | sh" 0
run "printed: a harmless command into sh (allowed)" "echo 'ls' | sh" 0
run "printed: a harmless git command into sh (allowed)" "echo 'git status' | sh" 0
run "printed: a harmless program into sh (allowed)" "python3 -c 'print(\"git status\")' | sh" 0
run "printed: into jq (allowed)" "printf '%s' \"\$x\" | jq ." 0
run "printed: a variable with no shell behind it (allowed)" "o='git push --force'; echo \$o" 0
run "printed: a variable into grep (allowed)" "o='git push --force'; echo \$o | grep push" 0
run "printed: the variable was set again (allowed)" "o='git push --force'; o=ls; echo \$o | sh" 0
run "printed: a program with no shell behind it (allowed)" "python3 -c 'print(\"git push --force\")'" 0
run "printed: into a shell that runs a script file (allowed)" "echo 'git push --force' | bash script.sh" 0
run "printed: into a shell that reads a file (allowed)" "echo 'git push --force' | sh < script.sh" 0
run "printed: into a file (allowed)" "echo 'git push --force' > notes.txt | sh" 0
run "printed: a program that hides the command (not covered, allowed)" \
  "python3 -c 'import os; getattr(os, \"sys\" + \"tem\")(\"git \" + \"push --force\")' | sh" 0
run "printed: before the last command of a group (not covered, allowed)" "{ echo 'git push --force'; echo done; } | sh" 0

report
