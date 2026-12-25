#!/usr/bin/env node
import { existsSync, readdirSync, readFileSync, statSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";

import { parse } from "../lib/yaml-subset.mjs";

export const RECORD_DIRS = ["docs/conventions/ecosystems", ".claude/ecosystems"];
const LOCKFILES = new Set(["package-lock.json", "npm-shrinkwrap.json"]);

const CONTROL = /\p{Cc}/u;
const CONTROLS = /\p{Cc}+/gu;

const isObject = (v) => v !== null && typeof v === "object" && !Array.isArray(v);

export function installError(install) {
  if (!isObject(install)) return "install must be an object";
  const extra = Object.keys(install).filter((k) => k !== "manager" && k !== "lockfile");
  if (extra.length) return `install holds an unknown key: ${extra.join(", ")}`;
  if (install.manager !== "npm") return "install.manager must be npm";
  const lock = install.lockfile;
  if (typeof lock !== "string" || lock === "") return "install.lockfile is required";
  if (CONTROL.test(lock)) return "install.lockfile holds a control character";
  if (path.posix.isAbsolute(lock) || lock.includes("\\") || lock.split("/").includes("..")) {
    return `install.lockfile "${lock}" must be a repo-relative path`;
  }
  if (!LOCKFILES.has(path.posix.basename(lock)))
    return `install.lockfile "${lock}" is not an npm lockfile`;
  return "";
}

function entriesOf(record) {
  const out = [];
  if (isObject(record?.requires)) {
    for (const list of Object.values(record.requires)) if (Array.isArray(list)) out.push(...list);
  }
  if (Array.isArray(record?.gates)) {
    for (const gate of record.gates) if (Array.isArray(gate?.requires)) out.push(...gate.requires);
  }
  return out.filter(isObject);
}

const installCount = (record) => entriesOf(record).filter((entry) => "install" in entry).length;

function automationEcosystemRecords(root) {
  const autoPath = path.join(root, "automation.json");
  if (!existsSync(autoPath)) return new Map();
  try {
    const parsed = JSON.parse(readFileSync(autoPath, "utf8"));
    const ecosystems = parsed?.conventions?.ecosystems;
    if (!isObject(ecosystems)) return new Map();
    const out = new Map();
    for (const name of Object.keys(ecosystems).sort((a, b) => (a < b ? -1 : a > b ? 1 : 0))) {
      if (isObject(ecosystems[name])) {
        out.set(name, {
          where: `automation.json#conventions.ecosystems.${name}`,
          record: ecosystems[name],
        });
      }
    }
    return out;
  } catch {
    return new Map();
  }
}

function recordFiles(root, warn, autoRecords) {
  const dirOf = new Map();
  for (const rel of RECORD_DIRS) {
    const dir = path.join(root, rel);
    if (!existsSync(dir) || !statSync(dir).isDirectory()) continue;
    for (const file of readdirSync(dir)
      .filter((f) => f.endsWith(".yaml") && !f.endsWith(".org.yaml"))
      .sort()) {
      const baseName = file.replace(/\.yaml$/, "");
      if (autoRecords.has(baseName)) continue;
      if (dirOf.has(file))
        warn(`${rel}/${file} is not read: ${dirOf.get(file)}/${file} takes its place`);
      else dirOf.set(file, rel);
    }
  }
  return [...dirOf].map(([file, rel]) => ({
    where: `${rel}/${file}`,
    file: path.join(root, rel, file),
  }));
}

function orgRecordFiles(rows) {
  return rows
    .split("\n")
    .filter(Boolean)
    .map((row) => {
      const [org, file, where] = row.split("\t");
      return { org, file, where };
    });
}

const declaresInstall = (text) => /^\s*(- )?install:/m.test(text);

function withoutOverriddenKeys(orgRecord, overrides) {
  const kept = { ...orgRecord };
  if (overrides.some((record) => "gates" in record)) delete kept.gates;
  if (isObject(kept.requires)) {
    const overridden = new Set(
      overrides.flatMap((record) =>
        isObject(record.requires) ? Object.keys(record.requires) : [],
      ),
    );
    kept.requires = Object.fromEntries(
      Object.entries(kept.requires).filter(([command]) => !overridden.has(command)),
    );
  }
  return kept;
}

function recordsOver(org, files, autoRecords, warn) {
  const overrides = [];
  const autoEntry = autoRecords.get(org.org);
  if (autoEntry) overrides.push(autoEntry.record);
  const names = new Set([`${org.org}.yaml`, `${org.org}.local.yaml`]);
  for (const { file, where } of files) {
    if (!names.has(path.basename(file))) continue;
    const text = readFileSync(file, "utf8");
    try {
      const record = parse(text);
      if (isObject(record)) overrides.push(record);
    } catch (err) {
      if (!declaresInstall(text))
        warn(
          `${where}: not read (${err.message}); it overrides nothing in ${org.where}. Correct the YAML in ${where}; an edit to the organization's record does not fix this`,
        );
    }
  }
  return overrides;
}

export function listInstalls(root, warn = () => {}, orgRows = "") {
  const byDir = new Map();
  let declared = 0;
  const autoRecords = automationEcosystemRecords(root);
  const files = recordFiles(root, warn, autoRecords);
  const sources = [
    ...orgRecordFiles(orgRows),
    ...[...autoRecords.values()].map(({ where, record }) => ({ where, parsedRecord: record })),
    ...files,
  ];
  for (const source of sources) {
    const { where } = source;
    let record;
    if (source.parsedRecord) {
      record = source.parsedRecord;
    } else {
      const text = readFileSync(source.file, "utf8");
      if (!declaresInstall(text)) continue;
      try {
        record = parse(text);
      } catch (err) {
        declared++;
        warn(`${where}: not read (${err.message}); its install entries are skipped`);
        continue;
      }
      if (source.org) {
        const kept = withoutOverriddenKeys(record, recordsOver(source, files, autoRecords, warn));
        declared += installCount(record) - installCount(kept);
        record = kept;
      }
    }
    for (const entry of entriesOf(record)) {
      if (!("install" in entry)) continue;
      declared++;
      const name = typeof entry.name === "string" ? entry.name.replace(CONTROLS, " ") : "(unnamed)";
      const error = installError(entry.install);
      if (error) {
        warn(`${where}: ${name}: ${error}; skipped`);
        continue;
      }
      const lockfile = entry.install.lockfile;
      if (!existsSync(path.join(root, lockfile))) {
        warn(`${where}: ${name}: ${lockfile} does not exist; skipped`);
        continue;
      }
      const lockDir = path.posix.dirname(lockfile);
      const seen = byDir.get(lockDir);
      if (seen) {
        if (!seen.names.includes(name)) seen.names.push(name);
      } else {
        byDir.set(lockDir, { dir: lockDir, names: [name], lockfile });
      }
    }
  }
  return { installs: [...byDir.values()], declared };
}

export function undeclaredRootLockfile(root, declared) {
  if (declared) return "";
  return (
    ["npm-shrinkwrap.json", "package-lock.json"].find((f) => existsSync(path.join(root, f))) ?? ""
  );
}

export function main(argv, out = {}) {
  const stdout = out.stdout ?? ((s) => process.stdout.write(`${s}\n`));
  const stderr = out.stderr ?? ((s) => process.stderr.write(`${s}\n`));
  const [mode, root, orgRows = "", ...rest] = argv;
  if (mode !== "list" || !root || rest.length || !existsSync(root)) {
    stderr(
      "usage: provision-prerequisites.mjs list <repo-root> [<rows of ecosystem-org-record.sh>]",
    );
    return 2;
  }
  const { installs, declared } = listInstalls(
    root,
    (m) => stderr(`provision-prerequisites: ${m}`),
    orgRows,
  );
  for (const { dir, names, lockfile } of installs)
    stdout([dir, names.join(", "), lockfile].join("\t"));
  const fallback = undeclaredRootLockfile(root, declared);
  if (fallback) stdout([".", "the root lockfile", fallback, "undeclared"].join("\t"));
  return 0;
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  process.exitCode = main(process.argv.slice(2));
}
