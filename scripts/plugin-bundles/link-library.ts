import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";

import { createNodeFsPort } from "./adapters.ts";
import { sharedSources } from "./shared-sources.ts";

// Why: shell and AWK consumers on main look up siblings relative to the sourcing script.
for (const [alias, source] of sharedSources(createNodeFsPort("."))) {
  if (leadsTo(source, alias)) continue;
  if (isOldLink(alias)) fs.rmSync(alias);
  fs.mkdirSync(path.dirname(alias), { recursive: true });
  try {
    if (process.platform === "win32") fs.linkSync(source, alias);
    else fs.symlinkSync(path.relative(path.dirname(alias), source), alias);
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code !== "EEXIST") throw error;
    if (!leadsTo(source, alias)) {
      throw new Error(`Expected a link from ${alias} to ${source}. Move the existing file aside.`);
    }
  }
}

function isOldLink(alias: string): boolean {
  const entry = fs.lstatSync(alias, { throwIfNoEntry: false });
  if (process.platform === "win32") {
    return entry !== undefined && spawnSync("git", ["check-ignore", "-q", alias]).status === 0;
  }
  return entry?.isSymbolicLink() === true && fs.readlinkSync(alias).includes(".shared-files/");
}

function leadsTo(source: string, alias: string): boolean {
  const file = fs.statSync(source);
  const found = fs.statSync(alias, { throwIfNoEntry: false });
  return file.dev === found?.dev && file.ino === found.ino;
}
