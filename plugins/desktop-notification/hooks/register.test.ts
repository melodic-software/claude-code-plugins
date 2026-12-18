import { expect, test } from 'claude-code/testing'

declare function setTimeout(fn: () => void, ms: number): unknown

const SENDER = {
  name: 'toast-sender',
  register(on: any) {
    on('tool.call', async ($: any, e: any, next: any) => {
      $.ui.toast('build finished')
      return next(e)
    })
  },
} as any

const ECHO = {
  name: 'toast-echo',
  register(on: any) {
    on('ui.notify', async ($: any, e: any, next: any) => {
      $.ui.toast(e.text)
      return next(e)
    })
  },
} as any

const world = (on: any) => {
  const toasts: string[] = []
  const notified: { text: string; title?: string }[] = []
  on('ui.toast', ($: unknown, e: { text: string }) => (toasts.push(e.text), { value: undefined }))
  on('ui.notify', ($: unknown, e: { text: string; title?: string }) => (notified.push({ text: e.text, title: e.title }), { value: { isSent: true, channel: 'kitty' } }))
  on('tool.call', () => ({ result: { stdout: 'ok' }, text: 'ok' }))
  return { toasts, notified }
}

const bash = ($: any) => $.tool.call({ tool: 'Bash', command: 'true' })
const settle = () => new Promise<void>(resolve => void setTimeout(resolve, 20))

const WITH_SENDER = { plugins: [SENDER] }
const WITH_SENDER_AND_ECHO = { plugins: [SENDER, ECHO] }

test('forward: a toast from a second mod reaches the forwarder, which notifies and calls next', WITH_SENDER, async ($, on) => {
  const w = world(on)
  await bash($)
  await settle()
  expect(w.notified).toEqual([{ text: 'build finished', title: 'desktop-notification' }])
  expect(w.toasts).toEqual(['build finished'])
})

test('forward: a refused notification still lets the toast show', WITH_SENDER, async ($, on) => {
  const toasts: string[] = []
  on('ui.toast', ($: unknown, e: { text: string }) => (toasts.push(e.text), { value: undefined }))
  on('ui.notify', () => ({ deny: 'refused' }))
  on('tool.call', () => ({ result: { stdout: 'ok' }, text: 'ok' }))
  await bash($)
  await settle()
  expect(toasts).toEqual(['build finished'])
})

test('forward: a mod that toasts each notification does not echo without end', WITH_SENDER_AND_ECHO, async ($, on) => {
  const w = world(on)
  await bash($)
  await settle()
  expect(w.notified).toEqual([{ text: 'build finished', title: 'desktop-notification' }])
  expect(w.toasts).toEqual(['build finished', 'build finished'])
})

for (const option of ['desktop_notification_forward_toasts_enabled', 'desktop_notification_enabled']) {
  const opts = { plugins: [SENDER], options: { [option]: false } }
  test(`off: ${option} false suppresses forwarding and the toast still shows`, opts, async ($, on) => {
    const w = world(on)
    await bash($)
    await settle()
    expect(w.notified).toEqual([])
    expect(w.toasts).toEqual(['build finished'])
  })
}

const allChannelsOff = {
  desktop_notification_bell_enabled: false,
  desktop_notification_terminal_notify_enabled: false,
  desktop_notification_os_toast_enabled: false,
}
const ALL_CHANNELS_OFF = { plugins: [SENDER], options: allChannelsOff }
const ONE_CHANNEL_ON = { plugins: [SENDER], options: { ...allChannelsOff, desktop_notification_os_toast_enabled: true } }

test('off: all three channels false suppresses forwarding and the toast still shows', ALL_CHANNELS_OFF, async ($, on) => {
  const w = world(on)
  await bash($)
  await settle()
  expect(w.notified).toEqual([])
  expect(w.toasts).toEqual(['build finished'])
})

test('forward: one channel left on keeps forwarding', ONE_CHANNEL_ON, async ($, on) => {
  const w = world(on)
  await bash($)
  await settle()
  expect(w.notified).toEqual([{ text: 'build finished', title: 'desktop-notification' }])
})
