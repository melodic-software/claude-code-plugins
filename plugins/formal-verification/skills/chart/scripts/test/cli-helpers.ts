import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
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
