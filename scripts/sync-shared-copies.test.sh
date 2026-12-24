#!/usr/bin/env bash
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"
# shellcheck source=lib/fixture-tree.sh
. "$SELF_DIR/lib/fixture-tree.sh"

root=""
outside=""
tools=""
cleanup_tmp() {
  [[ -n "$tools" && -d "$tools" ]] && chmod -R u+w "$tools"
  rm -rf -- ${outside:+"$outside"} ${tools:+"$tools"}
}
trap cleanup_tmp EXIT
HEADER_JS='// GENERATED from lib/esc.mjs by scripts/sync-shared-copies.sh. Do not edit this copy:'

fixture() {
  fixture_tree::build root --sut sync-shared-copies.sh --label shared-copies || exit 2
  mkdir -p "$root/lib" "$root/plugins/alpha/.claude-plugin" "$root/plugins/beta/.claude-plugin"
  printf 'export const esc = (s) => String(s);\n' >"$root/lib/esc.mjs"
  printf '{"name":"alpha","version":"0.1.0"}\n' >"$root/plugins/alpha/.claude-plugin/plugin.json"
  printf '{"name":"beta","version":"0.1.0"}\n' >"$root/plugins/beta/.claude-plugin/plugin.json"
  printf '# comment line\nlib/esc.mjs plugins/alpha/lib/esc.mjs\nlib/esc.mjs plugins/beta/lib/esc.mjs  # trailing\n' \
    >"$root/scripts/shared-copies.txt"
}

run() { (cd "$root" && bash scripts/sync-shared-copies.sh "$@" 2>&1); }

expect() {
  if [[ "$3" -eq "$2" ]]; then pass "$1"; else bad "$1" "want exit $2, got $3: $4"; fi
}

fixture
out="$(run)"
expect "regen exits 0" 0 $? "$out"
want="$HEADER_JS"$'\n''// edit the canonical source, then rerun the script.'$'\n''export const esc = (s) => String(s);'
for copy in plugins/alpha/lib/esc.mjs plugins/beta/lib/esc.mjs; do
  if [[ "$(cat "$root/$copy")" == "$want" ]]; then
    pass "regen generates $copy as header plus canonical"
  else
    bad "regen generates $copy as header plus canonical" "got: $(cat "$root/$copy")"
  fi
done

git_init_test_repo "$root" >/dev/null || exit 2
git -C "$root" add -A && git -C "$root" commit -qm base
out="$(run)"
if [[ -z "$(git -C "$root" status --porcelain)" && -z "$out" ]]; then
  pass "a second regen changes nothing"
else
  bad "a second regen changes nothing" "status: $(git -C "$root" status --porcelain) out: $out"
fi

out="$(run --check)"
expect "--check passes when every copy is generated" 0 $? "$out"

printf '// hand edit\n' >>"$root/plugins/beta/lib/esc.mjs"
before="$(cat "$root/plugins/beta/lib/esc.mjs")"
out="$(run --check)"
expect "--check fails on a hand-edited copy" 1 $? "$out"
LAST_OUTPUT="$out"
assert_output_contains "--check names the drifted copy" "DRIFT: plugins/beta/lib/esc.mjs"
if [[ "$(cat "$root/plugins/beta/lib/esc.mjs")" == "$before" && "$out" != *alpha* ]]; then
  pass "--check leaves the drifted copy as it found it"
else
  bad "--check leaves the drifted copy as it found it" "copy rewritten or alpha reported"
fi
mv "$root/plugins/beta/lib/esc.mjs" "$root/beta-copy"
out="$(run --check)"
expect "--check fails on a missing copy" 1 $? "$out"
LAST_OUTPUT="$out"
assert_output_contains "--check names the missing copy" "DRIFT: plugins/beta/lib/esc.mjs differs"
mv "$root/beta-copy" "$root/plugins/beta/lib/esc.mjs"
git -C "$root" checkout -q -- .

printf 'export const esc = (s) => String(s ?? "");\n' >"$root/lib/esc.mjs"
out="$(run --check)"
expect "--check fails when the canonical changed without a regen" 1 $? "$out"

