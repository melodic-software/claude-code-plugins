#!/usr/bin/env node
// Claude Code names a plugin agent's local memory directory after its agent_type with ':' turned
// to '-', and roots it in the session's working directory, so the match is on the path's shape.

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

function inMemoryDir(segs, dir) {
  for (let i = 0; i + 3 < segs.length; i++) {
    if (segs[i] === '.claude' && segs[i + 1] === 'agent-memory-local' && segs[i + 2] === dir) {
      return segs.slice(i + 3).every(Boolean)
    }
  }
  return false
}

function isFindingsPath(path, agent) {
  const report = new RegExp(String.raw`/reviews/${SLUG}/${STAMP}-${agent}(?:-(?:[2-9]|[1-9]\d+))?\.md$`)
  if (report.test(path)) return true
  return agent === 'code-reviewer' && new RegExp(`/reviews/${SLUG}/loosened-check-patterns\\.json$`).test(path)
}

export function decide(payload) {
  const m = /^review:([a-z-]+)$/.exec(String(payload?.agent_type ?? ''))
  if (!m || !MEMORY_AGENTS.includes(m[1])) return null
  if (payload.tool_name !== 'Write' && payload.tool_name !== 'Edit') return null
  const agent = m[1]
  const memoryDir = `.claude/agent-memory-local/review-${agent}/`
  const writer = FINDINGS_WRITERS.includes(agent)
  const allowed = writer ? `${memoryDir} or its findings path (<memory root>/reviews/<branch-slug>/<stamp>-${agent}.md)` : memoryDir
  const raw = String(payload.tool_input?.file_path ?? '')
  const path = raw.replaceAll('\\', '/')
  const segs = path.split('/')
  if (raw && !segs.includes('..') && !segs.includes('.')) {
    if (inMemoryDir(segs, `review-${agent}`)) return null
    if (writer && isFindingsPath(path, agent)) return null
  }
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
