#!/usr/bin/env node
import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { posix } from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";
import { parseArgs } from "node:util";

import { print } from "../lib/step-runtime.mjs";

const SUITE_PATH = /^plugins\/([A-Za-z0-9._-]+)\/(?:skills|agents|context|evals)\//;
const PLUGIN_PATH = /^plugins\/([A-Za-z0-9._-]+)\/(.*)$/;
const PROSE_PATH = /^(?:(?:skills|agents|context|reference)\/|README\.md$)/;
const SEG = "[A-Za-z0-9_-][A-Za-z0-9._-]*";
const CASE_FILE = new RegExp(
  `^evals/(?:${SEG}/)+(?:prompt\\.md|case\\.yaml|graders/${SEG}\\.md|samples/(?:${SEG}/)*${SEG}\\.json)$`,
);
const CASE_DEFINITION = /(?:^|\/)(?:prompt\.md|case\.yaml)$/;

export const CASE_SAFE_KEYS = new Set([
  "append_system_prompt",
  "description",
  "expected_outcome",
  "graders",
  "max_turns",
  "model",
  "name",
  "plugins",
  "runs",
  "schema_version",
  "tags",
  "timeout_seconds",
]);
export const CASE_SAFE_EXECUTION_KEYS = new Set(["max_turns", "prompt", "timeout_seconds"]);

export const SAFE_KEYS = new Set([
  "argument-hint",
  "color",
  "description",
  "disable-model-invocation",
  "effort",
  "maxTurns",
  "metadata",
  "model",
  "name",
  "user-invocable",
  "when_to_use",
]);

