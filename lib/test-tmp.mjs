import { spawnSync } from "node:child_process";
import { existsSync, mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

const dirs = [];

process.on("exit", () => {
  for (const dir of dirs) rmSync(dir, { recursive: true, force: true });
});

export function tempDir(prefix) {
  const dir = mkdtempSync(join(tmpdir(), prefix));
  dirs.push(dir);
  return dir;
}

function hasActiveBundles(bundlesPath) {
  if (!existsSync(bundlesPath)) return false;
  return readFileSync(bundlesPath, "utf8")
    .split(/\r?\n/)
    .some((line) => line.replace(/#.*/, "").trim().length > 0);
}

export function shippedPluginsDir(libDir) {
  const repoRoot = join(libDir, "..");
  const testRoot = join(repoRoot, ".dist", "test-root");
  if (process.env.PLUGIN_TEST_ASSEMBLED_ROOT && existsSync(join(testRoot, ".assembled-all"))) {
    return join(testRoot, "plugins");
  }
  const bundles = join(repoRoot, "scripts", "plugin-bundles.txt");
  const ensure = join(repoRoot, "scripts", "ensure-assembled-plugins.sh");
  if (hasActiveBundles(bundles) && existsSync(ensure)) {
    const env = { ...process.env };
    delete env.PLUGIN_TEST_ASSEMBLED_ROOT;
    const res = spawnSync("bash", [ensure, "--all"], { cwd: repoRoot, encoding: "utf8", env });
    if (res.status !== 0) {
      throw new Error(`ensure-assembled-plugins.sh --all failed (status ${res.status}): ${res.stderr?.trim() || ""}`);
    }
    return join(testRoot, "plugins");
  }
  return join(repoRoot, "plugins");
}
