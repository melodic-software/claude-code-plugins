import type { Register } from "claude-code";

import { register as bedroom } from "./bedroom/register.js";
import { createModEnablement } from "./mod-hook-enabled";

export const register: Register = (on, options) => {
  const gate = createModEnablement(options, {
    plugin: "themes",
    key: "themes_enabled",
    defaultValue: true,
  });
  if (gate.isDisabledAtLoad()) return;
  bedroom(on, options, gate);
};