base="$(git -C "$root" rev-parse HEAD)"
run >/dev/null
out="$(run --check-bump "$base")"
expect "--check-bump fails when a carrier did not bump" 1 $? "$out"
LAST_OUTPUT="$out"
assert_output_contains "--check-bump names the stale manifest" "STALE VERSION: lib/esc.mjs or its copy plugins/alpha/lib/esc.mjs changed vs $base but plugins/alpha/.claude-plugin/plugin.json"
assert_output_contains "--check-bump gives the sync-only CHANGELOG entry" "Shared \`esc.mjs\` synced"
printf '{"name":"alpha","version":"0.1.1"}\n' >"$root/plugins/alpha/.claude-plugin/plugin.json"
out="$(run --check-bump "$base")"
expect "--check-bump still fails while one carrier is unbumped" 1 $? "$out"
printf '{"name":"beta","version":"0.1.1"}\n' >"$root/plugins/beta/.claude-plugin/plugin.json"
out="$(run --check-bump "$base")"
expect "--check-bump passes once every carrier bumped" 0 $? "$out"
git -C "$root" checkout -q -- .
out="$(run --check-bump "$base")"
expect "--check-bump passes when no canonical changed" 0 $? "$out"
touch -t 200301010000 "$root/lib/esc.mjs"
out="$(GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=diff.autoRefreshIndex GIT_CONFIG_VALUE_0=false run --check-bump "$base")"
expect "--check-bump ignores a canonical whose timestamp alone changed" 0 $? "$out"
out="$(run --check-bump no-such-ref)"
expect "--check-bump rejects a base that does not resolve" 2 $? "$out"

mkdir -p "$root/plugins/gamma/.claude-plugin"
printf '{"name":"gamma","version":"0.1.0"}\n' >"$root/plugins/gamma/.claude-plugin/plugin.json"
printf 'lib/esc.mjs plugins/gamma/lib/esc.mjs\n' >>"$root/scripts/shared-copies.txt"
printf 'export const esc = (s) => String(s ?? "");\n' >"$root/lib/esc.mjs"
printf '{"name":"alpha","version":"0.1.1"}\n' >"$root/plugins/alpha/.claude-plugin/plugin.json"
printf '{"name":"beta","version":"0.1.1"}\n' >"$root/plugins/beta/.claude-plugin/plugin.json"
run >/dev/null
out="$(run --check-bump "$base")"
expect "--check-bump exempts a plugin absent at the base" 0 $? "$out"
if [[ -f "$root/plugins/gamma/lib/esc.mjs" ]]; then
  pass "regen creates a newly registered copy"
else
  bad "regen creates a newly registered copy" "plugins/gamma/lib/esc.mjs missing"
fi

fixture
run >/dev/null
git_init_test_repo "$root" >/dev/null || exit 2
git -C "$root" add -A && git -C "$root" commit -qm base
base="$(git -C "$root" rev-parse HEAD)"
printf '// new header line\n' >>"$root/plugins/alpha/lib/esc.mjs"
out="$(run --check-bump "$base")"
expect "--check-bump fails when only a copy changed" 1 $? "$out"
LAST_OUTPUT="$out"
assert_output_contains "--check-bump names the changed copy" "its copy plugins/alpha/lib/esc.mjs changed"
cp "$root/scripts/shared-copies.txt" "$root/registry.keep"
sed "s|^lib/esc|lib//esc|" "$root/registry.keep" >"$root/scripts/shared-copies.txt"
out="$(run --check-bump "$base")"
expect "--check-bump reads a registry path with a doubled slash" 1 $? "$out"
mv "$root/registry.keep" "$root/scripts/shared-copies.txt"

mkdir -p "$root/.changes/alpha" "$root/.changes/beta"
for name in alpha beta; do
  printf -- '---\nbump: patch\n---\n\n### Fixed\n\n- Shared esc.mjs synced.\n' >"$root/.changes/$name/sync-esc-0123abcd.md"
done
git -C "$root" add -A
printf 'alpha\n' >"$root/scripts/fragment-plugins.txt"
printf 'export const esc = (s) => String(s ?? "");\n' >"$root/lib/esc.mjs"
run >/dev/null
out="$(run --check-bump "$base")"
expect "--check-bump still fails for a legacy carrier that has only a fragment" 1 $? "$out"
LAST_OUTPUT="$out"
assert_output_contains "--check-bump names the legacy carrier" "its copy plugins/beta/lib/esc.mjs changed"
if [[ "$out" != *"plugins/alpha/lib/esc.mjs changed"* ]]; then
  pass "--check-bump accepts a fragment-mode carrier's patch fragment as its bump"
else
  bad "--check-bump accepts a fragment-mode carrier's patch fragment as its bump" "$out"
fi
if [[ "$out" == *"Bump the version of every carrying plugin"* && "$out" != *"new-changelog-fragment.sh"* ]]; then
  pass "--check-bump tells only a legacy carrier to bump its version"
else
  bad "--check-bump tells only a legacy carrier to bump its version" "$out"
fi

git -C "$root" rm -q --cached .changes/alpha/sync-esc-0123abcd.md
rm "$root/.changes/alpha/sync-esc-0123abcd.md"
out="$(run --check-bump "$base")"
expect "--check-bump fails for a fragment-mode carrier with no fragment" 1 $? "$out"
LAST_OUTPUT="$out"
assert_output_contains "--check-bump names the fragment-mode carrier" "plugins/alpha/lib/esc.mjs changed vs $base but alpha, in fragment mode, has no fragment for it"
assert_output_contains "--check-bump gives one --carriers-of command when every fragment-mode carrier is stale" "scripts/new-changelog-fragment.sh --stdin --carriers-of lib/esc.mjs patch <<'EOF'"
assert_output_contains "--check-bump gives the fragment body" "- Shared \`esc.mjs\` synced where this plugin carries it (<link to the change>)."
if [[ "$out" != *"no other change to this plugin"* ]]; then
  pass "--check-bump fragment body does not claim no other change"
