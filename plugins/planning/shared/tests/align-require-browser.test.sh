#!/usr/bin/env bash
# test-scope: plugins/planning/shared/tests/align-run.sh plugins/planning/shared/tests/align.js plugins/planning/shared/tests/browser_harness.js
set -u
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "${tmp:?}"' EXIT
cp "$here/align-run.sh" "$tmp/"
pass=0 failed=0
check() {
  if [[ $2 == "$3" ]]; then
    pass=$((pass + 1))
    echo "PASS $1"
  else
    failed=$((failed + 1))
    echo "FAIL $1 (exit $3, wanted $2)"
  fi
}
run() { env -u CI "$@" "$BASH" "$tmp/align-run.sh" a >/dev/null 2>&1; }

mkdir -p "$tmp/bare"
ln -s "$BASH" "$tmp/bare/bash"
skip_line() {
  PATH="$tmp/bare" "$node" -e '
    const Module = require("node:module");
    const load = Module._load;
    const stub = { chromium: { launch: () => Promise.reject(new Error("stub")) } };
    Module._load = (name, ...rest) => {
      if (!/^playwright/.test(name)) return load(name, ...rest);
      if (process.argv[2] === "no-browser") return stub;
      throw new Error("not installed");
    };
    void require(process.argv[1]).launchBrowser("align.js");
  ' "$here/browser_harness.js" "$1"
}
node=$(command -v node)
skips=("$(skip_line no-playwright)" "$(skip_line no-browser)")
rc=0
[[ ${skips[0]} == "SKIP: align.js needs playwright-core"* ]] || rc=1
check "without playwright-core, the harness prints a SKIP line" 0 "$rc"
rc=0
[[ ${skips[1]} == "SKIP: no Chromium to launch (stub)" ]] || rc=1
check "without a browser, the harness prints a SKIP line" 0 "$rc"

for line in "${skips[@]}"; do
  echo "console.log(\"$line\");" >"$tmp/align.js"
  run
  check "'$line' skips green on a local run" 0 $?
  run CI=true
  check "'$line' fails under CI=true" 1 $?
done

echo 'console.log("PASS 3 / 3");' >"$tmp/align.js"
run CI=true
check "a run that passed passes under CI=true" 0 $?

echo 'console.log("PASS 2 / 3");' >"$tmp/align.js"
run CI=true
check "a partial pass fails under CI=true" 1 $?

nodeless="$tmp/bin"
mkdir -p "$nodeless"
ln -s "$(command -v dirname)" "$nodeless/dirname"
run PATH="$nodeless"
check "a missing node skips green on a local run" 0 $?
run PATH="$nodeless" CI=true
check "a missing node fails under CI=true" 1 $?

echo "align-require-browser: $pass passed, $failed failed"
((failed == 0))
