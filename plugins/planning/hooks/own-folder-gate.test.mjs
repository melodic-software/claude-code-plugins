import { test } from 'node:test'
import assert from 'node:assert/strict'
import { existsSync, mkdtempSync, readdirSync, readFileSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { spawnSync } from 'node:child_process'
import { join, relative, win32 } from 'node:path'
import { PLUGIN_ROOT, decide } from './own-folder-gate.mjs'

const INSTALLED = '/srv/cfg/.claude/plugins/cache/mkt/planning/8.7.14'
const SANDBOX = '/tmp/eval-run-1'
const bash = (command, cwd = SANDBOX) => ({ tool_name: 'Bash', cwd, tool_input: { command } })
const on = (payload, opts = {}) => decide(payload, { root: INSTALLED, home: '/srv/cfg', ...opts })
const DENIED = /planning: \w+ into the planning plugin's own folder is denied\. Open the file at the path the skill names with Read/

test('Bash ls, find, cat and grep aimed at the plugin root are denied with a Read redirect', () => {
  for (const command of [
    `ls ${INSTALLED}`,
    `ls -la "${INSTALLED}/skills"`,
    `find ${INSTALLED} -name '*.md'`,
    `cat '${INSTALLED}/skills/interview/SKILL.md'`,
    `grep -rn question ${INSTALLED}/skills`,
    `head -20 ${INSTALLED}/evals/case/prompt.md`,
    'ls ~/.claude/plugins/cache/mkt/planning/8.7.14',
    'cat "${CLAUDE_PLUGIN_ROOT}/reference/config.md"',
    'ls $CLAUDE_PLUGIN_ROOT',
    `cd ${INSTALLED} && bash scripts/setting.mjs`,
    `echo x > ${INSTALLED}/notes.txt`,
    `ls --color=never --directory=${INSTALLED}/skills`,
  ]) assert.match(on(bash(command)) ?? '', DENIED, command)
})

test('Bash calls outside the plugin root pass, including its parent and a sibling version', () => {
  for (const command of [
    'ls /tmp',
    'git status',
    `ls /srv/cfg/.claude/plugins/cache/mkt/planning`,
    `ls /srv/cfg/.claude/plugins/cache/mkt/planning/8.7.140`,
    `grep -rn x /srv/cfg/.claude/plugins/cache/mkt/review/1.0.0`,
    'cat README.md',
  ]) assert.equal(on(bash(command)), null, command)
})

test('a plugin script run through bash, sh, node or python3 passes, other args under the root included', () => {
  for (const command of [
    `bash "${INSTALLED}/surface/round.sh" open --topic x`,
    `node "${INSTALLED}/scripts/build-view.mjs" --template "${INSTALLED}/skills/plan/templates/plan-view.html"`,
    `python3 ${INSTALLED}/scripts/tool.py`,
    `sh ${INSTALLED}/scripts/tool.sh`,
    `bash -x ${INSTALLED}/scripts/check-open-questions.sh PLAN.md`,
    `FOO=1 bash "${INSTALLED}/scripts/org-standards.sh"`,
    `"${INSTALLED}/scripts/org-standards.sh" --json`,
    'bash "${CLAUDE_PLUGIN_ROOT}/scripts/fetch-docs.sh" --cache goal',
    `bash ${INSTALLED}/scripts/a.sh | grep ok && node ${INSTALLED}/lib/view-settings.mjs`,
  ]) assert.equal(on(bash(command)), null, command)
})

test('code passed inline, a non-script file, an evals or tests script, or a second segment reading the root is denied', () => {
  for (const command of [
    `bash -c "ls ${INSTALLED}"`,
    `node -e "require('fs').readdirSync('${INSTALLED}')"`,
    `python3 -c "import os; os.listdir('${INSTALLED}')"`,
    `bash ${INSTALLED}/skills/interview/SKILL.md`,
    `bash ${INSTALLED}/evals/case/scaffold.sh`,
    `bash ${INSTALLED}/tests/setting.test.sh`,
    `bash ${INSTALLED}/scripts/a.sh; ls ${INSTALLED}`,
    `echo $(ls ${INSTALLED})`,
  ]) assert.match(on(bash(command)) ?? '', DENIED, command)
})

test('Glob and Grep aimed at the plugin root are denied; elsewhere they pass', () => {
  assert.match(on({ tool_name: 'Glob', cwd: SANDBOX, tool_input: { pattern: '**/*.md', path: INSTALLED } }), DENIED)
  assert.match(on({ tool_name: 'Glob', cwd: SANDBOX, tool_input: { pattern: `${INSTALLED}/skills/**/SKILL.md` } }), DENIED)
  assert.match(on({ tool_name: 'Grep', cwd: SANDBOX, tool_input: { pattern: 'x', path: `${INSTALLED}/skills` } }), DENIED)
  assert.equal(on({ tool_name: 'Glob', cwd: SANDBOX, tool_input: { pattern: '**/*.md' } }), null)
  assert.equal(on({ tool_name: 'Glob', cwd: SANDBOX, tool_input: { pattern: '/srv/cfg/notes/**/*.md' } }), null)
  assert.equal(on({ tool_name: 'Grep', cwd: SANDBOX, tool_input: { pattern: 'x', path: '/srv/cfg/.claude/plugins/cache' } }), null)
})

test('a working directory inside an installed copy makes relative reads and pathless searches denied', () => {
  const cwd = `${INSTALLED}/skills`
  assert.match(on(bash('cat interview/SKILL.md', cwd)) ?? '', DENIED)
  assert.match(on({ tool_name: 'Grep', cwd, tool_input: { pattern: 'x' } }) ?? '', DENIED)
  assert.match(on(bash('ls ../evals', cwd)) ?? '', DENIED)
  assert.match(on(bash(`ls ../..${INSTALLED}`, '/tmp/x')) ?? '', DENIED)
})

test('Read and other tools are never judged', () => {
  for (const tool_name of ['Read', 'Write', 'Edit', 'WebFetch']) {
    assert.equal(on({ tool_name, cwd: SANDBOX, tool_input: { file_path: `${INSTALLED}/skills/interview/SKILL.md` } }), null, tool_name)
  }
})

test('a session working on the plugin source passes; the same call from elsewhere is denied', () => {
  const source = '/repo/plugins/planning'
  assert.equal(decide(bash('grep -rn x plugins/planning', '/repo'), { root: source }), null)
  assert.equal(decide(bash('ls', `${source}/skills`), { root: source }), null)
  assert.match(decide(bash(`grep -rn x ${source}`), { root: source }) ?? '', DENIED)
})

test('Windows paths match by drive form, separator and case', () => {
  const root = 'D:\\cfg\\.claude\\plugins\\cache\\mkt\\planning\\8.7.14'
  const win = payload => decide(payload, { root, pathApi: win32, home: 'D:\\cfg' })
  const cwd = 'C:\\work\\sandbox'
  for (const command of [
    'ls /d/cfg/.claude/plugins/cache/mkt/planning/8.7.14/skills',
    'cat D:/CFG/.claude/plugins/cache/mkt/planning/8.7.14/README.md',
    'ls "D:\\cfg\\.claude\\plugins\\cache\\mkt\\planning\\8.7.14"',
  ]) assert.match(win(bash(command, cwd)) ?? '', DENIED, command)
  assert.equal(win(bash('bash "D:/cfg/.claude/plugins/cache/mkt/planning/8.7.14/surface/round.sh" open', cwd)), null)
  assert.equal(win(bash('ls D:/cfg/.claude/plugins/cache/mkt/planning', cwd)), null)
  assert.match(win({ tool_name: 'Grep', cwd, tool_input: { pattern: 'x', path: `${root}\\skills` } }) ?? '', DENIED)
  assert.equal(win({ tool_name: 'Grep', cwd, tool_input: { pattern: 'x', path: 'C:\\work' } }), null)
})

function markdownFiles(dir) {
  return readdirSync(dir, { withFileTypes: true }).flatMap(e => {
    const p = join(dir, e.name)
    if (e.isDirectory()) return ['evals', 'tests', 'node_modules'].includes(e.name) ? [] : markdownFiles(p)
    return e.name.endsWith('.md') && e.name !== 'CHANGELOG.md' ? [p] : []
  })
}

function namedScriptCalls() {
  const call = /\b(bash|sh|node|python3) ["']?(<plugin-root>|\$\{CLAUDE_PLUGIN_ROOT\}|<scripts>)(\/[^\s"'`)]+\.(?:sh|mjs|js|cjs|py))/g
  const found = new Map()
  for (const file of markdownFiles(PLUGIN_ROOT)) {
    for (const m of readFileSync(file, 'utf8').matchAll(call)) {
      const rel = (m[2] === '<scripts>' ? '/scripts' : '') + m[3]
      found.set(`${m[1]} ${rel}`, relative(PLUGIN_ROOT, file))
    }
  }
  return found
}

test('every script call the planning skill text names still runs, and reading the same file is denied', () => {
  const calls = namedScriptCalls()
  const names = [...calls.keys()].map(k => k.split(' ')[1])
  for (const expected of ['/surface/round.sh', '/scripts/setting.mjs', '/scripts/check-open-questions.sh', '/shared/share.sh', '/scripts/docs-cache.sh']) {
    assert.ok(names.includes(expected), `skill text names ${expected}`)
  }
  for (const [key, source] of calls) {
    const [interpreter, rel] = key.split(' ')
    const script = join(PLUGIN_ROOT, rel)
    assert.ok(existsSync(script), `${source} names ${rel}, which exists`)
    const payload = { tool_name: 'Bash', cwd: SANDBOX, tool_input: { command: `${interpreter} "${script}" --help` } }
    assert.equal(decide(payload), null, `${interpreter} ${rel} (named in ${source}) runs`)
    assert.match(decide({ ...payload, tool_input: { command: `cat "${script}"` } }) ?? '', DENIED, `cat ${rel}`)
  }
})

test('the hook process denies through PreToolUse JSON and stays quiet when its option is off', () => {
  const project = mkdtempSync(join(tmpdir(), 'own-folder-gate-'))
  try {
    const run = (command, extraEnv = {}) => spawnSync(process.execPath, [join(PLUGIN_ROOT, 'hooks', 'own-folder-gate.mjs')], {
      input: JSON.stringify({ hook_event_name: 'PreToolUse', tool_name: 'Bash', cwd: project, tool_input: { command } }),
      encoding: 'utf8',
      env: { ...process.env, CLAUDE_PROJECT_DIR: project, CLAUDE_PLUGIN_OPTION_OWN_FOLDER_GATE_ENABLED: '', ...extraEnv },
    })
    const denied = run(`ls "${PLUGIN_ROOT}/skills"`)
    assert.equal(denied.status, 0)
    const out = JSON.parse(denied.stdout).hookSpecificOutput
    assert.equal(out.hookEventName, 'PreToolUse')
    assert.equal(out.permissionDecision, 'deny')
    assert.match(out.permissionDecisionReason, DENIED)
    assert.equal(run('ls /').stdout, '')
    assert.equal(run(`ls "${PLUGIN_ROOT}/skills"`, { CLAUDE_PLUGIN_OPTION_OWN_FOLDER_GATE_ENABLED: 'false' }).stdout, '')
  } finally {
    rmSync(project, { recursive: true, force: true })
  }
})