else
  bad "--check-bump fragment body does not claim no other change" "$out"
fi
assert_output_contains "--check-bump closes with the fragment instruction" "Add a patch fragment for every carrying plugin in fragment mode"
if [[ "$out" != *"plugins/alpha/.claude-plugin/plugin.json is still"* ]]; then
  pass "--check-bump does not tell a fragment-mode carrier to bump its manifest"
else
  bad "--check-bump does not tell a fragment-mode carrier to bump its manifest" "$out"
fi

printf 'alpha\nbeta\n' >"$root/scripts/fragment-plugins.txt"
out="$(run --check-bump "$base")"
expect "--check-bump fails while one fragment-mode carrier lacks a fragment" 1 $? "$out"
LAST_OUTPUT="$out"
assert_output_contains "--check-bump lists only the stale carrier" "scripts/new-changelog-fragment.sh --stdin alpha patch <<'EOF'"
if [[ "$out" != *"--carriers-of"* && "$out" != *"but beta, in fragment mode"* ]]; then
  pass "--check-bump does not ask the carrier with a fragment for another"
else
  bad "--check-bump does not ask the carrier with a fragment for another" "$out"
fi

git -C "$root" checkout -q -- lib/esc.mjs plugins
git -C "$root" rm -q -r --cached .changes
rm -rf "$root/.changes"
printf '// new header line\n' >>"$root/plugins/alpha/lib/esc.mjs"
out="$(run --check-bump "$base")"
expect "--check-bump fails when only a fragment-mode carrier's copy changed" 1 $? "$out"
LAST_OUTPUT="$out"
assert_output_contains "--check-bump lists the one carrier whose copy changed" "scripts/new-changelog-fragment.sh --stdin alpha patch <<'EOF'"

fixture
run >/dev/null
git_init_test_repo "$root" >/dev/null || exit 2
git -C "$root" add -A && git -C "$root" commit -qm base
fork="$(git -C "$root" rev-parse HEAD)"
git -C "$root" checkout -q -b feature
printf 'unrelated\n' >"$root/notes.txt"
git -C "$root" add -A && git -C "$root" commit -qm "feature: unrelated change"
git -C "$root" checkout -q "$fork"
git -C "$root" checkout -q -b main-ahead
printf 'export const esc = (s) => String(s ?? "");\n' >"$root/lib/esc.mjs"
run >/dev/null
git -C "$root" add -A && git -C "$root" commit -qm "main: sync esc"
git -C "$root" checkout -q feature
out="$(run --check-bump main-ahead)"
expect "--check-bump passes a branch behind its base that changed no shared file" 0 $? "$out"

printf 'export const esc = (s) => String(s) + "";\n' >"$root/lib/esc.mjs"
run >/dev/null
out="$(run --check-bump main-ahead)"
expect "--check-bump fails a branch behind its base that changed a shared file itself" 1 $? "$out"
LAST_OUTPUT="$out"
assert_output_contains "--check-bump names the stale carrier of the branch's own change" "STALE VERSION: lib/esc.mjs or its copy plugins/alpha/lib/esc.mjs changed vs main-ahead"

fixture
printf '#!/usr/bin/env bash\necho hi\n' >"$root/lib/tool.sh"
printf 'lib/tool.sh plugins/alpha/scripts/tool.sh\n' >"$root/scripts/shared-copies.txt"
run >/dev/null
chmod +x "$root/lib/tool.sh"
out="$(run --check)"
expect "--check fails when a copy lacks the canonical's executable bit" 1 $? "$out"
LAST_OUTPUT="$out"
assert_output_contains "--check names the executable bit" "different executable bit"
run >/dev/null
if [[ -x "$root/plugins/alpha/scripts/tool.sh" ]]; then
  pass "regen gives an existing copy the canonical's executable bit"
else
  bad "regen gives an existing copy the canonical's executable bit" "not executable"
fi
chmod -x "$root/lib/tool.sh"
run >/dev/null
if [[ ! -x "$root/plugins/alpha/scripts/tool.sh" ]]; then
  pass "regen removes the executable bit the canonical dropped"
else
  bad "regen removes the executable bit the canonical dropped" "still executable"
fi

