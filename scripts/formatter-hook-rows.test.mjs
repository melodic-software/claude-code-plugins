// test-scope: plugins/bash-format/hooks/hooks.json plugins/go-format/hooks/hooks.json plugins/javascript-format/hooks/hooks.json
// test-scope: plugins/markdown-format/hooks/hooks.json plugins/python-format/hooks/hooks.json plugins/eol-normalizer/hooks/hooks.json
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'

const repo = join(dirname(fileURLToPath(import.meta.url)), '..')
const rows = (plugin) => JSON.parse(readFileSync(join(repo, 'plugins', plugin, 'hooks', 'hooks.json'), 'utf8')).hooks

// The file set is the path filter each script applies with jq, read from the script itself so the
// rows cannot drift from it; a script without one (eol-normalizer) takes every path.
function fileSet(plugin) {
  const script = readFileSync(join(repo, 'plugins', plugin, 'hooks', `${plugin}.sh`), 'utf8')
  const m = /\| select\(test\("((?:[^"\\]|\\.)*)"\)\)' <<<"\$INPUT"/.exec(script)
  return m ? new RegExp(JSON.parse(`"${m[1]}"`)) : /^/
}
const PLUGINS = ['bash-format', 'go-format', 'javascript-format', 'markdown-format', 'python-format', 'eol-normalizer']
const WRITE_TOOLS = new Set(['Write', 'Edit', 'MultiEdit'])

// Claude Code evaluates matcher and `if` before it starts a handler, so a handler whose matcher or
// `if` fails costs no process. This is a model of that evaluation, not Claude Code itself: an `if`
// `Edit(...)` rule matches only Edit calls and `Write(...)` only Write calls, and the `//` anchored
// recursive glob matches absolute paths outside the working directory (the probe recorded in
// plugins/guardrails/README.md, Claude Code 2.1.285 on Windows). Only the shape
// `<Tool>(//**/*.<ext>)` is modeled; any other shape fails the test.
const IF_SHAPE = /^(Edit|Write)\(\/\/\*\*\/\*(\.[A-Za-z0-9]+)\)$/
function startsFor(plugin, call) {
  let n = 0
  for (const group of rows(plugin).PostToolUse ?? []) {
    if (!group.matcher.split('|').includes(call.tool_name)) continue
    for (const handler of group.hooks) {
      if (handler.if === undefined) {
        n++
        continue
      }
      const m = IF_SHAPE.exec(handler.if)
      assert.ok(m, `${plugin}: unmodeled if shape ${handler.if}`)
      const path = call.tool_input?.file_path ?? ''
      if (m[1] === call.tool_name && path.replaceAll('\\', '/').split('/').pop().endsWith(m[2])) n++
    }
  }
  return n
}

const CALLS = [
  { tool_name: 'Read', tool_input: { file_path: '/repo/a.py' } },
  { tool_name: 'Read', tool_input: { file_path: '/repo/README.md' } },
  { tool_name: 'Grep', tool_input: { pattern: 'x', path: '/repo/b.ts' } },
  { tool_name: 'Glob', tool_input: { pattern: '**/*.go' } },
  { tool_name: 'Bash', tool_input: { command: 'shfmt -w run.sh' } },
  { tool_name: 'NotebookEdit', tool_input: { notebook_path: '/repo/n.ipynb' } },
  ...['a.py', 'a.pyi', 'run.sh', 'x.bash', 'main.go', 'README.md', 'r.mdc', 'notes.txt', 'Makefile', 'x.json',
    'x.jsonc', 'x.ts', 'x.tsx', 'x.js', 'x.jsx', 'x.mjs', 'x.cjs', 'x.mts', 'x.cts', 'x.pyc', 'x.md.bak', 'x.gopher']
    .flatMap((f) => ['Write', 'Edit'].flatMap((t) => [
      { tool_name: t, tool_input: { file_path: `/repo/sub/${f}` } },
      { tool_name: t, tool_input: { file_path: `C:\\repo\\${f}` } },
    ])),
]

test('each per-type script exposes the jq path filter the file set is read from', () => {
  for (const plugin of PLUGINS.filter((p) => p !== 'eol-normalizer')) {
    assert.notEqual(fileSet(plugin).source, '^', `${plugin}: no jq path filter found`)
  }
})

for (const plugin of PLUGINS) {
  test(`${plugin}: no PostToolBatch row remains`, () => {
    assert.equal(rows(plugin).PostToolBatch, undefined)
  })

  test(`${plugin}: starts one process for a Write or Edit of a file in its set and none otherwise`, () => {
    for (const call of CALLS) {
      const path = call.tool_input.file_path
      const want = WRITE_TOOLS.has(call.tool_name) && typeof path === 'string' && fileSet(plugin).test(path) ? 1 : 0
      assert.equal(startsFor(plugin, call), want, `${call.tool_name} ${path ?? JSON.stringify(call.tool_input)}`)
    }
  })
}

test('eol-normalizer keeps MultiEdit, which the file-tool if patterns cannot name', () => {
  assert.equal(startsFor('eol-normalizer', { tool_name: 'MultiEdit', tool_input: { file_path: '/repo/a.txt' } }), 1)
})
