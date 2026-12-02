import { mock, test as kitTest } from 'claude-code/testing'

const ON = { options: { observer_enabled: true } }
export const test = (name: string, ...rest: [any] | [any, any]) =>
  rest.length === 1 ? kitTest(name, ON, rest[0]) : kitTest(name, { ...rest[0], options: { ...ON.options, ...rest[0].options } }, rest[1])

export const SID = 'sess-1'
export const DATA = '/data'
export const PROJECT = '/proj'
const TEAM_SCRIPT = '/plugin/lib/observer-team.mjs'
export const LIVE = `${DATA}/session-flow-observer/live-${SID}.jsonl`
const LEDGERS = `${PROJECT}/.work/running-retros`
export const FINDING = 'finding: Merged without reading the pr-verify verdict.\ncategory: verification\nrule: R6 merge only after the verdict (handoff Current rules)\nevidence: gh pr merge ran before monitor-poll --verdict'
export const USAGE = { input_tokens: 10, output_tokens: 5, cache_read_input_tokens: 900, cache_creation_input_tokens: 0 }
export const BAND = {
  plugin: 'session-flow',
  component: 'AbovePrompt',
  viewport: { columns: 120, rows: 40 },
  props: { hasSurvey: false, isWorking: false, maxRows: 10, bodyColumns: 120, scroll: { offset: 0, bodyRows: 9 }, view: {} },
} as const

export type World = {
  sid: string
  files: Record<string, string>
  store: Record<string, unknown>
  forks: string[]
  replies: (() => Promise<object>)[]
  fills: string[]
  toasts: string[]
  rewrites: string[]
  clock?: any
  runs: (readonly string[])[]
  gitCommonDir?: string
  toplevel?: string
  appends: string[]
  submits: string[]
  aborts: string[]
  appendDeny?: string
  team?: object
  offsets: number[]
  readError?: string
  toolUses?: { name: string; input: unknown }[]
  toolResult?: (e: any) => Promise<object> | object | undefined
}

