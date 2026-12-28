#!/usr/bin/env node
import { spawn } from "node:child_process";
import { existsSync, readFileSync, realpathSync } from "node:fs";
import { homedir } from "node:os";
import path from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";

import { rootsFromSettings } from "../lib/enabled-plugin-roots.mjs";
import {
  managedSettingsFiles,
  readOperatorOptions,
  resolveInstall,
} from "../lib/plugin-options.mjs";
import { loadManifest } from "../lib/prerequisites.mjs";

const CHILD_TIMEOUT_MS = 10_000;
const STDERR_CAPTURE_CHARS = 2048;
const NOTICE_DETAIL_CHARS = 160;
const ERROR_LINE = /^\w*Error\b.*:/;
const OWN_ROOT = path.dirname(path.dirname(realpathSync(fileURLToPath(import.meta.url))));

export function configDir(ownRoot, env) {
  const { userSettings } = resolveInstall(ownRoot);
  if (userSettings) return path.dirname(userSettings);
  return env.CLAUDE_CONFIG_DIR || path.join(env.HOME || homedir(), ".claude");
}

function gateValue(root, install, gate, managed) {
  const key = gate.toLowerCase();
  const set = readOperatorOptions(install, managed, [key], { booleans: true })[key];
  if (set) return set.value;
  try {
    const fallback = JSON.parse(
      readFileSync(path.join(root, ".claude-plugin", "plugin.json"), "utf8"),
    ).userConfig?.[key]?.default;
    return fallback === undefined ? undefined : String(fallback);
  } catch {
    return undefined;
  }
}

export function planProbes(roots, config, managed, env) {
  const base = Object.fromEntries(
    Object.entries(env).filter(
      ([k]) => !k.startsWith("CLAUDE_PLUGIN_OPTION_") && k !== "CLAUDE_PLUGIN_DATA",
    ),
  );
  const plan = [];
  for (const root of roots) {
    if (!existsSync(path.join(root, "lib", "prerequisites.mjs"))) continue;
    const { manifest, errors, absent } = loadManifest(root);
    if (absent || errors.length || !manifest.session_probe) continue;
    const install = resolveInstall(root);
    const gate = manifest.session_probe.run_if_unset_or_true;
    if (gate) {
      let value;
      try {
        value = gateValue(root, install, gate, managed);
      } catch {
        continue;
      }
      if (value !== undefined && value !== "" && value !== "true") continue;
    }
    const childEnv = { ...base, CLAUDE_PLUGIN_ROOT: root };
    try {
      const autoRefresh = gateValue(root, install, "GIT_HOOKS_AUTO_REFRESH", managed);
      if (autoRefresh === "true") childEnv.CLAUDE_PLUGIN_OPTION_GIT_HOOKS_AUTO_REFRESH = "true";
    } catch {}
    if (install.pluginId) {
      childEnv.CLAUDE_PLUGIN_DATA = path.join(
        config,
        "plugins",
        "data",
        install.pluginId.replace(/[^A-Za-z0-9_-]/g, "-"),
      );
    }
    plan.push({ root, env: childEnv });
  }
  return plan;
}

function pluginLabel(root) {
  try {
    const name = JSON.parse(
      readFileSync(path.join(root, ".claude-plugin", "plugin.json"), "utf8"),
    ).name;
    if (typeof name === "string" && name) return name;
  } catch {}
  return path.basename(root);
}

function oneLine(raw) {
  let out = "";
  for (const ch of raw) {
    const code = ch.charCodeAt(0);
    out += code < 0x20 || code === 0x7f ? " " : ch;
  }
  return out.replace(/\s+/g, " ").trim();
}

