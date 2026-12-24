import { spawnSync } from "node:child_process";
import { mkdirSync, writeFileSync } from "node:fs";

const PIXEL_PNG =
  "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=";

export function check(name, cond, detail) {
  if (cond) {
    process.stdout.write(`ok: ${name}\n`);
    return;
  }
  console.error(`FAIL: ${name}${detail ? ` - ${detail}` : ""}`);
  process.exitCode = 1;
}

export function builderRunner(builderPath) {
  return (args, input = "", env = process.env) =>
    spawnSync(process.execPath, [builderPath, ...args], { input, encoding: "utf8", env });
}

export function brandFixture(work, { palette = [], logo }) {
  const brandRepo = `${work}/brand-repo`;
  const emptyHome = `${work}/empty-home`;
  mkdirSync(`${brandRepo}/docs/conventions`, { recursive: true });
  mkdirSync(`${brandRepo}/assets`, { recursive: true });
  mkdirSync(emptyHome, { recursive: true });
  spawnSync("git", ["init", "-q", brandRepo], { encoding: "utf8" });
  writeFileSync(`${brandRepo}/assets/logo.png`, Buffer.from(PIXEL_PNG, "base64"));
  const yaml = [
    "branding:",
    "  palette:",
    "    light:",
    '      bg: "#F8F4EC"',
    '      muted: "#595954"',
    ...palette.map((entry) => `      ${entry}`),
    '      fg: "#CCCCCC"',
    "  type:",
    '    sans: "IBM Plex Sans, sans-serif"',
    "  logo:",
    ...logo.map((entry) => `    ${entry}`),
  ];
  writeFileSync(`${brandRepo}/docs/conventions/rendered-views.yaml`, `${yaml.join("\n")}\n`);
  const envFor = (projectDir) => ({
    ...process.env,
    CLAUDE_PROJECT_DIR: projectDir,
    HOME: emptyHome,
    USERPROFILE: emptyHome,
    CLAUDE_PLUGIN_OPTION_BRANDING: "",
  });
  return { brandEnv: envFor(brandRepo), optEnv: envFor(emptyHome) };
}
