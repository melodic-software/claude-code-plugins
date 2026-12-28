import { assertSafeRelativePath } from "./bundle-manifest.ts";
import type { FsPort } from "./ports.ts";
import { assertRegularFileNoSymlink } from "./regular-file.ts";

export function sharedSources(fs: FsPort): ReadonlyMap<string, string> {
  const file = "package.json";
  const aliases = new Map<string, string>();
  if (!fs.exists(file)) return aliases;
  assertRegularFileNoSymlink(fs, file);
  const { imports } = JSON.parse(fs.readTextFile(file));
  for (const [key, target] of Object.entries(imports ?? {})) {
    if (
      !key.startsWith("#lib/") ||
      typeof target !== "string" ||
      !target.startsWith("./.shared-files/")
    )
      continue;
    const name = key.slice(1);
    const source = target.slice(2);
    assertSafeRelativePath(name, "alias", file, 1);
    assertSafeRelativePath(source, "source", file, 1);
    aliases.set(name, source);
  }
  return aliases;
}