fixture
mkdir -p "$root/lib"
printf '#!/usr/bin/env bash\necho hi\n' >"$root/lib/tool.sh"
chmod +x "$root/lib/tool.sh"
printf 'lib/tool.sh plugins/alpha/scripts/tool.sh\n' >"$root/scripts/shared-copies.txt"
run >/dev/null
first="$(sed -n 1p "$root/plugins/alpha/scripts/tool.sh")"
second="$(sed -n 2p "$root/plugins/alpha/scripts/tool.sh")"
if [[ "$first" == '#!/usr/bin/env bash' && "$second" == '# GENERATED from lib/tool.sh by scripts/sync-shared-copies.sh. Do not edit this copy:' ]]; then
  pass "a shell copy keeps its shebang first and takes a # header"
else
  bad "a shell copy keeps its shebang first and takes a # header" "line1=$first line2=$second"
fi
if [[ -x "$root/plugins/alpha/scripts/tool.sh" ]]; then
  pass "a new copy takes the canonical's executable bit"
else
  bad "a new copy takes the canonical's executable bit" "not executable"
fi

fixture
printf '# Title\n\nbody\n' >"$root/lib/plain.md"
printf -- '---\nkey: 1.0.0\n---\n\n# Title\n' >"$root/lib/front.md"
printf 'lib/plain.md plugins/alpha/ref/plain.md\nlib/front.md plugins/alpha/ref/front.md\n' >"$root/scripts/shared-copies.txt"
run >/dev/null
want=$'<!-- GENERATED from lib/plain.md by scripts/sync-shared-copies.sh. Do not edit this copy:\nedit the canonical source, then rerun the script. -->\n\n# Title\n\nbody'
if [[ "$(cat "$root/plugins/alpha/ref/plain.md")" == "$want" ]]; then
  pass "a Markdown copy without frontmatter opens with the header comment"
else
  bad "a Markdown copy without frontmatter opens with the header comment" "got: $(cat "$root/plugins/alpha/ref/plain.md")"
fi
want=$'---\nkey: 1.0.0\n---\n\n<!-- GENERATED from lib/front.md by scripts/sync-shared-copies.sh. Do not edit this copy:\nedit the canonical source, then rerun the script. -->\n\n# Title'
if [[ "$(cat "$root/plugins/alpha/ref/front.md")" == "$want" ]]; then
  pass "a Markdown copy keeps its frontmatter first and takes the header after it"
else
  bad "a Markdown copy keeps its frontmatter first and takes the header after it" "got: $(cat "$root/plugins/alpha/ref/front.md")"
fi
out="$(run --check)"
expect "--check passes on generated Markdown copies" 0 $? "$out"

fixture
printf '{\n  "a": 1\n}\n' >"$root/lib/data.json"
printf 'lib/data.json plugins/alpha/ref/data.json\n' >"$root/scripts/shared-copies.txt"
run >/dev/null
if cmp -s "$root/lib/data.json" "$root/plugins/alpha/ref/data.json"; then
  pass "a JSON copy is byte-identical to its canonical"
else
  bad "a JSON copy is byte-identical to its canonical" "got: $(cat "$root/plugins/alpha/ref/data.json")"
fi
out="$(run --check)"
expect "--check passes on a generated JSON copy" 0 $? "$out"
printf '{\n  "a": 2\n}\n' >"$root/plugins/alpha/ref/data.json"
out="$(run --check)"
expect "--check fails on an edited JSON copy" 1 $? "$out"

fixture
printf '<!doctype html>\n<html lang="en">\n</html>\n' >"$root/lib/page.html"
printf '<html lang="en">\n</html>\n' >"$root/lib/bare.html"
printf 'lib/page.html plugins/alpha/ref/page.html\nlib/bare.html plugins/alpha/ref/bare.html\n' >"$root/scripts/shared-copies.txt"
run >/dev/null
want=$'<!doctype html>\n<!-- GENERATED from lib/page.html by scripts/sync-shared-copies.sh. Do not edit this copy:\nedit the canonical source, then rerun the script. -->\n<html lang="en">\n</html>'
if [[ "$(cat "$root/plugins/alpha/ref/page.html")" == "$want" ]]; then
  pass "an HTML copy keeps its doctype first and takes the header after it"
else
  bad "an HTML copy keeps its doctype first and takes the header after it" "got: $(cat "$root/plugins/alpha/ref/page.html")"
fi
want=$'<!-- GENERATED from lib/bare.html by scripts/sync-shared-copies.sh. Do not edit this copy:\nedit the canonical source, then rerun the script. -->\n<html lang="en">\n</html>'
if [[ "$(cat "$root/plugins/alpha/ref/bare.html")" == "$want" ]]; then
  pass "an HTML copy without a doctype opens with the header comment"
else
  bad "an HTML copy without a doctype opens with the header comment" "got: $(cat "$root/plugins/alpha/ref/bare.html")"
fi
out="$(run --check)"
expect "--check passes on generated HTML copies" 0 $? "$out"

