#!/usr/bin/env node
import { realpathSync } from 'node:fs'
import { homedir } from 'node:os'
import nativePath from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'
import { isHookEnabled } from '../lib/hook-enabled.mjs'

export const PLUGIN_ROOT = nativePath.dirname(nativePath.dirname(fileURLToPath(import.meta.url)))
export const SCRIPT_EXTENSIONS = ['.sh', '.mjs', '.js', '.cjs', '.py']
const NOT_RUNNABLE_DIRS = ['evals', 'tests']
const INTERPRETERS = {
  bash: /^-[A-Za-z]*c/,
  sh: /^-[A-Za-z]*c/,
  zsh: /^-[A-Za-z]*c/,
  dash: /^-[A-Za-z]*c/,
  node: /^(-e|--eval|-p|--print)(=|$)/,
  python: /^-[A-Za-z]*[cm]/,
  python3: /^-[A-Za-z]*[cm]/,
}
const ASSIGNMENT = /^[A-Za-z_][A-Za-z0-9_]*=/
const PATH_CHAR = /[A-Za-z0-9._~-]/
const GLOB_CHAR = /[*?]/
const SHELL_OPTION_WITH_VALUE = /^[-+][oO]$/

const isWindows = pathApi => pathApi.sep === '\\'

function canonical(p, pathApi) {
  let s = String(p).replaceAll('\\', '/')
  if (isWindows(pathApi)) {
    const msys = /^\/([A-Za-z])(\/|$)/.exec(s)
    if (msys) s = `${msys[1]}:/${s.slice(3)}`
    s = s.toLowerCase()
  }
  return s.length > 1 ? s.replace(/\/+$/, '') : s
}

function within(child, parent, pathApi) {
  const c = canonical(child, pathApi)
  const p = canonical(parent, pathApi)
  return c === p || c.startsWith(p.endsWith('/') ? p : `${p}/`)
}

function rootsOf(root, pathApi) {
  const roots = [pathApi.resolve(root)]
  try {
    const real = realpathSync(root)
    if (canonical(real, pathApi) !== canonical(roots[0], pathApi)) roots.push(real)
  } catch {}
  return roots
}

function isInstalledCopy(root) {
  const segs = String(root).split(/[\\/]/)
  return segs.some((s, i) => s === 'plugins' && segs[i + 1] === 'cache')
}

function fromMsys(p, pathApi) {
  const msys = isWindows(pathApi) && /^\/([A-Za-z])(\/|$)/.exec(p)
  return msys ? `${msys[1]}:/${p.slice(3)}` : p
}

function absolute(p, ctx) {
  return ctx.pathApi.resolve(ctx.cwd || ctx.roots[0], fromMsys(p, ctx.pathApi))
}

function underRoot(p, ctx) {
  if (!p || (!ctx.cwd && !ctx.pathApi.isAbsolute(fromMsys(p, ctx.pathApi)))) return null
  const abs = absolute(p, ctx)
  const root = ctx.roots.find(r => within(abs, r, ctx.pathApi))
  return root === undefined ? null : canonical(abs, ctx.pathApi).slice(canonical(root, ctx.pathApi).length + 1)
}

function segmentRegex(seg, flags) {
  const body = seg.replace(/[.+^${}()|[\]\\]/g, '\\$&').replaceAll('*', '[^/]*').replaceAll('?', '[^/]')
  return new RegExp(`^${body}$`, flags)
}

function globReachesRoot(pattern, ctx) {
  if (!GLOB_CHAR.test(pattern)) return false
  const flags = isWindows(ctx.pathApi) ? 'i' : ''
  const parts = canonical(absolute(pattern, ctx), ctx.pathApi).split('/')
  return ctx.roots.some(r => {
    const rootParts = canonical(r, ctx.pathApi).split('/')
    for (let i = 0; i < rootParts.length; i++) {
      if (parts[i] === undefined || parts[i] === '**' || !segmentRegex(parts[i], flags).test(rootParts[i])) return false
    }
    return true
  })
}

function expand(word, ctx) {
  return word
    .replace(/^~(?=\/|$)/, ctx.home)
    .replace(/^\$\{?HOME\}?(?=\/|$)/, ctx.home)
    .replaceAll(/\$\{CLAUDE_PLUGIN_ROOT\}|\$CLAUDE_PLUGIN_ROOT(?![A-Za-z0-9_])/g, ctx.roots[0])
}

export function splitCommand(command) {
  return splitSegments(command).map(seg => seg.words)
}

