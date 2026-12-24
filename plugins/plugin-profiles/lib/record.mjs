import { createHash } from "node:crypto";
import { readdirSync, readFileSync, realpathSync } from "node:fs";
import { basename, dirname, join, resolve } from "node:path";
import { readJson, readText, removeFile, replaceFile } from "./atomic-file.mjs";

export const SCHEMA = 1;
export const ABSENT = "absent";
const SECTIONS = { enabledPlugins: "entries", skillOverrides: "skillOverrides" };

export function realPath(path) {
  for (let dir = resolve(path), rest = []; ; rest.unshift(basename(dir)), dir = dirname(dir)) {
    try {
      return join(realpathSync.native(dir), ...rest);
    } catch {
      if (dirname(dir) === dir) return resolve(path);
    }
  }
}

export function recordPath(home, settingsFile) {
  const key = createHash("sha256").update(realPath(settingsFile)).digest("hex");
  return join(home, "records", `${key}.json`);
}

export function readRecord(path) {
  try {
    return JSON.parse(readFileSync(path, "utf8"));
  } catch (error) {
    if (error.code === "ENOENT") return null;
    throw new Error(`the applied-profile record ${path} cannot be read (${error.code ?? error.message})`);
  }
}

export function findRecord(homes, settingsFile) {
  for (const home of homes) {
    const found = recordPath(home, settingsFile);
    const record = readRecord(found);
    if (record) return { path: recordPath(homes[0], settingsFile), found, record };
  }
  return { path: recordPath(homes[0], settingsFile), found: null, record: null };
}

export const holdsEveryEntry = (record, doc) => {
  const written = Object.entries(SECTIONS).flatMap(([key, section]) => Object.entries(record[section] ?? {}).map(([name, { after }]) => [key, name, after]));
  return written.length > 0 && written.every(([key, name, after]) => record.pending?.[name] !== undefined || (doc[key]?.[name] ?? ABSENT) === after);
};

export const changedSince = (record, doc) =>
  Object.entries(SECTIONS).flatMap(([key, section]) =>
    Object.entries(record[section])
      .map(([name, { before, after }]) => ({ name, current: doc[key]?.[name] ?? ABSENT, after, before }))
      .filter(({ name, current, after }) => current !== after && record.pending?.[name] === undefined));

export function stillWritten(record, doc) {
  const out = { ...record };
  for (const [key, section] of Object.entries(SECTIONS)) {
    out[section] = Object.fromEntries(
      Object.entries(record[section] ?? {}).filter(([name, { before, after }]) => {
        const now = doc[key]?.[name] ?? ABSENT;
        return record.pending?.[name] === undefined ? now === after : now !== before;
      }),
    );
  }
  return out;
}

export const recordText = (record) => `${JSON.stringify(record, null, 2)}\n`;
export const restoringRecord = (record, { restoredHash, fromHash }) => ({ ...record, phase: "restoring", restoredHash, fromHash });
export const deleteRecord = (path) => removeFile(path);

const restoredPath = (home, settingsFile) => join(home, "restored", basename(recordPath(home, settingsFile)));

export function restoredHashOf(homes, settingsFile) {
  for (const home of homes) {
    const hash = readJson(restoredPath(home, settingsFile))?.restoredHash;
    if (typeof hash === "string") return hash;
  }
  return null;
}

export const noteRestored = (home, settingsFile, restoredHash) => replaceFile(restoredPath(home, settingsFile), recordText({ schema: SCHEMA, settingsFile, restoredHash }));

export const forgetRestored = (homes, settingsFile) => {
  for (const home of homes) removeFile(restoredPath(home, settingsFile));
};

export function forgetStaleRestored(home, hashOfFile) {
  let names;
  try {
    names = readdirSync(join(home, "restored")).filter((name) => name.endsWith(".json") && !name.startsWith("."));
  } catch {
    return;
  }
  for (const name of names) {
    const path = join(home, "restored", name);
    const note = readJson(path);
    if (typeof note?.settingsFile !== "string" || hashOfFile(note.settingsFile) !== note.restoredHash) removeFile(path);
  }
}

class RecordChanged extends Error {}

export function swapRecord(path, expected, text) {
  try {
    replaceFile(path, text, {
      beforeRename: () => {
        if (readText(path) !== expected) throw new RecordChanged();
      },
    });
    return true;
  } catch (error) {
    if (error instanceof RecordChanged) return false;
    throw error;
  }
}

export function rollbackRecord(path, ours, previousText) {
  if (previousText !== null) return swapRecord(path, ours, previousText);
  if (readText(path) !== ours) return false;
  removeFile(path);
  return true;
}

export function baseline(doc, record) {
  const out = {};
  for (const [key, section] of Object.entries(SECTIONS)) {
    const entries = { ...doc[key] };
    for (const [name, { before }] of Object.entries(record?.[section] ?? {})) {
      if (before === ABSENT) delete entries[name];
      else entries[name] = before;
    }
    out[key] = entries;
  }
  return out;
}

export function nextRecord(previous, apply) {
  const record = {
    schema: SCHEMA,
    profile: apply.profile,
    target: apply.target,
    settingsFile: apply.settingsFile,
    appliedAt: apply.appliedAt,
    pluginVersion: apply.pluginVersion,
    phase: apply.phase,
    pending: apply.pending,
    createdFile: previous?.createdFile ?? !apply.exists,
    createdFolder: previous?.createdFolder ?? Boolean(apply.createdFolder),
    containers: previous?.containers ?? Object.fromEntries(Object.keys(SECTIONS).map((key) => [key, key in apply.doc])),
    installed: apply.installed,
  };
  for (const [key, section] of Object.entries(SECTIONS)) {
    const now = apply.doc[key] ?? {};
    const final = apply.final[key];
    const names = new Set([...Object.keys(previous?.[section] ?? {}), ...Object.keys(now), ...Object.keys(final)]);
    const entries = {};
    for (const name of names) {
      const before = previous?.[section]?.[name]?.before ?? now[name] ?? ABSENT;
      const after = final[name] ?? ABSENT;
      if (before !== after) entries[name] = { before, after };
    }
    record[section] = entries;
  }
  return record;
}

export function restoreEdits(record) {
  const edits = {};
  for (const [key, section] of Object.entries(SECTIONS)) {
    edits[key] = Object.fromEntries(Object.entries(record[section]).map(([name, { before }]) => [name, before === ABSENT ? null : before]));
  }
  return { edits, dropEmpty: Object.keys(SECTIONS).filter((key) => !record.containers[key]) };
}