fixture
printf 'body { color: red; }\n' >"$root/lib/style.css"
printf 'lib/style.css plugins/alpha/ref/style.css\n' >"$root/scripts/shared-copies.txt"
run >/dev/null
want=$'/* GENERATED from lib/style.css by scripts/sync-shared-copies.sh. Do not edit this copy:\n   edit the canonical source, then rerun the script. */\nbody { color: red; }'
if [[ "$(cat "$root/plugins/alpha/ref/style.css")" == "$want" ]]; then
  pass "a CSS copy opens with a block-comment header"
else
  bad "a CSS copy opens with a block-comment header" "got: $(cat "$root/plugins/alpha/ref/style.css")"
fi
out="$(run --check)"
expect "--check passes on a generated CSS copy" 0 $? "$out"

fixture
printf 'NAME=value\n' >"$root/lib/data.env"
printf 'lib/data.env plugins/alpha/hooks/data.env\n' >"$root/scripts/shared-copies.txt"
run >/dev/null
want=$'# GENERATED from lib/data.env by scripts/sync-shared-copies.sh. Do not edit this copy:\n# edit the canonical source, then rerun the script.\nNAME=value'
if [[ "$(cat "$root/plugins/alpha/hooks/data.env")" == "$want" ]]; then
  pass "an env-file copy opens with a # header"
else
  bad "an env-file copy opens with a # header" "got: $(cat "$root/plugins/alpha/hooks/data.env" 2>&1)"
fi
out="$(run --check)"
expect "--check passes on a generated env-file copy" 0 $? "$out"

fixture
printf 'id: x\n' >"$root/lib/adapter.yaml"
printf 'lib/adapter.yaml plugins/alpha/adapters/adapter.yaml\n' >"$root/scripts/shared-copies.txt"
run >/dev/null
want=$'# GENERATED from lib/adapter.yaml by scripts/sync-shared-copies.sh. Do not edit this copy:\n# edit the canonical source, then rerun the script.\nid: x'
if [[ "$(cat "$root/plugins/alpha/adapters/adapter.yaml")" == "$want" ]]; then
  pass "a YAML copy opens with a # header"
else
  bad "a YAML copy opens with a # header" "got: $(cat "$root/plugins/alpha/adapters/adapter.yaml" 2>&1)"
fi
out="$(run --check)"
expect "--check passes on a generated YAML copy" 0 $? "$out"

fixture
printf 'lib/b.sh plugins/beta/hooks/b.sh\n' >>"$root/scripts/shared-copies.txt"
printf 'echo b\n' >"$root/lib/b.sh"
out="$(run --print-manifest)"
want=$'src\tlib/esc.mjs\ncopy\tplugins/alpha/lib/esc.mjs\ncopy\tplugins/beta/lib/esc.mjs\nsrc\tlib/b.sh\ncopy\tplugins/beta/hooks/b.sh'
if [[ "$out" == "$want" ]]; then
  pass "--print-manifest emits a src line then its copies, per canonical"
else
  bad "--print-manifest emits a src line then its copies, per canonical" "got: $out"
fi

reject() {
  fixture
  if [[ -n "${4:-}" ]]; then
    mkdir -p "$root/${4%/*}" && printf 'x\n' >"$root/$4"
  fi
  printf '%s\n' "$3" >>"$root/scripts/shared-copies.txt"
  out="$(run --check)"
  expect "$1" 2 $? "$out"
  LAST_OUTPUT="$out"
  assert_output_contains "$1, with the reason" "$2"
}
reject "a line with one path is rejected" "want '<canonical> <copy>'" "lib/esc.mjs"
reject "a line with three paths is rejected" "want '<canonical> <copy>'" \
  "lib/esc.mjs plugins/alpha/a.mjs plugins/beta/b.mjs"
reject "a missing canonical is rejected" "canonical lib/nope.mjs does not exist" \
  "lib/nope.mjs plugins/alpha/lib/nope.mjs"
reject "a copy outside a plugin is rejected" "is not inside a plugin" "lib/esc.mjs scripts/esc.mjs"
reject "a copy registered twice is rejected" "registered twice" "lib/esc.mjs plugins/alpha/lib/esc.mjs"
reject "a canonical registered as a copy is rejected" "both a canonical and a copy" \
  "plugins/alpha/lib/esc.mjs plugins/gamma/lib/esc.mjs" plugins/alpha/lib/esc.mjs
reject "an extension with no known comment syntax is rejected" "no comment syntax known" \
  "lib/data.toml plugins/alpha/data.toml" lib/data.toml

fixture
out="$(run --bogus)"
expect "an unknown flag exits 2" 2 $? "$out"

reject "a copy with a .. segment is rejected" "not a path inside the checkout" \
  "lib/esc.mjs plugins/alpha/../../escape.mjs"
reject "an absolute canonical is rejected" "not a path inside the checkout" \
  "$root/lib/esc.mjs plugins/alpha/lib/abs.mjs"
