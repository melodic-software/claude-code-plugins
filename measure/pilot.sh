#!/usr/bin/env bash
set -euo pipefail
standards="${RUNNER_TEMP:?}/timing-standards"
git clone -q --depth 1 --branch feat/command-timing https://github.com/melodic-software/standards "$standards"
timing="$standards/components/command-timing"
sed -i "s/\"pairs\": [0-9]*/\"pairs\": ${PAIRS:?}/" "$standards/components/check-defaults/check-defaults.json"
sed -i 's/  return JSON.parse(stdout).results;/  process.stdout.write("RAW " + JSON.stringify(JSON.parse(stdout).results.map((r) => Math.round(r.summary.time_wall_clock.median * 1000))) + "\\n");\n&/' "$timing/compare-times.mjs"
nproc
npm install --global --no-audit --no-fund "lefthook@$(node -p 'JSON.parse(fs.readFileSync(process.argv[1], "utf8")).devDependencies.lefthook' "$standards/package.json")"
bash "$timing/time-git-hooks.sh" "$RUNNER_TEMP/trees" "$PWD" HEAD HEAD || echo "exit $?"
