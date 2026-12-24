#!/usr/bin/env bash

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT
# shellcheck source=block-root-delete-target-fixtures.sh
source "$HOOK_DIR/block-root-delete-target-fixtures.sh"

rdt_span='`rm (x)`'
rdt_py() {
  expect_both "python: $1" "$2" "${RDT_CWD[@]}" --command "python3 -I - <<'E'"$'\n'"$3"$'\n'E
}
rdt_js() {
  expect_both "node: $1" "$2" "${RDT_CWD[@]}" --command "node - <<'E'"$'\n'"$3"$'\n'E
}

rdt_py 'a string that holds an unparsable span is allowed' 0 "s = \"$rdt_span\""$'\nprint(s)'
rdt_py 'the same after safe imports is allowed' 0 $'import json, re as r, os.path\nfrom pathlib import Path\nr.sub("a", "b", "c")\n'"p = \"$rdt_span\""$'\nPath("x").write_text(p)'
rdt_py 'the same beside re.compile and __name__ is allowed' 0 $'import re\nx = re.compile("a")\nif __name__ == "__main__":\n  print('"\"$rdt_span\")"
rdt_py 'the same in a comment is allowed' 0 "# see $rdt_span"$'\nprint(1)'
for rdt_tail in '{a,b}' 'a[1]' 'a*' 'a | b' 'a >b' '$x' 'via sh' 'r""m'; do
  rdt_py "a span that goes on with $rdt_tail is allowed" 0 "print(\"\`the form check (x) $rdt_tail\`\")"
done
rdt_py 'an unclosed backtick before prose is allowed' 0 $'s = """a ` rm (x)\nmore (text)"""\nprint(s)'
rdt_py 'an em dash in the text is allowed' 0 $'print("a \xe2\x80\x94 '"$rdt_span\")"
rdt_js 'a string that holds an unparsable span is allowed' 0 "const s = \"$rdt_span\";"$'\nconsole.log(s);'
rdt_js 'a template literal of the same text is allowed' 0 "const s = $rdt_span;"$'\nconsole.log(s);'
rdt_js 'the same after safe modules is allowed' 0 $'const fs = require("node:fs");\nimport path from \'path\';\n'"fs.writeFileSync(process.argv[2], \"$rdt_span\");"

rdt_many=""
for ((rdt_i = 0; rdt_i < 40; rdt_i++)); do rdt_many+="$rdt_span $rdt_i "; done
rdt_py 'more unparsable spans than the guard reads blocks' 2 "print(\"$rdt_many\")"
rdt_py 'a root delete after more unparsable spans than the guard reads blocks' 2 "print(\"$rdt_many\")"$'\nimport shutil\nshutil.rmtree("/")'
rdt_many=""
for ((rdt_i = 0; rdt_i < 40; rdt_i++)); do rdt_many+=$'rm (x)\n'; done
rdt_py 'more unparsable lines than the guard reads blocks' 2 "print(\"\"\"\`${rdt_many:0:98}\` \`${rdt_many:0:98}\` \`${rdt_many:0:98}\`\"\"\")"
rdt_py 'a span that parses as a root delete blocks' 2 'print("`rm -rf /`")'
rdt_py 'a root delete on one line of an unparsable span blocks' 2 $'print("""`rm -rf /\nrm (x)`""")'
rdt_py 'a root delete after an unparsable span blocks' 2 "print(\"$rdt_span \`rm -rf /\`\")"
rdt_py 'rmtree of the root beside the span blocks' 2 $'import shutil\nshutil.rmtree("/")\n'"print(\"$rdt_span\")"
rdt_py 'a dollar-paren span keeps the refusal' 2 'print("$(rm (x))")'
while IFS= read -r rdt_line; do
  printf -v rdt_body '%b' "$rdt_line"
  rdt_py "refused, a shell or code may run: $rdt_line" 2 "s = \"$rdt_span\""$'\n'"$rdt_body"
