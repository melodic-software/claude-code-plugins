import assert from "node:assert/strict";
import { spawn, spawnSync } from "node:child_process";
import { once } from "node:events";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { setTimeout as sleep } from "node:timers/promises";
import { fileURLToPath } from "node:url";

export const here = path.dirname(fileURLToPath(import.meta.url));
export const corpus = path.join(here, "corpus");
export const read = (file: string) => fs.readFileSync(file, "utf8");

export function run(
  dir: string,
  {
    args = [],
    view = path.join(dir, "view.mjs"),
    java = path.join(here, "java.ts"),
    command = [process.execPath, path.join(here, "../statechart.ts")],
    env = {},
    cwd,
  }: {
    args?: string[];
    view?: string;
    java?: string;
    command?: string[];
    env?: NodeJS.ProcessEnv;
    cwd?: string;
  } = {},
) {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "statechart-cli-"));
  const out = path.join(tmp, "out");
  const log = path.join(tmp, "configs.log");
  const name = path.basename(dir);
  const [file, ...entry] = command;
  const r = spawnSync(
    file,
    [
      ...entry,
      path.join(dir, `${name}.tla`),
      ...(fs.existsSync(view) ? ["--view", view] : []),
      "--out",
      out,
      "--jar",
      "tla2tools.jar",
      "--java",
      java,
      ...args,
    ],
    {
      encoding: "utf8",
      cwd,
      env: {
        ...process.env,
        STATECHART_REPLAY: dir,
        STATECHART_LOG: log,
        ...env,
      },
    },
  );
  const configs: { [name: string]: string } = {};
  if (fs.existsSync(log))
    for (const c of read(log).split(/^## /m)) if (c) configs[c.slice(0, c.indexOf("\n"))] = c;
  const files = fs.existsSync(out) ? fs.readdirSync(out).sort() : [];
  return {
    ...r,
    out,
    files,
    configs,
    report: files.includes("report.md") ? read(path.join(out, "report.md")) : "",
  };
}

export function copyCase(name: string, edit: (dir: string) => void = () => {}) {
  const dir = path.join(fs.mkdtempSync(path.join(os.tmpdir(), "statechart-case-")), name);
  fs.cpSync(path.join(corpus, name), dir, { recursive: true });
  edit(dir);
  return dir;
}

export const named = (report: string) => {
  const files: string[] = [];
  for (const [file] of report.matchAll(/\btlc-\w+\.out\b/g))
    if (!files.includes(file)) files.push(file);
  return files;
};

export const writeView = (body: string) => {
  const view = path.join(fs.mkdtempSync(path.join(os.tmpdir(), "statechart-view-")), "view.mjs");
  fs.writeFileSync(view, body);
  return view;
};

export function startCommand(
  dir: string,
  parent: string,
  {
    java = path.join(here, "java.ts"),
    tmpdir = fs.mkdtempSync(path.join(os.tmpdir(), "statechart-tmpdir-")),
  }: { java?: string; tmpdir?: string } = {},
) {
  const name = path.basename(dir);
  const view = path.join(dir, "view.mjs");
  return spawn(
    process.execPath,
    [
      path.join(here, "../statechart.ts"),
      path.join(dir, `${name}.tla`),
      ...(fs.existsSync(view) ? ["--view", view] : []),
      "--out",
      path.join(parent, "out"),
      "--jar",
      "tla2tools.jar",
      "--java",
      java,
    ],
    {
      env: {
        ...process.env,
        STATECHART_REPLAY: dir,
        TMPDIR: tmpdir,
      },
      stdio: ["ignore", "pipe", "pipe"],
    },
  );
}

export async function signalWhile<T extends { dir: string; reached: (parent: string) => boolean }>(
  signal: NodeJS.Signals,
  setup: (fakes: string) => T & { java?: string },
) {
  const fakes = fs.mkdtempSync(path.join(os.tmpdir(), "statechart-fakes-"));
  const parent = fs.mkdtempSync(path.join(os.tmpdir(), "statechart-parent-"));
  const tmpdir = fs.mkdtempSync(path.join(os.tmpdir(), "statechart-tmpdir-"));
  const phase = setup(fakes);
  const child = startCommand(phase.dir, parent, { java: phase.java, tmpdir });
  let stderr = "";
  child.stderr.on("data", (chunk: Buffer) => (stderr += chunk));
  const closed = once(child, "close");
  const end = Date.now() + 60_000;
  while (!phase.reached(parent))
    assert.ok(Date.now() < end, "The command did not reach the phase.");
  child.kill(signal);
  const [status] = await closed;
  assert.equal(stderr, `${signal} stopped the check, so the command wrote nothing.\n`);
  assert.equal(status, 128 + os.constants.signals[signal]);
  assert.deepEqual(fs.readdirSync(parent), []);
  assert.deepEqual(fs.readdirSync(tmpdir), []);
  return phase;
}

export async function assertGone(pid: number) {
  for (let i = 0; ; i++) {
    let code: string | undefined;
    try {
      process.kill(pid, 0);
    } catch (error) {
      code = (error as NodeJS.ErrnoException).code;
      if (code !== "EPERM") {
        assert.equal(code, "ESRCH");
        return;
      }
    }
    assert.ok(
      i < 250,
      `Process ${pid} ${code ? "exited, but it was not reaped" : "is still running"}.`,
    );
    await sleep(20);
  }
}

export async function assertEmpty(dir: string) {
  for (let i = 0; i < 250 && fs.readdirSync(dir).length; i++) await sleep(20);
  assert.deepEqual(fs.readdirSync(dir), []);
}

export function gridCase(n: number) {
  const dir = path.join(fs.mkdtempSync(path.join(os.tmpdir(), "statechart-case-")), "Grid");
  fs.cpSync(path.join(here, "grid"), dir, { recursive: true });
  for (const run of ["ChartRun.out", "verdict-1.out"])
    fs.copyFileSync(path.join(corpus, "Login", run), path.join(dir, run));
  const id = (x: number, y: number) => String(1_000_000 + x * n + y);
  const lines = ["strict digraph DiskGraph {"];
  for (let x = 0; x < n; x++)
    for (let y = 0; y < n; y++) {
      lines.push(
        `${id(x, y)} [label="/\\\\ x = ${x}\\n/\\\\ y = ${y}"${x + y ? "" : ",style = filled"}]`,
      );
      if (x + 1 < n) lines.push(`${id(x, y)} -> ${id(x + 1, y)} [label="IncX"];`);
      if (y + 1 < n) lines.push(`${id(x, y)} -> ${id(x, y + 1)} [label="IncY"];`);
    }
  lines.push("}");
  fs.writeFileSync(path.join(dir, "graph.dot"), lines.join("\n"));
  return dir;
}

export function sleepyJava(fakes: string) {
  const java = path.join(fakes, "java.mjs");
  const pidFile = path.join(fakes, "java.pid");
  fs.writeFileSync(
    java,
    `#!/usr/bin/env node\nimport fs from "node:fs";\n` +
      `process.on("SIGTERM", () => {});\n` +
      `fs.writeFileSync(${JSON.stringify(`${pidFile}.tmp`)}, String(process.pid));\n` +
      `fs.renameSync(${JSON.stringify(`${pidFile}.tmp`)}, ${JSON.stringify(pidFile)});\n` +
      `setTimeout(() => {}, 60_000);\n`,
    { mode: 0o755 },
  );
  return { java, pidFile };
}