export const world = (on: any, env: Record<string, string> = {}, hasProcess = true) => {
  const w: World = { sid: SID, files: {}, store: {}, forks: [], replies: [], fills: [], toasts: [], rewrites: [], runs: [], appends: [], submits: [], aborts: [], offsets: [] }
  on('process.run', ($: unknown, e: { argv: readonly string[]; init?: { stdin?: string } }) => {
    if (!hasProcess) throw new Error('process.run is not available on this surface')
    if (e.argv[1] === TEAM_SCRIPT) return { value: { exitCode: 0, stdout: JSON.stringify(w.team ?? { observer: {}, guidance: '', notes: [] }), stderr: '' } }
    w.runs.push(e.argv)
    if (e.argv[0] === 'git' && e.argv.includes('--show-toplevel')) return { value: w.toplevel ? { exitCode: 0, stdout: `${w.toplevel}\n`, stderr: '' } : { exitCode: 128, stdout: '', stderr: 'not a git repository' } }
    if (e.argv[0] === 'git') return { value: w.gitCommonDir ? { exitCode: 0, stdout: `${w.gitCommonDir}\n`, stderr: '' } : { exitCode: 128, stdout: '', stderr: 'not a git repository' } }
    if ((e.argv[2] as string).includes('rmSync')) return { value: { exitCode: 0, stdout: '', stderr: '' } }
    const path = e.argv[3] as string
    w.files[path] = (w.files[path] ?? '') + (e.init?.stdin ?? '')
    return { value: { exitCode: 0, stdout: '', stderr: '' } }
  })
  on('ui.toast', ($: unknown, e: { text: string }) => (w.toasts.push(e.text), { value: undefined }))
  on('command.register', ($: unknown, e: { name: string }) => ({ value: { command: e.name } }))
  on('command.run', () => ({ text: 'beneath' }))
  w.clock = mock.clock(on, { now: 1_791_050_400_000 })
  mock.env(on, env)
  on('session.id', () => ({ value: w.sid }))
  on('process.hookEnv', () => ({ value: { CLAUDE_PLUGIN_DATA: DATA, CLAUDE_PROJECT_DIR: PROJECT, CLAUDE_PLUGIN_ROOT: '/plugin' } }))
  on('fs.exists', ($: unknown, e: { path: string }) => ({ value: e.path in w.files || Object.keys(w.files).some(f => f.startsWith(`${e.path}/`)) }))
  on('fs.read', ($: unknown, e: { path: string; offset?: number; length?: number }) => {
    if (!(e.path in w.files) || e.path === w.readError) throw new Error(`ENOENT: ${e.path}`)
    if (e.offset !== undefined) w.offsets.push(e.offset)
    const from = e.offset ?? 0
    return { value: new TextDecoder().decode(new TextEncoder().encode(w.files[e.path]!).slice(from, e.length === undefined ? undefined : from + e.length)) }
  })
  on('fs.stat', ($: unknown, e: { path: string }) => {
    if (!(e.path in w.files)) throw new Error(`ENOENT: ${e.path}`)
    return { value: { kind: 'file', size: new TextEncoder().encode(w.files[e.path]!).length, mtimeMs: 1_791_050_400_000 } }
  })
  on('fs.write', ($: unknown, e: { path: string; text: string }) => {
    if (e.path in w.files) w.rewrites.push(e.path)
    w.files[e.path] = e.text
    return { value: undefined }
  })
  on('fs.list', ($: unknown, e: { path: string }) => ({
    value: Object.keys(w.files)
      .filter(f => f.startsWith(`${e.path}/`) && !f.slice(e.path.length + 1).includes('/'))
      .map(f => ({ name: f.slice(e.path.length + 1), kind: 'file', size: 0, mtimeMs: 1_791_050_400_000, isLink: false })),
  }))
  on('store.get', ($: unknown, e: { key: string }) => ({ value: w.store[e.key] }))
  on('store.set', ($: unknown, e: { key: string; value: unknown }) => ((w.store[e.key] = e.value), { value: undefined }))
  on('store.delete', ($: unknown, e: { key: string }) => (delete w.store[e.key], { value: undefined }))
  on('store.keys', () => ({ value: Object.keys(w.store) }))
  on('model.fork', async ($: unknown, e: { prompt: string }) => {
    w.forks.push(e.prompt)
    const reply = w.replies.shift()
    return { value: reply ? await reply() : { isAnswered: true, text: 'finding: none', usage: USAGE } }
  })
  on('prompt.fill', ($: unknown, e: { text: string }) => (w.fills.push(e.text), { isFilled: true, text: e.text, cursor: e.text.length }))
  on('session.redact', ($: unknown, e: { text: string }) => ({ value: e.text.replace(/sk-[a-z0-9]+/g, '<REDACTED: API key>') }))
  on('ui.invalidate', () => ({ value: undefined }))
  on('session.start', () => ({ cwd: PROJECT }))
  on('session.end', ($: unknown, e: object) => e)
  on('turn.start', ($: unknown, e: { turnId: string }) => ({ turnId: e.turnId }))
  on('turn.complete', () => ({ text: 'done' }))
  on('tool.call', async ($: unknown, e: object) => (await w.toolResult?.(e)) ?? { result: { stdout: 'ok' }, text: 'ok' })
  on('prompt.submit', ($: unknown, e: { text: string; origin?: { kind: string } }) => {
    if (e.origin?.kind === 'plugin') w.submits.push(e.text)
    return { text: e.text }
  })
  on('turn.abort', ($: unknown, e: { turnId: string }) => (w.aborts.push(e.turnId), { value: undefined }))
  on('session.append', ($: unknown, e: { message: { content: { text: string }[] } }, next: (e: unknown) => unknown) => {
    if (w.appendDeny !== undefined) return { deny: w.appendDeny }
    w.appends.push(e.message.content[0]?.text ?? '')
    return next(e)
  })
  on('turn.step', async function* ($: unknown, e: { turnId: string; index: number }) {
    return { turnId: e.turnId, index: e.index, answer: 'ok', toolUses: w.toolUses ?? [], stopReason: 'end_turn', usage: null }
  })
  on('ui.render', () => ({ type: 'Text', props: {}, children: ['beneath'] }))
  return w
}

export const settle = () => new Promise(r => setTimeout(r, 0))
export const start = ($: any, isInteractive = true) => $.session.start({ cwd: PROJECT, surface: isInteractive ? 'terminal' : null, isInteractive })
export const turn = ($: any, turnId: string) => $.turn.start({ turnId, prompt: 'go' })
export const step = async ($: any, turnId: string, index: number, agentId?: string) => {
  for await (const c of $.turn.step({ turnId, index, model: 'm', messageCount: 1, ...(agentId ? { agentId } : {}) })) void c
  await settle()
}
export const steps = async ($: any, turnId: string, upTo: number) => {
  for (let i = 0; i <= upTo; i++) await step($, turnId, i)
}
export const complete = async ($: any, turnId: string, extra: object = {}) => {
  await $.turn.complete({ turnId, answer: 'done', durationMs: 1, isAborted: false, reason: 'answer', ...extra })
  await settle()
}
export const bash = ($: any) => $.tool.call({ tool: 'Bash', command: 'true' })
export const person = ($: any) => $.prompt.submit({ text: 'next', wait: false, origin: { kind: 'composer' } })
export const live = (w: World, sid = SID) => (w.files[`${DATA}/session-flow-observer/live-${sid}.jsonl`] ?? '').trim().split('\n').filter(Boolean).map(l => JSON.parse(l))
export const ledgerFiles = (w: World) => Object.keys(w.files).filter(f => f.startsWith(`${LEDGERS}/`))
export const answer = (text: string) => async () => ({ isAnswered: true, text, usage: USAGE })
