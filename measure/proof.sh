#!/usr/bin/env bash
set -euo pipefail
npm install --global --no-audit --no-fund lefthook@2.3.3
git config user.name Fixture
git config user.email fixture@noreply.github.com
git config advice.detachedHead false
start="$(git rev-parse HEAD)"
declare -A commits=(["0"]="$start")
for seconds in 0.3 0.5 1; do
  git checkout -q "$start"
  printf 'rc: ./slow-hooks.sh\n' >>lefthook.yml
  cat >slow-hooks.sh <<EOF
case "\$0" in
  *pre-commit | *pre-push) sleep $seconds ;;
esac
EOF
  git add lefthook.yml slow-hooks.sh
  git commit -q -m "test: wait $seconds s in the hooks"
  commits["$seconds"]="$(git rev-parse HEAD)"
done
git checkout -q "$start"
mapfile -t arms < <(printf '%s\n' 0 0 0 0 0.3 0.3 0.5 1 | shuf)
for index in "${!arms[@]}"; do
  seconds="${arms[index]}"
  echo "ARM planted $seconds"
  bash measure/tool/command-timing/time-git-hooks.sh "${RUNNER_TEMP:?}/trees-$index" "$PWD" "$start" "${commits[$seconds]}" 2>&1 || echo "STATUS $?"
  rm -rf "$RUNNER_TEMP/trees-$index"
done