outside="$(mktemp -d)" || exit 2
printf 'secret\n' >"$outside/secret.sh"
fixture
ln -s "$outside" "$root/plugins/alpha/out"
printf 'lib/esc.mjs plugins/alpha/out/esc.mjs\n' >>"$root/scripts/shared-copies.txt"
out="$(run)"
expect "a copy under a symbolic link is rejected" 2 $? "$out"
if [[ ! -e "$outside/esc.mjs" ]]; then
  pass "a copy under a symbolic link writes nothing outside the checkout"
else
  bad "a copy under a symbolic link writes nothing outside the checkout" "wrote $outside/esc.mjs"
fi
fixture
ln -s "$outside/secret.sh" "$root/lib/secret.sh"
printf 'lib/secret.sh plugins/alpha/lib/secret.sh\n' >>"$root/scripts/shared-copies.txt"
out="$(run)"
expect "a canonical that is a symbolic link is rejected" 2 $? "$out"
if [[ ! -e "$root/plugins/alpha/lib/secret.sh" ]]; then
  pass "a symbolic-link canonical is not copied into a plugin"
else
  bad "a symbolic-link canonical is not copied into a plugin" "copied it"
fi
fixture
printf 'outside-secret-line\n' >"$outside/registry.txt"
rm "$root/scripts/shared-copies.txt"
ln -s "$outside/registry.txt" "$root/scripts/shared-copies.txt"
out="$(run --check)"
expect "a registry that is a symbolic link is rejected" 2 $? "$out"
if [[ "$out" != *outside-secret-line* ]]; then
  pass "a symbolic-link registry's contents are not printed"
else
  bad "a symbolic-link registry's contents are not printed" "$out"
fi
rm -rf "$outside"

fixture
git_init_test_repo "$root" >/dev/null || exit 2
git -C "$root" add -A && git -C "$root" commit -qm base
cwd_tree="$root"
fixture
git_init_test_repo "$root" >/dev/null || exit 2
git -C "$root" add -A && git -C "$root" commit -qm base
own() { (cd "$cwd_tree" && bash "$root/scripts/sync-shared-copies.sh" "$@" 2>&1); }
out="$(own)"
expect "a checkout's own script run from another checkout exits 0" 0 $? "$out"
if [[ -f "$root/plugins/alpha/lib/esc.mjs" && -f "$root/plugins/beta/lib/esc.mjs" ]]; then
  pass "a checkout's own script writes its own checkout's copies"
else
  bad "a checkout's own script writes its own checkout's copies" "out: $out"
fi
if [[ -z "$(git -C "$cwd_tree" status --porcelain)" ]]; then
  pass "a checkout's own script leaves the caller's checkout unchanged"
else
  bad "a checkout's own script leaves the caller's checkout unchanged" "$(git -C "$cwd_tree" status --porcelain)"
fi
printf '// hand edit\n' >>"$root/plugins/beta/lib/esc.mjs"
out="$(own --check)"
expect "--check from another checkout's cwd checks the script's own checkout" 1 $? "$out"
LAST_OUTPUT="$out"
assert_output_contains "--check from another checkout's cwd names the own checkout's drift" "DRIFT: plugins/beta/lib/esc.mjs"
own >/dev/null
git -C "$root" add -A && git -C "$root" commit -qm synced
base="$(git -C "$root" rev-parse HEAD)"
printf 'export const esc = (s) => String(s ?? "");\n' >"$root/lib/esc.mjs"
own >/dev/null
out="$(own --check-bump "$base")"
expect "--check-bump from another checkout's cwd checks the script's own checkout" 1 $? "$out"
LAST_OUTPUT="$out"
assert_output_contains "--check-bump from another checkout's cwd names the own checkout's stale carrier" \
  "STALE VERSION: lib/esc.mjs or its copy plugins/alpha/lib/esc.mjs changed vs $base"

fixture
git_init_test_repo "$root" >/dev/null || exit 2
git -C "$root" add -A && git -C "$root" commit -qm base
tools="$(mktemp -d)" || exit 2
cp -R "$root/scripts" "$tools/scripts"
chmod -R a-w "$tools"
tools_before="$(find "$tools" | sort)"
ext() { (cd "$root" && bash "$tools/scripts/sync-shared-copies.sh" "$@" 2>&1); }
out="$(ext)"
expect "an outside copy regenerates the checkout's copies" 0 $? "$out"
if [[ -f "$root/plugins/alpha/lib/esc.mjs" && -f "$root/plugins/beta/lib/esc.mjs" ]]; then
  pass "an outside copy writes the registered copies into the checkout"
else
  bad "an outside copy writes the registered copies into the checkout" "out: $out"
fi
if [[ "$(find "$tools" | sort)" == "$tools_before" ]]; then
  pass "an outside copy leaves its own directory untouched"
else
  bad "an outside copy leaves its own directory untouched" "$(find "$tools" | sort)"
