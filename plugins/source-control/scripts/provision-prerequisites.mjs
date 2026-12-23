#!/usr/bin/env node
import { existsSync, readdirSync, readFileSync, statSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";
import { parse } from "../lib/yaml-subset.mjs";

export const RECORD_DIRS = ["docs/conventions/ecosystems", ".claude/ecosystems"];
const ORG_SUFFIX = ".org.yaml";
const LOCKFILES = new Set(["package-lock.json", "npm-shrinkwrap.json"]);

const isObject = (v) => v !== null && typeof v === "object" && !Array.isArray(v);

export function installError(install) {
  if (!isObject(install)) return "install must be an object";
  const extra = Object.keys(install).filter((k) => k !== "manager" && k !== "lockfile");
  if (extra.length) return `install holds an unknown key: ${extra.join(", ")}`;
  if (install.manager !== "npm") return "install.manager must be npm";
  const lock = install.lockfile;
  if (typeof lock !== "string" || lock === "") return "install.lockfile is required";
  if (path.posix.isAbsolute(lock) || lock.includes("\\") || lock.split("/").includes("..")) {
    return `install.lockfile "${lock}" must be a repo-relative path`;
  }
  if (!LOCKFILES.has(path.posix.basename(lock))) return `install.lockfile "${lock}" is not an npm lockfile`;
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

function recordFiles(root, warn) {
  const dirOf = new Map();
  for (const rel of RECORD_DIRS) {
    const dir = path.join(root, rel);
    if (!existsSync(dir) || !statSync(dir).isDirectory()) continue;
    for (const file of readdirSync(dir).filter((f) => f.endsWith(".yaml")).sort()) {
      if (rel !== RECORD_DIRS[0] && file.endsWith(ORG_SUFFIX)) {
        warn(`${rel}/${file} is not read: an org record is read only from ${RECORD_DIRS[0]}/, where the organization's sync writes it; delete this file`);
      } else if (!dirOf.has(file)) dirOf.set(file, rel);
      else warn(`${rel}/${file} is not read: ${dirOf.get(file)}/${file} takes its place`);
    }
  }
  return [...dirOf].map(([file, rel]) => ({ file, rel }));
}

const declaresInstall = (text) => /^\s*(- )?install:/m.test(text);

function withoutOverriddenKeys(orgRecord, overrides) {
  const kept = { ...orgRecord };
  if (overrides.some((record) => "gates" in record)) delete kept.gates;
  if (isObject(kept.requires)) {
    const overridden = new Set(overrides.flatMap((record) => (isObject(record.requires) ? Object.keys(record.requires) : [])));
    kept.requires = Object.fromEntries(Object.entries(kept.requires).filter(([command]) => !overridden.has(command)));
  }
  return kept;
}

function recordsOver(orgFile, files, root, warn) {
  const ecosystem = orgFile.slice(0, -ORG_SUFFIX.length);
  return files
    .filter(({ file }) => file === `${ecosystem}.yaml` || file === `${ecosystem}.local.yaml`)
    .flatMap(({ file, rel }) => {
      const text = readFileSync(path.join(root, rel, file), "utf8");
      try {
        const record = parse(text);
        return isObject(record) ? [record] : [];
      } catch (err) {
        if (!declaresInstall(text)) warn(`${rel}/${file}: not read (${err.message}); it overrides nothing in ${orgFile}. Correct the YAML in ${rel}/${file}; an edit to ${orgFile} does not fix this, because the sync overwrites it`);
        return [];
      }
    });
}

export function listInstalls(root, warn = () => {}) {
  const byDir = new Map();
  let declared = 0;
  const files = recordFiles(root, warn);
  for (const { file, rel } of files) {
    const where = `${rel}/${file}`;
    const text = readFileSync(path.join(root, rel, file), "utf8");
    if (!declaresInstall(text)) continue;
    let record;
    try {
      record = parse(text);
    } catch (err) {
      declared++;
      warn(`${where}: not read (${err.message}); its install entries are skipped`);
      continue;
    }
    if (file.endsWith(ORG_SUFFIX)) {
      const kept = withoutOverriddenKeys(record, recordsOver(file, files, root, warn));
      declared += installCount(record) - installCount(kept);
      record = kept;
    }
    for (const entry of entriesOf(record)) {
      if (!("install" in entry)) continue;
      declared++;
      const name = typeof entry.name === "string" ? entry.name : "(unnamed)";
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
  return ["npm-shrinkwrap.json", "package-lock.json"].find((f) => existsSync(path.join(root, f))) ?? "";
}

export function main(argv, out = {}) {
  const stdout = out.stdout ?? ((s) => process.stdout.write(`${s}\n`));
  const stderr = out.stderr ?? ((s) => process.stderr.write(`${s}\n`));
  const [mode, root, ...rest] = argv;
  if (mode !== "list" || !root || rest.length || !existsSync(root)) {
    stderr("usage: provision-prerequisites.mjs list <repo-root>");
    return 2;
  }
  const { installs, declared } = listInstalls(root, (m) => stderr(`provision-prerequisites: ${m}`));
  for (const { dir, names, lockfile } of installs) stdout([dir, names.join(", "), lockfile].join("\t"));
  const fallback = undeclaredRootLockfile(root, declared);
  if (fallback) stdout([".", "the root lockfile", fallback, "undeclared"].join("\t"));
  return 0;
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  process.exitCode = main(process.argv.slice(2));
}
