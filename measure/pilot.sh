#!/usr/bin/env bash
set -euo pipefail
standards="${RUNNER_TEMP:?}/timing-standards"
git clone -q --depth 1 --branch feat/command-timing https://github.com/melodic-software/standards "$standards"
timing="$standards/components/command-timing"
node measure/patch.mjs "$timing" "${PAIRS:?}"
nproc
npm install --global --no-audit --no-fund "lefthook@$(node -p 'JSON.parse(fs.readFileSync(process.argv[1], "utf8")).devDependencies.lefthook' "$standards/package.json")"
bash "$timing/time-git-hooks.sh" "$RUNNER_TEMP/trees" "$PWD" HEAD HEAD || echo "exit $?"
git -C "$RUNNER_TEMP/trees/base" push --dry-run origin HEAD:refs/heads/hook-timing || echo "exit $?"
