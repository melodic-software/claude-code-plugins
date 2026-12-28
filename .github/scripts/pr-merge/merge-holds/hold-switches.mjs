import { readJsonFile } from "./policy-files.mjs";

// #region hold-switches HOLD_SWITCHES: https://github.com/melodic-software/claude-code-plugins/blob/main/scripts/sync-hold-floor.py
export const HOLD_SWITCHES = Object.freeze({
  "merge.diff-check.high-path-floor": false,
  "merge.diff-check.path-holds": false,
  "merge.pin-hold": false,
  "merge.untrusted-removal-bot-hold": true,
  "merge.verify-approval-lift": false,
  "merge.vouch-provenance-hold": false,
});
// #endregion hold-switches HOLD_SWITCHES

const YAML_TRUE = new Set(["true", "True", "TRUE"]);
const YAML_FALSE = new Set(["false", "False", "FALSE"]);
export const switchOn = (value, fallback = false) => {
  if (Object.is(value, true) || YAML_TRUE.has(value)) {
    return true;
  }
  return Object.is(value, false) || YAML_FALSE.has(value) ? false : fallback;
};

export const holdSwitches = (config) =>
  Object.fromEntries(
    Object.entries(HOLD_SWITCHES).map(([key, fallback]) => [
      key,
      switchOn(
        key
          .split(".")
          .reduce(
            (at, part) => (at !== null && typeof at === "object" ? at[part] : undefined),
            config,
          ),
        fallback,
      ),
    ]),
  );

export function readHoldSwitches(path) {
  return holdSwitches(readJsonFile(path));
}
