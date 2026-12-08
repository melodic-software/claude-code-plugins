#!/usr/bin/env node
import { lstatSync, realpathSync } from 'node:fs'
import nativePath from 'node:path'
import { pathToFileURL } from 'node:url'
import { isHookEnabled } from '../lib/hook-enabled.mjs'

export const MEMORY_AGENTS = [
  'architecture-guardian',
  'ci-log-auditor',
  'code-reviewer',
  'doc-drift-detector',
  'ecosystem-specialist',
  'security-reviewer',
]
const FINDINGS_WRITERS = ['code-reviewer', 'security-reviewer']
const STAMP = String.raw`\d{8}T\d{6}Z`
const SLUG = '[a-z0-9._-]+'

const isWindows = pathApi => pathApi.sep === '\\'
const segments = (p, pathApi) => p.split(isWindows(pathApi) ? /[\\/]/ : '/')
const slashed = (p, pathApi) => (isWindows(pathApi) ? p.replaceAll('\\', '/') : p)

function physical(p, pathApi) {
  const tail = []
  let cur = p
  for (;;) {
    try {
      return pathApi.join(realpathSync(cur), ...tail)
    } catch {
      try {
        lstatSync(cur)
        return null
      } catch {}
      const parent = pathApi.dirname(cur)
      if (parent === cur) return pathApi.normalize(p)
      tail.unshift(pathApi.basename(cur))
      cur = parent
    }
  }
}

function inside(root, target, pathApi) {
  const rel = pathApi.relative(root, target)
  return rel !== '' && !pathApi.isAbsolute(rel) && segments(rel, pathApi)[0] !== '..'
}

function memoryRoot(segs, dir, pathApi) {
  for (let i = 0; i + 3 < segs.length; i++) {
    if (segs[i] === '.claude' && segs[i + 1] === 'agent-memory-local' && segs[i + 2] === dir) {
      return segs.slice(i + 3).every(Boolean) ? segs.slice(0, i + 3).join(pathApi.sep) : null
    }
  }
  return null
}

function isFindingsPath(path, agent, pathApi) {
  const p = slashed(path, pathApi)
  const report = new RegExp(String.raw`/reviews/${SLUG}/${STAMP}-${agent}(?:-(?:[2-9]|[1-9]\d+))?\.md$`)
  if (report.test(p)) return true
  return agent === 'code-reviewer' && new RegExp(`/reviews/${SLUG}/loosened-check-patterns\\.json$`).test(p)
}

function permitted(raw, agent, writer, pathApi) {
  const segs = segments(raw, pathApi)
  if (!raw || !pathApi.isAbsolute(raw) || segs.includes('..') || segs.includes('.')) return false
  const target = physical(raw, pathApi)
  if (!target) return false
  const root = memoryRoot(segs, `review-${agent}`, pathApi)
  const physicalRoot = root && physical(root, pathApi)
  if (physicalRoot && inside(physicalRoot, target, pathApi)) return true
  return writer && isFindingsPath(raw, agent, pathApi) && isFindingsPath(target, agent, pathApi)
}

export function decide(payload, { pathApi = nativePath } = {}) {
  const m = /^review:([a-z-]+)$/.exec(String(payload?.agent_type ?? ''))
  if (!m || !MEMORY_AGENTS.includes(m[1])) return null
  if (payload.tool_name !== 'Write' && payload.tool_name !== 'Edit') return null
  const agent = m[1]
  const memoryDir = `.claude/agent-memory-local/review-${agent}/`
  const writer = FINDINGS_WRITERS.includes(agent)
  const allowed = writer ? `${memoryDir} or its findings path (<memory root>/reviews/<branch-slug>/<stamp>-${agent}.md)` : memoryDir
  const raw = String(payload.tool_input?.file_path ?? '')
  if (permitted(raw, agent, writer, pathApi)) return null
  return `review:${agent} ${payload.tool_name} denied: ${raw || '(no file_path)'} is outside ${allowed}`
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
    if (!reason || !isHookEnabled('review', 'memory_write_gate_enabled', true, { security: true })) return
    process.stdout.write(JSON.stringify({
      hookSpecificOutput: { hookEventName: 'PreToolUse', permissionDecision: 'deny', permissionDecisionReason: reason },
    }))
  })
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) main()
