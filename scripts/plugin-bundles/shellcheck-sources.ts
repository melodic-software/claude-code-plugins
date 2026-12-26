import fs from "node:fs";
import path from "node:path";
import process from "node:process";

import { createNodeFsPort } from "./adapters.ts";
import { loadBundleManifest } from "./assembler.ts";

const [outDir, ...scripts] = process.argv.slice(2);
if (outDir === undefined) {
  throw new Error(
    "usage: shellcheck-sources.ts <folder that receives the bundled files> <script>...",
  );
}

const checkout = createNodeFsPort(process.cwd());
const { byPlugin } = loadBundleManifest(checkout).manifest;
const plugins = new Set(scripts.map((script) => /^plugins\/([^/]+)\//u.exec(script)?.[1] ?? ""));
for (const plugin of plugins) {
  for (const { canonical, destination } of byPlugin.get(plugin) ?? []) {
    if (checkout.lstat(destination) === null) {
      const target = path.join(outDir, destination);
      fs.mkdirSync(path.dirname(target), { recursive: true });
      fs.copyFileSync(canonical, target);
    }
  }
}
