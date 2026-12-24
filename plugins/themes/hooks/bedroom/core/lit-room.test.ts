import { expect, test } from "claude-code/testing";

import { DEFAULT_STATE } from "../scene/lib.js";
import { bedroomSvg } from "../scene.js";
import { QUIET, startRoom } from "./testing.js";

const LIT = {
  tv: true,
  tape: false,
  console: false,
  pc: true,
  light: true,
  lamp: false,
  lava: false,
  underShader: true,
} as const;

const OPTS = { timeoutMs: 20000, options: QUIET };

test(
  "with the shader on, the room sent is the lit one whatever the switches",
  OPTS,
  async ($, on) => {
    const room = await startRoom($, on);
    const sent = await room.source();
    expect(sent).toBe(bedroomSvg({ ...DEFAULT_STATE, ...LIT, titles: {} }, 0));
    for (const word of [
      "tv off",
      "lava on",
      "pc off",
      "lamp on",
      "tape on",
      "console on",
      "light on",
    ])
      await room.run(word);
    await room.clock.advance(7300);
    expect(await room.source()).toBe(sent);
    await room.unmount();
  },
);
