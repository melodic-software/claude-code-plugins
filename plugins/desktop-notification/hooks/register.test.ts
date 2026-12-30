import type { On, UiNotifyResult } from "claude-code";
import { expect, type TestBody, test } from "claude-code/testing";

type Kit = Parameters<TestBody>[0];
type Stub = Parameters<TestBody>[1];

declare function setTimeout(fn: () => void, ms: number): unknown;

const SENDER = {
  name: "toast-sender",
  register(on: On) {
    on("tool.call", async ($, e, next) => {
      $.ui.toast("build finished");
      return next(e);
    });
  },
};

const ECHO = {
  name: "toast-echo",
  register(on: On) {
    on("ui.notify", async ($, e, next) => {
      $.ui.toast(e.text);
      return next(e);
    });
  },
};

type Answer = { value: UiNotifyResult } | { deny: string };

const world = (on: Stub, answer: Answer = { value: { isSent: true, channel: "kitty" } }) => {
  const toasts: string[] = [];
  const notified: { text: string; title?: string }[] = [];
  on("ui.toast", ($: unknown, e: { text: string }) => (toasts.push(e.text), { value: undefined }));
  on(
    "ui.notify",
    ($: unknown, e: { text: string; title?: string }) => (
      notified.push({ text: e.text, title: e.title }), answer
    ),
  );
  on("tool.call", () => ({ result: { stdout: "ok" }, text: "ok" }));
  return { toasts, notified };
};

const fire = async ($: Kit) => {
  await $.tool.call({ tool: "Bash", command: "true" });
  await new Promise<void>((resolve) => void setTimeout(resolve, 20));
};

const WITH_SENDER = { plugins: [SENDER] };
const WITH_SENDER_AND_ECHO = { plugins: [SENDER, ECHO] };

test(
  "forward: a toast from a second mod reaches the forwarder, which notifies and calls next",
  WITH_SENDER,
  async ($, on) => {
    const w = world(on);
    await fire($);
    expect(w.notified).toEqual([{ text: "build finished", title: "desktop-notification" }]);
    expect(w.toasts).toEqual(["build finished"]);
  },
);

test("forward: a refused notification still lets the toast show", WITH_SENDER, async ($, on) => {
  const w = world(on, { deny: "refused" });
  await fire($);
  expect(w.toasts).toEqual(["build finished"]);
});

test(
  "forward: a mod that toasts each notification does not echo without end",
  WITH_SENDER_AND_ECHO,
  async ($, on) => {
    const w = world(on);
    await fire($);
    expect(w.notified).toEqual([{ text: "build finished", title: "desktop-notification" }]);
    expect(w.toasts).toEqual(["build finished", "build finished"]);
  },
);

for (const option of [
  "desktop_notification_forward_toasts_enabled",
  "desktop_notification_enabled",
]) {
  const opts = { plugins: [SENDER], options: { [option]: false } };
  test(
    `off: ${option} false suppresses forwarding and the toast still shows`,
    opts,
    async ($, on) => {
      const w = world(on);
      await fire($);
      expect(w.notified).toEqual([]);
      expect(w.toasts).toEqual(["build finished"]);
    },
  );
}

const allChannelsOff = {
  desktop_notification_bell_enabled: false,
  desktop_notification_terminal_notify_enabled: false,
  desktop_notification_os_toast_enabled: false,
};
const ALL_CHANNELS_OFF = { plugins: [SENDER], options: allChannelsOff };
const ONE_CHANNEL_ON = {
  plugins: [SENDER],
  options: { ...allChannelsOff, desktop_notification_os_toast_enabled: true },
};

test(
  "off: all three channels false suppresses forwarding and the toast still shows",
  ALL_CHANNELS_OFF,
  async ($, on) => {
    const w = world(on);
    await fire($);
    expect(w.notified).toEqual([]);
    expect(w.toasts).toEqual(["build finished"]);
  },
);

test("forward: one channel left on keeps forwarding", ONE_CHANNEL_ON, async ($, on) => {
  const w = world(on);
  await fire($);
  expect(w.notified).toEqual([{ text: "build finished", title: "desktop-notification" }]);
});
