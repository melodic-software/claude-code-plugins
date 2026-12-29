#!/usr/bin/env bash
set -uo pipefail
standards=${STANDARDS_DIR:?}
standards=${standards//\\//}
base=$(git rev-parse HEAD)
git config user.name fixture
git config user.email fixture@noreply.github.com
git update-ref refs/remotes/origin/main "$base"
git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
rows() { awk -v n="$1" -v f="$2" 'BEGIN { for (i = 1; i <= n; i++) printf f "\n", i, i }'; }
for n in 120 10000; do
  git checkout -q --detach "$base"
  mkdir -p fx/image
  {
    echo '#!/usr/bin/env bash'
    rows "$n" 'echo "value %d of %d"'
  } >fx/one.sh
  rows "$n" 'key_%d = "item-%d"' >fx/thirteen.toml
  {
    echo 'FROM scratch'
    rows "$n" 'LABEL item%d="entry-%d"'
  } >fx/image/Dockerfile
  {
    echo 'items:'
    rows "$n" '  - "value %d of %d"'
  } >fx/eleven.yml
  git add fx
  git -c core.autocrlf=false commit -q -m "fixture $n"
  line="refs/heads/x $(git rev-parse HEAD) refs/heads/x 0000000000000000000000000000000000000000"
  for run in 1 2; do
    echo "== $n lines, run $run"
    time (printf '%s\n' "$line" | bash "$standards/components/lefthook/lib/pre-push-preflight.sh" origin "$(git remote get-url origin)")
  done
  echo "== $n lines, trace"
  printf '%s\n' "$line" | PS4='+ $EPOCHREALTIME ' bash -x "$standards/components/lefthook/lib/pre-push-preflight.sh" origin "$(git remote get-url origin)" 2>&1 | grep -E '^\++ [0-9]+\.[0-9]+ (git|mktemp|rm|sed|awk|.*gh-preflight|cat|\(\(|trap|cd|unset|readarray)|preflight check|\[(pass|fail|skip)\]' | cut -c1-200
done
exit 0