fi
out="$(ext --check)"
expect "an outside copy runs --check" 0 $? "$out"
out="$(ext --print-manifest)"
expect "an outside copy runs --print-manifest" 0 $? "$out"
out="$(ext --check-bump HEAD)"
expect "an outside copy refuses --check-bump" 2 $? "$out"
LAST_OUTPUT="$out"
assert_output_contains "an outside copy refuses --check-bump, with the reason" "refused: --check-bump"
chmod -R u+w "$tools"
rm -rf "$tools"

fixture
git_init_test_repo "$root" >/dev/null || exit 2
git -C "$root" add -A && git -C "$root" commit -qm base
mkdir -p "$root/.lane/verify"
cp -R "$root/scripts" "$root/.lane/verify/scripts"
staged() { (cd "$root" && bash "$root/.lane/verify/scripts/sync-shared-copies.sh" "$@" 2>&1); }
out="$(staged)"
expect "a copy staged inside the checkout regenerates the checkout's copies" 0 $? "$out"
if [[ -f "$root/plugins/alpha/lib/esc.mjs" && -f "$root/plugins/beta/lib/esc.mjs" ]]; then
  pass "a copy staged inside the checkout writes the registered copies into the checkout"
else
  bad "a copy staged inside the checkout writes the registered copies into the checkout" "out: $out"
fi
out="$(staged --check-bump HEAD)"
expect "a copy staged inside the checkout refuses --check-bump" 2 $? "$out"
LAST_OUTPUT="$out"
assert_output_contains "a copy staged inside the checkout refuses --check-bump, with the reason" "refused: --check-bump"

fixture
out="$(run --check-bump HEAD)"
expect "--check-bump outside any work tree exits 2" 2 $? "$out"
LAST_OUTPUT="$out"
assert_output_contains "--check-bump outside any work tree is refused, with the reason" "refused: --check-bump"

fixture_with_registry() {
  fixture_tree::build root --sut sync-shared-copies.sh --label shared-copies-reg || exit 2
  mkdir -p "$root/lib" "$root/plugins/alpha/lib" "$root/plugins/beta/lib" \
    "$root/plugins/alpha/scripts" "$root/plugins/beta/hooks" \
    "$root/plugins/alpha/.claude-plugin" "$root/plugins/beta/.claude-plugin" \
    "$root/plugins/gamma/.claude-plugin"
  printf 'export const esc = (s) => String(s);\n' >"$root/lib/esc.mjs"
  printf '#!/usr/bin/env bash\necho ok\n' >"$root/lib/solo.sh"
  chmod +x "$root/lib/solo.sh"
  printf '{"name":"alpha","version":"0.1.0"}\n' >"$root/plugins/alpha/.claude-plugin/plugin.json"
  printf '{"name":"beta","version":"0.1.0"}\n' >"$root/plugins/beta/.claude-plugin/plugin.json"
  printf '{"name":"gamma","version":"0.1.0"}\n' >"$root/plugins/gamma/.claude-plugin/plugin.json"
  cat >"$root/scripts/shared-copies.txt" <<'EOF'
lib/esc.mjs plugins/alpha/lib/esc.mjs
lib/esc.mjs plugins/beta/lib/esc.mjs
lib/solo.sh plugins/alpha/scripts/solo.sh
lib/solo.sh plugins/beta/hooks/solo.sh
EOF
  cat >"$root/scripts/cross-plugin-source-registry.txt" <<'EOF'
# Registry header comment

# No dedicated check: accepted. Canonical copy: plugins/alpha/evals/custom.yaml.
evals/custom.yaml

# Dedicated check: scripts/sync-shared-copies.sh --check.
# Stale hand-written block that regeneration replaces cleanly.
old/stale.sh
old/stale-second.sh
EOF
}

fixture_with_registry
out="$(run --check)"
expect "--check fails when registry generated block is missing or stale" 1 $? "$out"
LAST_OUTPUT="$out"
assert_output_contains "--check names registry drift" "DRIFT: scripts/cross-plugin-source-registry.txt"

out="$(run)"
expect "regen updates copies and registry exits 0" 0 $? "$out"
reg_text="$(cat "$root/scripts/cross-plugin-source-registry.txt")"
if grep -qx 'evals/custom\.yaml' <<<"$reg_text"; then
  pass "hand-written non-manifest entry preserved"
else
  bad "hand-written non-manifest entry preserved" "evals/custom.yaml missing"
fi
if grep -qE '^old/stale(-second)?\.sh$' <<<"$reg_text"; then
  bad "stale legacy dedicated entries removed" "legacy entry remained"
else
  pass "stale legacy dedicated entries removed"
fi
if grep -qx 'lib/esc\.mjs' <<<"$reg_text"; then
  pass "generated plain rel emitted for >=2 same-rel plugins"
else
  bad "generated plain rel emitted for >=2 same-rel plugins" "plain line lib/esc.mjs missing"