done <<'EOF'
import os\nos.system(s)
import os\nos.popen(s)
import os as o\nf = o.system\nf(s)
from os import system as f\nf(s)
from os import (\n  system as f)\nf(s)
import os; os.execvp("sh", ["sh", "-c", s])
import os\nos.posix_spawn("/bin/sh", ["sh", "-c", s], {})
import subprocess\nsubprocess.run(s, shell=True)
import json, subprocess as p\np.run(s, shell=True)
from subprocess import run\nrun(s, shell=True)
import asyncio\nasyncio.run(asyncio.create_subprocess_shell(s))
import pty\npty.spawn(["sh", "-c", s])
import mytool\nmytool.go(s)
from . import mytool\nmytool.go(s)
x = 1; import mytool\nmytool.go(s)
from mytool \\\nimport os
from json import (os)\nos.system(s)
if x: import mytool\nmytool.go(s)
exec(s)
eval(s)
compile(s, "x", "exec")
__import__("os").popen(s)
import os\ngetattr(os, "sys" + "tem")(s)
import os\nos.__dict__["sys" + "tem"](s)
import sys\nsys.modules["o" + "s"]
import sys\nsys._getframe().f_builtins
import shutil\nshutil.os.system(s)
import os\nfrom fractions import operator\noperator.attrgetter("sys" + "tem")(os)(s)
import os\nfrom fractions import operator as o\no.methodcaller("sys" + "tem", s)(os)
import os\nfrom collections import _itemgetter, _operator as o\no.attrgetter("sys" + "tem")(os)(s)
import os\nos.\xef\xbd\x93ystem(s)
EOF
while IFS= read -r rdt_line; do
  rdt_js "refused, a shell or code may run: $rdt_line" 2 "const s = \"$rdt_span\";"$'\n'"$rdt_line"
done <<'EOF'
require("child_process").execSync(s);
const { execSync } = require("node:child_process"); execSync(s);
import { spawn } from "child_process"; spawn("sh", ["-c", s]);
import("child_process").then((c) => c.exec(s));
eval(s);
new Function(s)();
(() => 1).constructor(s)();
(() => 1)["constr" + "uctor"](s)();
const { ["constr" + "uctor"]: F } = () => 1; F(s)();
const f = require("assert")["constr" + "uctor"](s)(); f;
process.exit["constr" + "uctor"](s)();
import p from "path"; p["join"]["constr" + "uctor"](s)();
(() => 1).\u0063onstructor(s)();
require("vm").runInThisContext(s);
require("./tool.js")(s);
require("child_" + "process");
const r = require; r("x")(s);
process.mainModule.require("x")(s);
process.binding("spawn_sync");
globalThis["ev" + "al"](s);
module.require("x")(s);
EOF

expect_both 'bash with a quoted here-doc and a root delete blocks' 2 "${RDT_CWD[@]}" --command $'bash <<\'E\'\nrm -rf /\nE'
expect_both 'bash with a quoted here-doc and the span blocks' 2 "${RDT_CWD[@]}" --command "bash <<'E'"$'\n'"echo \"$rdt_span\""$'\nE'
expect_both 'python with an unquoted delimiter and a backticked root delete blocks' 2 "${RDT_CWD[@]}" \
  --command $'python3 - <<E\nprint("`rm -rf /`")\nE'
expect_both 'python with an unquoted delimiter and the span blocks' 2 "${RDT_CWD[@]}" \
  --command $'python3 - <<E\n'"print(\"$rdt_span\")"$'\nE'
expect_both 'perl with a backticked root delete blocks' 2 "${RDT_CWD[@]}" --command $'perl - <<\'E\'\nprint `rm -rf /`;\nE'
expect_both 'ruby with a backticked root delete blocks' 2 "${RDT_CWD[@]}" --command $'ruby - <<\'E\'\nputs `rm -rf /`\nE'
expect_both 'perl with the span blocks' 2 "${RDT_CWD[@]}" --command $'perl - <<\'E\'\n'"print $rdt_span;"$'\nE'
expect_both 'ruby with the span blocks' 2 "${RDT_CWD[@]}" --command $'ruby - <<\'E\'\n'"puts $rdt_span"$'\nE'
expect_both 'cat writing the span to a file blocks' 2 "${RDT_CWD[@]}" --command $'cat > x.md <<\'E\'\n'"$rdt_span"$'\nE'
expect_both 'python piped into sh with the span blocks' 2 "${RDT_CWD[@]}" --command $'python3 - <<\'E\' | sh\n'"print(\"$rdt_span\")"$'\nE'

rdt_finish
