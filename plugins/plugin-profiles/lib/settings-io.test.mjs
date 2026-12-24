import assert from "node:assert/strict";
import { test } from "node:test";

import { editText } from "./settings-io.mjs";

const edited = (doc, edits, dropEmpty) =>
  JSON.parse(editText({ doc, text: null }, edits, { dropEmpty }));

test("an empty change set drops only an empty section named in dropEmpty", () => {
  const none = { enabledPlugins: {} };
  assert.deepEqual(edited({}, none), {});
  assert.deepEqual(edited({}, none, ["enabledPlugins"]), {});
  assert.deepEqual(edited({ enabledPlugins: {} }, none), { enabledPlugins: {} });
  assert.deepEqual(edited({ enabledPlugins: {} }, none, ["enabledPlugins"]), {});
  assert.deepEqual(edited({ enabledPlugins: { "a@m": true } }, none, ["enabledPlugins"]), {
    enabledPlugins: { "a@m": true },
  });
});

test("removing the last entry keeps the empty section unless dropEmpty names it", () => {
  const doc = { enabledPlugins: { "a@m": true }, other: 1 };
  const edits = { enabledPlugins: { "a@m": null } };
  assert.deepEqual(edited(doc, edits), { enabledPlugins: {}, other: 1 });
  assert.deepEqual(edited(doc, edits, ["enabledPlugins"]), { other: 1 });
});