function splitSegments(command) {
  const segments = [{ words: [], sep: null }]
  const heredocs = []
  let word = null
  let quote = null
  const push = () => {
    if (word !== null) segments.at(-1).words.push(word)
    word = null
  }
  const breakSegment = sep => {
    push()
    if (segments.at(-1).words.length) {
      segments.at(-1).sep = sep
      segments.push({ words: [], sep: null })
    } else if (segments.length > 1) segments.at(-2).sep = 'mixed'
  }
  const s = String(command)
  for (let i = 0; i < s.length; i++) {
    const ch = s[i]
    if (quote === "'") {
      if (ch === "'") quote = null
      else word += ch
    } else if (quote === '"') {
      if (ch === '"') quote = null
      else if (ch === '\\' && i + 1 < s.length && '"\\$`'.includes(s[i + 1])) word += s[++i]
      else if (ch === '`' || (ch === '$' && s[i + 1] === '(')) {
        quote = null
        breakSegment(ch)
      } else word += ch
    } else if (ch === "'" || ch === '"') {
      quote = ch
      word ??= ''
    } else if (ch === '\\' && i + 1 < s.length) {
      word = (word ?? '') + s[++i]
    } else if (ch === '<' && s[i + 1] === '<' && s[i + 2] !== '<') {
      push()
      const m = /^<<(-?)\s*(['"]?)([A-Za-z0-9_.-]+)\2/.exec(s.slice(i))
      if (m) {
        heredocs.push({ tag: m[3], strip: m[1] === '-' })
        i += m[0].length - 1
      } else i++
    } else if (ch === '\n' && heredocs.length) {
      breakSegment(ch)
      while (heredocs.length && i < s.length) {
        const { tag, strip } = heredocs[0]
        const next = s.indexOf('\n', i + 1)
        const line = s.slice(i + 1, next < 0 ? s.length : next)
        i = next < 0 ? s.length : next
        if ((strip ? line.replace(/^\t+/, '') : line) === tag) heredocs.shift()
      }
    } else if (ch === '&' && s[i + 1] === '&') {
      breakSegment('&&')
      i++
    } else if (ch === '|' && s[i + 1] === '|') {
      breakSegment('||')
      i++
    } else if (';&|()`\n'.includes(ch) || (ch === '$' && s[i + 1] === '(')) {
      breakSegment(ch)
    } else if (ch === '<' || ch === '>' || /\s/.test(ch)) {
      push()
    } else {
      word = (word ?? '') + ch
    }
  }
  push()
  return segments.filter(seg => seg.words.length)
}

const WRAPPER_VALUE_FLAGS = { env: /^-[uC]$/, nice: /^-n$/, timeout: /^-[sk]$/, command: null, exec: /^-a$/, nohup: null }

function commandStart(words) {
  let i = 0
  for (;;) {
    while (i < words.length && ASSIGNMENT.test(words[i])) i++
    const w = words[i]
    if (!Object.hasOwn(WRAPPER_VALUE_FLAGS, w)) return i
    const valueFlag = WRAPPER_VALUE_FLAGS[w]
    for (i++; i < words.length && words[i].startsWith('-'); i++) {
      if (valueFlag?.test(words[i])) i++
    }
    if (w === 'timeout') i++
  }
}

function runnableScript(word, ctx) {
  const rel = underRoot(word, ctx)
  if (rel === null || NOT_RUNNABLE_DIRS.includes(rel.split('/')[0])) return false
  return SCRIPT_EXTENSIONS.includes(ctx.pathApi.extname(rel))
}

function runsPluginScript(words, ctx) {
  let i = commandStart(words)
  if (i >= words.length) return false
  if (runnableScript(words[i], ctx)) return true
  const name = ctx.pathApi.basename(words[i].replaceAll('\\', '/')).replace(/\.exe$/i, '')
  const codeFlag = INTERPRETERS[name]
  if (!codeFlag) return false
  for (i++; i < words.length && /^[-+]/.test(words[i]); i++) {
    if (words[i] === '-' || codeFlag.test(words[i])) return false
    if (SHELL_OPTION_WITH_VALUE.test(words[i]) && name !== 'node' && !name.startsWith('python')) i++
  }
  return i < words.length && runnableScript(words[i], ctx)
}

function rootPattern(ctx) {
  const forms = new Set()
  for (const r of ctx.roots) {
    forms.add(r)
    forms.add(r.replaceAll('\\', '/'))
    const drive = /^([A-Za-z]):[\\/]/.exec(r)
    if (drive) forms.add(`/${drive[1].toLowerCase()}/${r.slice(3).replaceAll('\\', '/')}`)
  }
  const alternatives = [...forms].map(f => f.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'))
  return new RegExp(`(^|[^A-Za-z0-9._~/-])(${alternatives.join('|')})(?![A-Za-z0-9._~-])`, isWindows(ctx.pathApi) ? 'i' : '')
}

function segmentTouchesRoot(words, ctx, pattern) {
  return words.some(raw => {
    const word = expand(raw, ctx)
    if (pattern.test(word) || globReachesRoot(word, ctx)) return true
    const value = /^--?[A-Za-z][A-Za-z0-9-]*=/.test(word) ? word.slice(word.indexOf('=') + 1) : word
    const pathLike = value.startsWith('/') || (PATH_CHAR.test(value[0] ?? '') && value[0] !== '-')
    return pathLike && underRoot(value, ctx) !== null
  })
}

function cdTarget(words, ctx) {
  const i = commandStart(words)
  if (words[i] !== 'cd' && words[i] !== 'pushd') return null
  return words.slice(i + 1).find(w => !w.startsWith('-')) ?? ctx.home
}

function leavesForOutside(words, ctx) {
  const target = cdTarget(words, ctx)
  return target !== null && underRoot(target, ctx) === null
}

// Where later segments run after a `cd` that left the plugin. Only an
// unconditional `cd` (start of the command, or after `;` or `&&`) followed by
// `&&` is tracked: the next segment then runs only if the `cd` succeeded.
// Anything else (`||`, a pipe, a subshell boundary, `cd -`, `pushd +N`, a
// target with an unexpanded variable or glob) keeps the original directory.
function directoryAfter(words, ctx) {
  const target = cdTarget(words, ctx)
  if (target === null || words.includes('-') || /^[-+]|[$`*?[{]/.test(target)) return null
  if (!ctx.cwd && !ctx.pathApi.isAbsolute(fromMsys(target, ctx.pathApi))) return null
  return absolute(target, ctx)
}

function bashTouchesRoot(command, ctx) {
  const pattern = rootPattern(ctx)
  let segCtx = ctx
  let prevSep = null
  return splitSegments(command).some(({ words: raw, sep }) => {
    const words = raw.map(w => expand(w, segCtx))
    const here = segCtx
    const unconditional = prevSep === null || prevSep === ';' || prevSep === '&&'
    prevSep = sep
    if (leavesForOutside(words, here)) {
      const next = unconditional && sep === '&&' ? directoryAfter(words, here) : null
      segCtx = next === null ? ctx : { ...ctx, cwd: next }
      return false
    }
    if (sep !== '&&') segCtx = ctx
    return segmentTouchesRoot(raw, here, pattern) && !runsPluginScript(words, here)
  })
}

export function decide(payload, { root = PLUGIN_ROOT, pathApi = nativePath, home = homedir() } = {}) {
  const tool = payload?.tool_name
  if (tool !== 'Bash' && tool !== 'Glob' && tool !== 'Grep') return null
  const cwd = typeof payload.cwd === 'string' ? payload.cwd : ''
  const ctx = { pathApi, home, cwd, roots: rootsOf(root, pathApi) }
  if (cwd && !isInstalledCopy(root) && ctx.roots.some(r => within(r, cwd, pathApi) || within(cwd, r, pathApi))) {
    return null
  }
  const input = payload.tool_input ?? {}
  let touches
  if (tool === 'Bash') {
    touches = bashTouchesRoot(input.command ?? '', ctx)
  } else {
    const base = expand(String(input.path || cwd), ctx)
    touches = underRoot(base, ctx) !== null
    if (!touches && tool === 'Glob' && typeof input.pattern === 'string') {
      const full = pathApi.resolve(base || '/', expand(input.pattern, ctx))
      const wildcard = full.search(/[*?[{]/)
      const literal = wildcard < 0 ? full : full.slice(0, wildcard)
      touches = underRoot(literal, ctx) !== null || globReachesRoot(full, ctx)
    }
  }
  if (!touches) return null
  return `planning: ${tool} into the planning plugin's own folder is denied. Open the file at the path the skill names with Read; run a plugin script only as the skill gives it (bash, node or python3 followed by the script path).`
}

function main() {
  let raw = ''
  process.stdin.on('data', d => { raw += d })
  process.stdin.on('end', () => {
    let payload
    try {
      payload = JSON.parse(raw)
    } catch {
      return
    }
    const reason = decide(payload)
    if (!reason || !isHookEnabled('planning', 'own_folder_gate_enabled', true)) return
    process.stdout.write(JSON.stringify({
      hookSpecificOutput: { hookEventName: 'PreToolUse', permissionDecision: 'deny', permissionDecisionReason: reason },
    }))
  })
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) main()