fi
if grep -qx 'lib/esc\.mjs -> plugins/\*/lib/esc\.mjs' <<<"$reg_text"; then
  pass "generated wildcard cluster emitted for >=2 same-rel plugins"
else
  bad "generated wildcard cluster emitted for >=2 same-rel plugins" "wildcard cluster line missing"
fi
if grep -qx 'lib/solo\.sh -> plugins/alpha/scripts/solo\.sh plugins/beta/hooks/solo\.sh' <<<"$reg_text"; then
  pass "generated mixed cluster emitted"
else
  bad "generated mixed cluster emitted" "mixed cluster line missing"
fi
if grep -qx 'scripts/solo\.sh' <<<"$reg_text"; then
  bad "single-plugin rel omitted from plain lines" "scripts/solo.sh emitted"
else
  pass "single-plugin rel omitted from plain lines"
fi

git_init_test_repo "$root" >/dev/null || exit 2
git -C "$root" add -A && git -C "$root" commit -qm base
out="$(run)"
if [[ -z "$(git -C "$root" status --porcelain)" && -z "$out" ]]; then
  pass "registry regen is idempotent"
else
  bad "registry regen is idempotent" "status: $(git -C "$root" status --porcelain) out: $out"
fi

out="$(run --check)"
expect "--check passes once registry is in sync" 0 $? "$out"

printf '# Extra custom\n# No dedicated check: kept. Canonical copy: plugins/beta/evals/other.yaml.\nevals/other.yaml\n' \
  >>"$root/scripts/cross-plugin-source-registry.txt"
out="$(run --check)"
expect "--check ignores hand-written additions outside generated markers" 0 $? "$out"
out="$(run)"
expect "regen preserves trailing hand-written entries" 0 $? "$out"
if grep -qx 'evals/other\.yaml' "$root/scripts/cross-plugin-source-registry.txt"; then
  pass "regen keeps hand-written trailing entry verbatim"
else
  bad "regen keeps hand-written trailing entry verbatim" "missing evals/other.yaml"
fi

awk '!/^lib\/solo\.sh -> /' "$root/scripts/cross-plugin-source-registry.txt" >"$root/scripts/cross-plugin-source-registry.tmp"
mv "$root/scripts/cross-plugin-source-registry.tmp" "$root/scripts/cross-plugin-source-registry.txt"
before_reg="$(cat "$root/scripts/cross-plugin-source-registry.txt")"
out="$(run --check)"
expect "--check fails when a generated manifest line is deleted or drifted" 1 $? "$out"
LAST_OUTPUT="$out"
assert_output_contains "--check reports drifted registry on removed manifest cluster" "DRIFT: scripts/cross-plugin-source-registry.txt"
if [[ "$(cat "$root/scripts/cross-plugin-source-registry.txt")" == "$before_reg" ]]; then
  pass "--check does not rewrite drifted registry"
else
  bad "--check does not rewrite drifted registry" "file was mutated"
fi

run >/dev/null
mkdir -p "$root/plugins/gamma/lib"
printf 'export const unrelated = true;\n' >"$root/plugins/gamma/lib/esc.mjs"
run >/dev/null
if grep -qx 'lib/esc\.mjs' "$root/scripts/cross-plugin-source-registry.txt"; then
  bad "unregistered bespoke file at shared rel suppresses plain drift trap" "lib/esc.mjs was emitted"
else
  pass "unregistered bespoke file at shared rel suppresses plain drift trap"
fi
if grep -q '^lib/esc\.mjs -> ' "$root/scripts/cross-plugin-source-registry.txt"; then
  pass "cluster line still kept when bespoke rel exists"
else
  bad "cluster line still kept when bespoke rel exists" "cluster line missing"
fi
if grep -qx 'lib/esc\.mjs -> plugins/alpha/lib/esc\.mjs plugins/beta/lib/esc\.mjs' "$root/scripts/cross-plugin-source-registry.txt"; then
  pass "bespoke file at shared rel narrows cluster to explicit registered copies"
else
  bad "bespoke file at shared rel narrows cluster to explicit registered copies" \
    "$(grep '^lib/esc\.mjs -> ' "$root/scripts/cross-plugin-source-registry.txt")"
fi

printf '\n# BEGIN GENERATED: scripts/sync-shared-copies.sh\n# broken without end\n' \
  >>"$root/scripts/cross-plugin-source-registry.txt"
before_broken="$(cat "$root/scripts/cross-plugin-source-registry.txt")"
out="$(run)"
expect "incomplete generated markers refuse cleanly with exit 2" 2 $? "$out"
if [[ "$(cat "$root/scripts/cross-plugin-source-registry.txt")" == "$before_broken" ]]; then
  pass "incomplete generated markers leave registry uncorrupted"
else
  bad "incomplete generated markers leave registry uncorrupted" "file was mutated"
fi

test_harness::report
