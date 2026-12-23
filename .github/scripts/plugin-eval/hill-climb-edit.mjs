#!/usr/bin/env node
import { lstatSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";
import { parseArgs } from "node:util";

const NAME = /^[A-Za-z0-9][A-Za-z0-9._-]*$/;

export function pathRefusal(path, plugin, skill) {
  if (path.startsWith('"')) {
    return "a git-quoted path, whose real name is unknown";
  }
  const parts = path.split("/");
  if (parts.some((part) => part === "" || part === "." || part === "..")) {
    return "an empty, . or .. segment";
  }
  const prefix = ["plugins", plugin, "skills", skill];
  if (parts.length <= prefix.length || prefix.some((part, index) => parts[index] !== part)) {
    return `outside plugins/${plugin}/skills/${skill}/`;
  }
  if (parts.includes("evals")) {
    return "under an evals/ directory";
  }
  return null;
}

export const markdownPathRefusal = (path, plugin, skill) =>
  pathRefusal(path, plugin, skill) ?? (path.endsWith(".md") ? null : "not a markdown file");

export function check(paths, plugin, skill) {
  if (paths.length === 0) {
    return ["(none): no edit"];
  }
  return paths.flatMap((path) => {
    const reason = pathRefusal(path, plugin, skill);
    return reason ? [`${path}: ${reason}`] : [];
  });
}

export function applyProposal(root, plugin, skill, proposal) {
  const { file, old_string: before, new_string: after } = proposal ?? {};
  if (![file, before, after].every((value) => typeof value === "string") || before === "" || before === after) {
    throw new Error("the proposal needs a file, a non-empty old_string and a different new_string");
  }
  const path = `plugins/${plugin}/skills/${skill}/${file}`;
  const reason = markdownPathRefusal(path, plugin, skill);
  if (reason) {
    throw new Error(`${path}: ${reason}`);
  }
  const target = join(root, path);
  if (!lstatSync(target, { throwIfNoEntry: false })?.isFile()) {
    throw new Error(`${path}: not a regular file`);
  }
  const text = readFileSync(target, "utf8");
  const count = text.split(before).length - 1;
  if (count !== 1) {
    throw new Error(`${path}: old_string occurs ${count} times, not once`);
  }
  writeFileSync(target, text.replace(before, () => after));
  return path;
}

export function main(argv = process.argv.slice(2)) {
  const [command, ...rest] = argv;
  let values;
  try {
    ({ values } = parseArgs({
      args: rest,
      options: { root: { type: "string" }, plugin: { type: "string" }, skill: { type: "string" }, proposal: { type: "string" } },
    }));
  } catch {
    values = {};
  }
  const named = NAME.test(values.plugin ?? "") && NAME.test(values.skill ?? "");
  if (!named || !["apply", "check"].includes(command) || (command === "apply" && !(values.root && values.proposal))) {
    console.error("usage: hill-climb-edit.mjs apply --root <repo> --plugin <p> --skill <s> --proposal <file>\n       hill-climb-edit.mjs check --plugin <p> --skill <s>");
    return 2;
  }
  if (command === "check") {
    const refused = check(readFileSync(0, "utf8").split("\n").filter(Boolean), values.plugin, values.skill);
    for (const line of refused) {
      console.error(line);
    }
    return refused.length ? 1 : 0;
  }
  try {
    const proposal = JSON.parse(readFileSync(values.proposal, "utf8"));
    console.log(applyProposal(values.root, values.plugin, values.skill, proposal));
    return 0;
  } catch (error) {
    console.error(`hill-climb-edit: ${error.message}`);
    return 1;
  }
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  process.exitCode = main();
}