const INLINE = /!`/;
const FENCE_OPEN = /```+!/;
const FENCE_CLOSE = /^\s*```+\s*$/;

export const selectPlugins = (paths) =>
  [
    ...new Set(
      paths
        .map((path) => SUITE_PATH.exec(path)?.[1])
        .filter((name) => name && !name.startsWith(".")),
    ),
  ]
    .sort((a, b) => (a < b ? -1 : a > b ? 1 : 0))
    .map((name) => `plugins/${name}`);

const FENCE = /^---[ \t]*$/;
const KEY_LINE = /^([A-Za-z_][A-Za-z0-9_-]*)[ \t]*:(?:[ \t]|$)/;
const ALIAS = /(?:^|[:[{,]|^[ \t]*-)[ \t]*\*[A-Za-z0-9_]/m;

function parseFrontmatterLines(lines) {
  const entries = new Map();
  let key = null;
  for (const line of lines) {
    if (FENCE.test(line)) return entries;
    const top = KEY_LINE.exec(line);
    if (top) {
      if (entries.has(top[1])) return null;
      key = top[1];
      entries.set(key, line);
    } else if (key !== null && (/^[ \t]/.test(line) || /^\s*(?:#.*)?$/.test(line))) {
      entries.set(key, `${entries.get(key)}\n${line}`);
    } else if (!/^\s*(?:#.*)?$/.test(line)) {
      return null;
    }
  }
  return null;
}

export function frontmatter(text) {
  const raw = String(text ?? "").replace(/^\ufeff/, "");
  if (/\r(?!\n)|[\u0085\u2028\u2029]/.test(raw)) return null;
  const lines = raw.split(/\r?\n/);
  const first = lines.findIndex((line) => line.trim() !== "");
  if (first === -1 || !lines[first].trimStart().startsWith("---")) return new Map();
  if (first !== 0 || !FENCE.test(lines[0])) return null;
  return parseFrontmatterLines(lines.slice(1));
}

const preprocessUnits = (text) => {
  const lines = String(text ?? "").split(/\r?\n/);
  const units = new Set();
  for (let i = 0; i < lines.length; i++) {
    if (FENCE_OPEN.test(lines[i])) {
      let end = i + 1;
      while (end < lines.length && !FENCE_CLOSE.test(lines[end])) {
        end++;
      }
      units.add(lines.slice(i, end + 1).join("\n"));
      i = end;
    } else if (INLINE.test(lines[i])) {
      units.add(lines[i]);
    }
  }
  return units;
};

const body = (text) => {
  const raw = String(text ?? "").replace(/^\uFEFF/, "");
  const lines = raw.split("\n");
  if (!FENCE.test(lines[0].replace(/\r$/, ""))) {
    return raw;
  }
  const end = lines.findIndex((line, i) => i > 0 && FENCE.test(line.replace(/\r$/, "")));
  return end === -1 ? raw : lines.slice(end + 1).join("\n");
};

export function proseRefusal(base, head) {
  if (head === null) {
    return null;
  }
  const after = frontmatter(head);
  if (after === null) {
    return "has frontmatter in a shape that cannot be checked";
  }
  const before = frontmatter(base) ?? new Map();
  const keys = [...new Set([...before.keys(), ...after.keys()])].filter(
    (key) => !SAFE_KEYS.has(key),
  );
  const changed = keys.filter((key) => before.get(key) !== after.get(key));
  if (changed.length) {
    return `changes frontmatter ${changed.join(", ")}`;
  }
  const aliased = keys.filter((key) => ALIAS.test(after.get(key)?.slice(key.length + 1) ?? ""));
  if (aliased.length) {
    return `uses a YAML alias in frontmatter ${aliased.join(", ")}`;
  }
  const known = preprocessUnits(base);
  if ([...preprocessUnits(head)].some((unit) => !known.has(unit))) {
    return "adds or changes a ! shell-preprocessing line";
  }
  if (known.size && body(base) !== body(head)) {
    return "changes the body of a file that has a ! shell-preprocessing line";
  }
  return null;
}

const caseKeys = (path, text) =>
  path.endsWith(".md")
    ? frontmatter(text)
    : frontmatter(
        `---\n${String(text ?? "")
          .replace(/^\uFEFF/, "")
          .replace(/^\s*---[ \t]*\r?\n/, "")}\n---\n`,
      );

const executionKeys = (entry) => {
  if (entry === undefined) {
    return new Map();
  }
  const [first, ...rest] = entry.split("\n");
  if (
    !/^execution:[ \t]*$/.test(first) ||
    rest.some((line) => line.trim() !== "" && !line.startsWith("  "))
  ) {
    return null;
  }
  return frontmatter(`---\n${rest.map((line) => line.slice(2)).join("\n")}\n---\n`);
};

function changedExecutionKeys(beforeEntry, afterEntry) {
  const run = executionKeys(afterEntry);
  if (run === null) return null;
  const was = executionKeys(beforeEntry) ?? new Map();
  return [...new Set([...was.keys(), ...run.keys()])]
    .filter((key) => !CASE_SAFE_EXECUTION_KEYS.has(key) && was.get(key) !== run.get(key))
    .map((key) => `execution.${key}`);
}

export function caseRefusal(path, base, head) {
  if (head === null) return null;
  const after = caseKeys(path, head);
  if (after === null) return "is in a shape that cannot be checked";
  const before = caseKeys(path, base) ?? new Map();
  const keys = [...new Set([...before.keys(), ...after.keys()])];
  const changed = keys.filter(
    (key) => !CASE_SAFE_KEYS.has(key) && key !== "execution" && before.get(key) !== after.get(key),
  );
  if (path.endsWith("case.yaml")) {
    const execChanged = changedExecutionKeys(before.get("execution"), after.get("execution"));
    if (execChanged === null) return "has an execution block in a shape that cannot be checked";
    changed.push(...execChanged);
  } else if (after.has("execution") && before.get("execution") !== after.get("execution")) {
    changed.push("execution");
  }
  if (changed.length) return `changes ${changed.join(", ")}`;
  const aliased = keys.filter(
    (key) => !CASE_SAFE_KEYS.has(key) && ALIAS.test(after.get(key)?.slice(key.length + 1) ?? ""),
  );
  return aliased.length ? `uses a YAML alias in ${aliased.join(", ")}` : null;
}

export function casePlugins(entry) {
  if (entry === undefined) {
    return [];
  }
  const list = /^plugins:[ \t]*\[(.*)\][ \t]*$/.exec(entry);
  if (!list || entry.includes("\n")) {
    return null;
  }
  const items = list[1].trim() === "" ? [] : list[1].split(",").map((item) => item.trim());
  return items.every((item) => /^"[^"\\]+"$/.test(item))
    ? items.map((item) => item.slice(1, -1))
    : null;
}

function checkCaseDefinitionLoads({ path, plugin, paths, read }) {
  const text = read("head", path);
  if (text === undefined || text === null)
    return [`${path}: cannot be read to check what it loads`];
  const keys = caseKeys(path, text);
  const loads = keys === null ? null : casePlugins(keys.get("plugins"));
  if (loads === null) return [`${path}: its plugins key cannot be checked`];
  const out = [];
  const dir = posix.dirname(path);
  for (const entry of loads) {
    const target = posix.normalize(posix.join(dir, entry)).replace(/\/+$/, "");
    if (target === plugin) continue;
    if (!target.startsWith(`${plugin}/`)) {
      out.push(`${path}: loads ${entry}, outside ${plugin}`);
    } else if (paths.some((changed) => changed === target || changed.startsWith(`${target}/`))) {
      out.push(`${path}: loads ${entry}, which this pull request changes`);
    }
  }
  return out;
}

export function caseLoadRefusals(paths, plugins, tree = () => undefined, read = () => undefined) {
  const out = [];
  for (const plugin of plugins) {
    const entries = tree(plugin);
    if (entries === undefined) continue;
    for (const { path } of entries) {
      if (!CASE_DEFINITION.test(path)) continue;
      out.push(...checkCaseDefinitionLoads({ path, plugin, paths, read }));
    }
  }
  return out;
}

function pluginPathRefusal(path, rest, read) {
  const inspect = (check) => {
    const head = read("head", path);
    const base = read("base", path);
    return head === undefined || base === undefined
      ? "cannot be read to inspect"
      : check(base, head);
  };
  if (PROSE_PATH.test(rest)) return rest.endsWith(".md") ? inspect(proseRefusal) : "not markdown";
  if (!rest.startsWith("evals/"))
    return "outside skills/, agents/, context/, evals/, reference/ and README.md";
  if (!CASE_FILE.test(rest))
    return "not a case file (prompt.md, case.yaml, graders/*.md, samples/**/*.json)";
  return CASE_DEFINITION.test(rest) ? inspect((base, head) => caseRefusal(path, base, head)) : null;
}

export function refusals(paths, plugins, read = () => undefined) {
  const out = [];
  for (const path of paths) {
    if (path.startsWith('"')) {
      out.push(`${path}: a quoted path cannot be checked`);
      continue;
    }
    const match = PLUGIN_PATH.exec(path);
    if (!match || !plugins.includes(`plugins/${match[1]}`)) continue;
    const reason = pluginPathRefusal(path, match[2], read);
    if (reason) out.push(`${path}: ${reason}`);
  }
  return out;
}

function pluginTreeLinkRefusals(plugin, entries) {
  if (entries === undefined)
    return [`${plugin}: its tree cannot be read to check for symlinks and submodules`];
  const out = entries.length ? [] : [`${plugin}: has no files at the head`];
  for (const { mode, path } of entries) {
    if (path === plugin) out.push(`${path}: is not a directory`);
    else if (mode === "120000") out.push(`${path}: is a symlink`);
    else if (mode === "160000") out.push(`${path}: is a submodule`);
  }
  return out;
}

export function linkRefusals(plugins, tree = () => undefined) {
  return plugins.flatMap((plugin) => pluginTreeLinkRefusals(plugin, tree(plugin)));
}

const memoized = (read) => {
  const seen = new Map();
  return (...args) => {
    const key = args.join("\0");
    if (!seen.has(key)) seen.set(key, read(...args));
    return seen.get(key);
  };
};

const gitTree = (repo, ref) => (plugin) =>
  execFileSync("git", ["-C", repo, "ls-tree", "-r", "-z", "--full-tree", ref, "--", plugin], {
    encoding: "utf8",
    stdio: ["ignore", "pipe", "ignore"],
    maxBuffer: 64 * 1024 * 1024,
  })
    .split("\0")
    .filter(Boolean)
    .map((line) => {
      const tab = line.indexOf("\t");
      return { mode: line.slice(0, line.indexOf(" ")), path: line.slice(tab + 1) };
    });

const gitReader = (repo, refs) => {
  for (const ref of Object.values(refs)) {
    execFileSync("git", ["-C", repo, "rev-parse", "--verify", "--quiet", `${ref}^{commit}`], {
      stdio: "ignore",
    });
  }
  return (side, path) => gitShow(repo, refs[side], path);
};

export const gitShow = (repo, ref, path, maxBuffer = 64 * 1024 * 1024) => {
  try {
    return execFileSync("git", ["-C", repo, "show", `${ref}:${path}`], {
      encoding: "utf8",
      stdio: ["ignore", "pipe", "ignore"],
      maxBuffer,
    });
  } catch {
    try {
      execFileSync("git", ["-C", repo, "cat-file", "-e", `${ref}:${path}`], { stdio: "ignore" });
    } catch (error) {
      return error.status === 128 ? null : undefined;
    }
    return undefined;
  }
};

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  const { values } = parseArgs({
    options: { repo: { type: "string" }, base: { type: "string" }, head: { type: "string" } },
  });
  const inRepo = values.repo && values.base && values.head;
  const read = inRepo
    ? memoized(gitReader(values.repo, { base: values.base, head: values.head }))
    : undefined;
  const tree = inRepo ? memoized(gitTree(values.repo, values.head)) : undefined;
  const paths = readFileSync(0, "utf8").split(/\r?\n/).filter(Boolean);
  const selected = selectPlugins(paths);
  const refused = [
    ...refusals(paths, selected, read),
    ...linkRefusals(selected, tree),
    ...caseLoadRefusals(paths, selected, tree, read),
  ];
  if (refused.length) {
    console.error(
      `a selected plugin changes more than its suite may run with the credential:\n${refused.join("\n")}`,
    );
    process.exitCode = 1;
  } else if (selected.length) {
    print(selected.join("\n"));
  }
}
