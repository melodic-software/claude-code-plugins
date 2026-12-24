import {
  chmodSync,
  closeSync,
  fchmodSync,
  constants as fsConstants,
  lstatSync,
  mkdirSync,
  openSync,
  realpathSync,
  writeFileSync,
} from "node:fs";
import { dirname } from "node:path";

import { pruneViews, resolveViewDir } from "./view-builder.mjs";

export function writeViewOutput(out, page) {
  const outDir = dirname(out);
  mkdirSync(outDir, { recursive: true, mode: 0o700 });
  if (!lstatSync(outDir).isDirectory()) {
    throw new Error(`refused: ${outDir} is not a plain directory`);
  }
  const writeFlags =
    fsConstants.O_WRONLY |
    fsConstants.O_CREAT |
    fsConstants.O_TRUNC |
    (fsConstants.O_NOFOLLOW || 0);
  const fd = openSync(out, writeFlags, 0o600);
  try {
    fchmodSync(fd, 0o600);
    writeFileSync(fd, page, "utf8");
  } finally {
    closeSync(fd);
  }
  const pluginData =
    typeof process.env.CLAUDE_PLUGIN_DATA === "string" ? process.env.CLAUDE_PLUGIN_DATA.trim() : "";
  if (pluginData) {
    const managedDir = resolveViewDir("work-items-views");
    let managedStat = null;
    try {
      managedStat = lstatSync(managedDir);
    } catch {
      managedStat = null;
    }
    if (managedStat?.isDirectory() && realpathSync(outDir) === realpathSync(managedDir)) {
      chmodSync(outDir, 0o700);
      pruneViews(outDir, { keepPaths: [out] });
    }
  }
}
