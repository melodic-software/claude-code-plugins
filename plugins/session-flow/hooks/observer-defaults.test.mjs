// test-scope: plugins/session-flow/.claude-plugin/plugin.json plugins/session-flow/hooks/observer-machine.ts plugins/session-flow/hooks/observer-live.ts
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { registerHooks } from "node:module";
import { test } from "node:test";

const resolveModImportOfJsNameToTsFile = (specifier, context, next) => {
  try {
    return next(specifier, context);
  } catch (error) {
    if (!specifier.startsWith(".") || !specifier.endsWith(".js")) throw error;
    return next(`${specifier.slice(0, -3)}.ts`, context);
  }
};
registerHooks({ resolve: resolveModImportOfJsNameToTsFile });

const { readOptions } = await import("./observer-machine.ts");
const FIELDS = JSON.parse(
  readFileSync(new URL("../.claude-plugin/plugin.json", import.meta.url), "utf8"),
).userConfig;

const optionKeys = () => {
  const keys = [];
  readOptions(new Proxy({}, { get: (_, key) => void keys.push(String(key)) }));
  return keys;
};

const KIND_NAME_OR_PERCENT_LIST = ["harness", "50"];

const plain = (options) => ({ ...options, gatePattern: options.gatePattern.source });
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);

test("plugin.json declares each option readOptions reads, its default reading as the code fallback", () => {
  const fallback = plain(readOptions({}).options);
  const keys = optionKeys();
  assert.ok(keys.includes("observer_step_every"));
  const differs = keys.filter((key) => {
    const declared = readOptions({ [key]: FIELDS[key]?.default });
    return (
      FIELDS[key]?.default === undefined ||
      declared.invalid.length > 0 ||
      !same(plain(declared.options), fallback)
    );
  });
  assert.deepEqual(differs, []);
});

test("an option plugin.json leaves empty falls back to an empty value", () => {
  const fallback = plain(readOptions({}).options);
  const empty = optionKeys().filter((key) => FIELDS[key]?.default === "");
  assert.ok(empty.includes("observer_guidance"));
  const filled = empty.filter((key) => {
    const set = KIND_NAME_OR_PERCENT_LIST.map((value) => readOptions({ [key]: value })).find(
      (read) => read.invalid.length === 0,
    );
    if (set === undefined) return true;
    const options = plain(set.options);
    const moved = Object.keys(fallback).filter((field) => !same(options[field], fallback[field]));
    return moved.length !== 1 || !(same(fallback[moved[0]], "") || same(fallback[moved[0]], []));
  });
  assert.deepEqual(filled, []);
});

test("plugin.json gives each number option readOptions reads the floor the code enforces", () => {
  const numbers = optionKeys().filter((key) => FIELDS[key]?.type === "number");
  assert.ok(numbers.includes("observer_step_every"));
  const differs = numbers.filter((key) => {
    const { min } = FIELDS[key];
    return (
      min === undefined ||
      readOptions({ [key]: min }).invalid.length > 0 ||
      readOptions({ [key]: min - 1 }).invalid.length === 0
    );
  });
  assert.deepEqual(differs, []);
});