function captureErrorLineAndTail() {
  let line = "";
  let errorLine = "";
  let tail = "";
  const endLine = () => {
    if (!errorLine && ERROR_LINE.test(line)) errorLine = line;
    tail = `${tail}${line}\n`.slice(-STDERR_CAPTURE_CHARS);
    line = "";
  };
  return {
    add(chunk) {
      const [rest, ...lines] = chunk.split("\n");
      line = (line + rest).slice(0, STDERR_CAPTURE_CHARS);
      for (const next of lines) {
        endLine();
        line = next.slice(0, STDERR_CAPTURE_CHARS);
      }
    },
    detail() {
      endLine();
      return errorLine
        ? oneLine(errorLine).slice(0, NOTICE_DETAIL_CHARS)
        : oneLine(tail).slice(-NOTICE_DETAIL_CHARS).trim();
    },
  };
}

function parseSystemMessages(stdout) {
  const messages = [];
  for (const line of stdout.split("\n")) {
    try {
      const message = JSON.parse(line).systemMessage;
      if (typeof message === "string" && message) messages.push(message);
    } catch {}
  }
  return messages;
}

function failureNotice(label, code, signal, detail) {
  if (signal) {
    return `plugin-diagnostics: prerequisite probe for ${label} stopped on ${signal} (timeout or signal).`;
  }
  if (code !== 0) {
    return `plugin-diagnostics: prerequisite probe for ${label} exited ${code}${detail ? `: ${detail}` : ""}.`;
  }
  return null;
}

function runProbe({ root, env }, input) {
  const label = pluginLabel(root);
  return new Promise((resolve) => {
    const child = spawn(
      process.execPath,
      [path.join(root, "lib", "prerequisites.mjs"), "probe", root],
      {
        env,
        stdio: ["pipe", "pipe", "pipe"],
        timeout: CHILD_TIMEOUT_MS,
      },
    );
    let out = "";
    const stderr = captureErrorLineAndTail();
    child.stdout.on("data", (chunk) => {
      out += chunk;
    });
    child.stderr.setEncoding("utf8");
    child.stderr.on("data", stderr.add);
    child.on("error", (e) => {
      resolve([
        `plugin-diagnostics: prerequisite probe failed to launch for ${label} (${e.code || e.message}).`,
      ]);
    });
    child.on("close", (code, signal) => {
      const messages = parseSystemMessages(out);
      if (messages.length === 0) {
        const notice = failureNotice(label, code, signal, stderr.detail());
        if (notice) messages.push(notice);
      }
      resolve(messages);
    });
    child.stdin.on("error", () => {});
    child.stdin.end(input);
  });
}

export async function main({ env = process.env, input = "", ownRoot = OWN_ROOT, managed } = {}) {
  const config = configDir(ownRoot, env);
  let managedFiles = managed;
  if (managedFiles === undefined) {
    try {
      managedFiles = managedSettingsFiles();
    } catch {
      return "";
    }
  }
  for (const file of managedFiles.filter((f) => existsSync(f))) {
    try {
      const plugins = JSON.parse(readFileSync(file, "utf8"))?.enabledPlugins ?? {};
      if (!Object.values(plugins).every((v) => typeof v === "boolean")) return "";
    } catch {
      return "";
    }
  }
  const { roots } = rootsFromSettings(config, env.CLAUDE_PROJECT_DIR || "", managedFiles);
  const plan = planProbes(roots, config, managedFiles, env);
  const results = await Promise.all(plan.map((probe) => runProbe(probe, input)));
  return results.flat().join("\n");
}

if (
  process.argv[1] &&
  realpathSync(process.argv[1]) === realpathSync(fileURLToPath(import.meta.url))
) {
  const input = process.stdin.isTTY ? "" : readFileSync(0, "utf8");
  const message = await main({ input }).catch((err) => {
    const detail = oneLine(err?.message || String(err)).slice(0, NOTICE_DETAIL_CHARS);
    return `plugin-diagnostics: prerequisites-fleet failed (${detail || "unknown error"}).`;
  });
  if (message) process.stdout.write(`${JSON.stringify({ systemMessage: message })}\n`);
}
