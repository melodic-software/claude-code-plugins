import { spawnSync } from "node:child_process";
import { statSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

import { resolveBash } from "../hooks/exec-bash.mjs";
import { parse } from "./yaml-subset.mjs";

const HERE = dirname(fileURLToPath(import.meta.url));
const NO_BASH = "observer-team: no bash found, so the repository layer was skipped.";
const WINDOWS_FIX =
  "Set CLAUDE_CODE_GIT_BASH_PATH to Git's bash.exe (System32\\bash.exe is the WSL relay and is never used).";
const NOT_A_REPO =
  /^default-branch-file: the root is (\$HOME or an ancestor of it|not inside a git working tree)$/;

export const section = (markdown, title = "Observer guidance") => {
  const lines = markdown.split(/\r?\n/);
  const start = lines.findIndex((l) => new RegExp(`^##\\s+${title}\\s*$`, "i").test(l));
  if (start < 0) return "";
  const rest = lines.slice(start + 1);
  const end = rest.findIndex((l) => /^#{1,2}\s/.test(l));
  return (end < 0 ? rest : rest.slice(0, end)).join("\n").trim();
};

export const observerMap = (yaml) => {
  const map = parse(yaml)?.observer;
  return map !== null && typeof map === "object" && !Array.isArray(map) ? map : {};
};

export const homeOf = (stderr) =>
  /default-branch-file: (\S+)\/session-flow\.yaml at /.exec(stderr)?.[1];

const isFile = (p) => {
  try {
    return statSync(p).isFile();
  } catch {
    return false;
  }
};

export const reader = ({
  env = process.env,
  platform = process.platform,
  exists = isFile,
  spawn = spawnSync,
} = {}) => {
  const bash = resolveBash(env, platform, exists);
  if (bash === null) return null;
  return (args) => {
    const r = spawn(bash, [join(HERE, "default-branch-file.sh"), ...args], {
      encoding: "utf8",
      timeout: 20_000,
    });
    const err = r.error
      ? `observer-team: the default-branch read failed: ${r.error.message}`
      : (r.stderr ?? "");
    return { code: r.status, out: r.stdout ?? "", err };
  };
};

export const team = (run = reader(), platform = process.platform) => {
  const out = { observer: {}, guidance: "", notes: [] };
  if (run === null) {
    out.notes.push(
      `${NO_BASH} ${platform === "win32" ? WINDOWS_FIX : "Install bash or put it on PATH."}`,
    );
    return out;
  }
  const yaml = run(["--plugin", "session-flow"]);
  if (yaml.code === 0) {
    try {
      out.observer = observerMap(yaml.out);
    } catch (err) {
      out.notes.push(`session-flow.yaml: ${err.message}`);
    }
  } else if (yaml.code !== 1 && !NOT_A_REPO.test(yaml.err.trim())) out.notes.push(yaml.err.trim());
  const home = homeOf(yaml.err);
  if (home !== undefined) {
    const md = run(["--path", `${home}/session-flow.md`]);
    if (md.code === 0) out.guidance = section(md.out);
  }
  return out;
};

if (process.argv[1] === fileURLToPath(import.meta.url))
  process.stdout.write(JSON.stringify(team()));
