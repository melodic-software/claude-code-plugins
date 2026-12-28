import fs from "node:fs";
import path from "node:path";

import { createNodeFsPort } from "./adapters.ts";
import { sharedSources } from "./assembler.ts";

// Why: shell and AWK consumers on main look up siblings relative to the sourcing script.
const checkout = createNodeFsPort(".");
for (const [alias, source] of sharedSources(checkout)) {
  const target = path.relative(path.dirname(alias), source);
  const existing = checkout.lstat(alias);
  if (existing?.isSymbolicLink && fs.readlinkSync(alias) === target) continue;
  if (existing) {
    const file = fs.statSync(source);
    const link = fs.lstatSync(alias);
    if (file.dev === link.dev && file.ino === link.ino) continue;
    throw new Error(`Expected a link from ${alias} to ${source}. Move the existing file aside.`);
  }
  checkout.mkdir(path.dirname(alias));
  if (process.platform === "win32") fs.linkSync(source, alias);
  else fs.symlinkSync(target, alias);
}
