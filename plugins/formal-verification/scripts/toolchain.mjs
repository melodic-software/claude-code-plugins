#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import {
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  renameSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { basename, dirname, isAbsolute, join, relative, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";

import { droppedLine, isMain, resolveSettings } from "./settings.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const USAGE =
  "usage: toolchain.mjs <check|check-jar|resolve|install model-checker|install renderer> [--data-dir D] [--jar F] [--java F] [--runtime F] [--project-dir P]";

export const RELEASES = JSON.parse(readFileSync(join(here, "..", "releases.json"), "utf8"));
export const MAX_DOWNLOAD_BYTES = 100 * 1024 * 1024;
export const DOWNLOAD_TIMEOUT_MS = 300_000;

const VERSION = /^[0-9A-Za-z.+-]+$/;
const PACKAGE = /^(?:@[a-z0-9-~][a-z0-9-._~]*\/)?[a-z0-9-~][a-z0-9-._~]*$/;
const SOURCE_KEY = /\.(url|sha256|integrity)$/;

const given = (v) => (!v || v.startsWith("${") ? null : v);

export function settings(projectDir) {
  const { values, layers, dropped } = resolveSettings(projectDir);
  if (dropped.length) process.stderr.write(`${droppedLine(dropped)}\n`);
  for (const layer of layers) {
    (layer.error_keys ?? []).forEach((key, i) => {
      if (key && SOURCE_KEY.test(key))
        throw new Error(
          `${layer.path ?? layer.name} sets ${key}. Download sources and checksums come only from the plugin's releases.json, never from the repository.`,
        );
      process.stderr.write(`settings: ${layer.errors[i]}\n`);
    });
  }
  return values;
}

export function release(kind, s, releases = RELEASES) {
  const renderer = kind === "renderer" ? s.renderer : null;
  const { version } = renderer ?? s.model_checker;
  if (!VERSION.test(version))
    throw new Error(`${kind} version ${JSON.stringify(version)} is not a version.`);
  if (renderer && !PACKAGE.test(renderer.package))
    throw new Error(
      `renderer package ${JSON.stringify(renderer.package)} is not an npm package name.`,
    );
  const key = renderer ? `${renderer.package}@${version}` : version;
  const table = releases[renderer ? "renderer" : "model_checker"] ?? {};
  const entry = Object.hasOwn(table, key) ? table[key] : undefined;
  if (!entry)
    throw new Error(
      `No pinned checksum for ${kind} ${key}. The plugin's releases.json pins: ${Object.keys(table).join(", ") || "none"}.`,
    );
  return entry;
}

export function within(base, target) {
  const rel = relative(resolve(base), resolve(target));
  if (rel === "" || rel.startsWith("..") || isAbsolute(rel))
    throw new Error(`${target} is outside ${base}; nothing was written.`);
  return target;
}

export const jarPath = (dataDir, version) =>
  within(dataDir, join(dataDir, "toolchain", `tla2tools-${version}.jar`));
export const rendererDir = (dataDir, pkg, version) =>
  within(dataDir, join(dataDir, "renderer", `${pkg}-${version}`));

const sha256 = (file) => createHash("sha256").update(readFileSync(file)).digest("hex");
const sri512 = (file) =>
  `sha512-${createHash("sha512").update(readFileSync(file)).digest("base64")}`;

export function javaMajor(text) {
  const m = /version "(\d+)(?:\.(\d+))?/.exec(text);
  if (!m) return null;
  return m[1] === "1" && m[2] ? Number(m[2]) : Number(m[1]);
}

const fromCaller = (file) => (/[\\/]/.test(file) ? resolve(file) : file);

function probeJava(java) {
  const r = spawnSync(fromCaller(java), ["-version"], { encoding: "utf8", cwd: here });
  if (r.error) return { found: false, detail: `${java} was not found` };
  return { found: true, major: javaMajor(`${r.stdout}${r.stderr}`) };
}

const RUNTIMES =
  "Node with TypeScript support (22.18 to 22.x, or 23.6 or later), Bun 1.1.5 or later, or Deno 2.0 or later";
const ver = (maj, min, pat) => maj * 1_000_000 + min * 1_000 + pat;
const runtimeOk = {
  node: (n) => n >= ver(23, 6, 0) || (n >= ver(22, 18, 0) && n < ver(23, 0, 0)),
  bun: (n) => n >= ver(1, 1, 5),
  deno: (n) => n >= ver(2, 0, 0),
};
const runsTypeScript = (node) =>
  spawnSync(node, ["-e", "process.exit(process.features.typescript ? 0 : 1)"], { cwd: here })
    .status === 0;
const runtimeKind = (file) =>
  basename(file).startsWith("bun") ? "bun" : basename(file).startsWith("deno") ? "deno" : "node";

function probeRuntime(runtime) {
  const file = fromCaller(runtime);
  const r = spawnSync(file, ["--version"], { encoding: "utf8", cwd: here });
  if (r.error || r.status !== 0)
    return { found: false, detail: `${runtime} --version did not run` };
  const line = r.stdout.trim().split("\n")[0];
  const [, a, b, c] = /(\d+)\.(\d+)\.(\d+)/.exec(line) ?? [];
  const kind = runtimeKind(runtime);
  if (!a || !runtimeOk[kind](ver(Number(a), Number(b), Number(c))))
    return { found: false, detail: `${runtime} is ${line}` };
  if (kind === "node" && !runsTypeScript(file))
    return { found: false, detail: `${runtime} is ${line} without TypeScript support` };
  return { found: true, detail: `${runtime} ${line}` };
}

export function inspectModelChecker({ dataDir, jar, settings: s, releases = RELEASES }) {
  let installed = null;
  let pin = null;
  let unpinned = null;
  try {
    pin = release("model-checker", s, releases);
    installed = dataDir ? jarPath(dataDir, s.model_checker.version) : null;
  } catch (error) {
    unpinned = error.message;
  }
  const theJar = jar ?? installed;
  const row = (status, detail) => ({ status, id: "model-checker", detail, jar: theJar });
  if (!jar && unpinned) return row("FAIL", unpinned);
  if (!theJar) return row("FAIL", "No jar: pass --data-dir or set the model_checker_jar option.");
  if (!existsSync(theJar))
    return row(
      "FAIL",
      `${theJar} is missing. Type /formal-verification:setup apply install-model-checker, or set the model_checker_jar option.`,
    );
  if (theJar === installed && sha256(theJar) !== pin.sha256)
    return row(
      "FAIL",
      `${theJar} does not match the pinned sha256. Type /formal-verification:setup apply install-model-checker to replace it.`,
    );
  return row("PASS", theJar);
}

const hasVersion = (manifest, version) =>
  existsSync(manifest) && JSON.parse(readFileSync(manifest, "utf8")).version === version;

function inspectRenderer({ dataDir, settings: s, releases }) {
  const { package: name, version } = s.renderer;
  const row = (status, detail) => ({ status, id: "renderer", detail });
  let pkg = null;
  try {
    release("renderer", s, releases);
    pkg = dataDir
      ? join(rendererDir(dataDir, name, version), "node_modules", name, "package.json")
      : null;
  } catch (error) {
    return row("INFO", error.message);
  }
  if (pkg && hasVersion(pkg, version)) return row("PASS", dirname(pkg));
  return row(
    "INFO",
    `${name} ${version} is not installed; it is needed only for an image of a chart. Type /formal-verification:setup apply install-renderer.`,
  );
}

const print = (line) => process.stdout.write(`${line}\n`);

function inspectRuntime(runtime) {
  let rt;
  for (const candidate of runtime ? [runtime] : ["node", "bun", "deno"]) {
    rt = probeRuntime(candidate);
    if (rt.found) return { status: "PASS", id: "script-runtime", detail: rt.detail };
  }
  const none = runtime ? rt.detail : "no Node, Bun or Deno on PATH runs it";
  return {
    status: "FAIL",
    id: "script-runtime",
    detail: `${none}; the chart scripts need ${RUNTIMES}. Install one, or set the script_runtime option.`,
  };
}

function inspectJava(java, s) {
  const row = (status, detail) => ({ status, id: "java", detail });
  const found = probeJava(java);
  const min = Number(s.java.min_version);
  if (!found.found)
    return row(
      "FAIL",
      `${found.detail}. Install Java ${min} or later (for example ${s.java.distribution}), or set the java option. The plugin never installs Java.`,
    );
  if (found.major === null)
    return row("INFO", `${java}: could not read its version; Java ${min} or later is needed.`);
  if (found.major < min)
    return row("FAIL", `${java} is Java ${found.major}; Java ${min} or later is needed.`);
  return row("PASS", `${java} (Java ${found.major})`);
}

function assertUsable(s) {
  if (!/^[0-9]+$/.test(s.java.min_version))
    throw new Error(
      `java.min_version ${JSON.stringify(s.java.min_version)} is not a Java major version.`,
    );
  if (!/^[1-9][0-9]*[kKmMgG]?$/.test(s.bounds.heap))
    throw new Error(
      `bounds.heap ${JSON.stringify(s.bounds.heap)} is not a Java heap size such as 4g.`,
    );
}

export function inspect({ dataDir, jar, java, runtime, settings: s, releases = RELEASES }) {
  const runtimeRow = inspectRuntime(runtime);
  assertUsable(s);
  const j = java ?? "java";
  const javaRow = inspectJava(j, s);
  const {
    jar: foundJar,
    status,
    id,
    detail,
  } = inspectModelChecker({
    dataDir,
    jar,
    settings: s,
    releases,
  });
  const renderer = inspectRenderer({ dataDir, settings: s, releases });
  const rows = [runtimeRow, javaRow, { status, id, detail }, renderer];
  return { rows, jar: foundJar, java: j, runtime: runtime ?? null };
}

export async function download(
  url,
  dest,
  matches,
  what,
  { fetchImpl = fetch, maxBytes = MAX_DOWNLOAD_BYTES, timeoutMs = DOWNLOAD_TIMEOUT_MS } = {},
) {
  if (!url.startsWith("https:"))
    throw new Error(`${what}: ${url} is not an https URL; nothing was downloaded.`);
  const stage = mkdtempSync(join(dirname(dest), ".download-"));
  try {
    const tmp = join(stage, "file");
    const res = await fetchImpl(url, { signal: AbortSignal.timeout(timeoutMs) });
    if (!res.ok) throw new Error(`${what}: GET ${url} returned ${res.status}`);
    if (Number(res.headers.get("content-length") ?? 0) > maxBytes)
      throw new Error(`${what}: ${url} is larger than ${maxBytes} bytes; nothing was kept`);
    const parts = [];
    let size = 0;
    for await (const chunk of res.body) {
      size += chunk.length;
      if (size > maxBytes)
        throw new Error(`${what}: ${url} is larger than ${maxBytes} bytes; nothing was kept`);
      parts.push(chunk);
    }
    writeFileSync(tmp, Buffer.concat(parts));
    if (!matches(tmp))
      throw new Error(`${what}: ${url} does not match the pinned checksum; nothing was kept`);
    renameSync(tmp, dest);
  } finally {
    rmSync(stage, { recursive: true, force: true });
  }
}

export async function install(what, { dataDir, settings: s, releases = RELEASES, fetchImpl }) {
  if (!dataDir) throw new Error("install needs --data-dir");
  if (what === "model-checker") {
    const pin = release("model-checker", s, releases);
    const dest = jarPath(dataDir, s.model_checker.version);
    mkdirSync(dirname(dest), { recursive: true });
    if (existsSync(dest) && sha256(dest) === pin.sha256) return `${dest} (already present)`;
    await download(pin.url, dest, (f) => sha256(f) === pin.sha256, "model checker", { fetchImpl });
    return dest;
  }
  if (what === "renderer") {
    const r = s.renderer;
    const pin = release("renderer", s, releases);
    const dir = rendererDir(dataDir, r.package, r.version);
    const target = within(dataDir, join(dir, "node_modules", r.package));
    const manifest = join(target, "package.json");
    if (hasVersion(manifest, r.version)) return `${target} (already present)`;
    mkdirSync(dir, { recursive: true });
    const tarball = within(dataDir, join(dir, `${r.version}.tgz`));
    await download(pin.url, tarball, (f) => sri512(f) === pin.integrity, "renderer", { fetchImpl });
    rmSync(target, { recursive: true, force: true });
    mkdirSync(target, { recursive: true });
    const x = spawnSync(
      "tar",
      ["-xzf", tarball, "-C", target, "--strip-components=1", "--no-same-owner"],
      { encoding: "utf8", cwd: here },
    );
    rmSync(tarball, { force: true });
    if (x.status !== 0) {
      rmSync(target, { recursive: true, force: true });
      throw new Error(`renderer: tar could not unpack ${pin.url}: ${x.stderr.trim()}`);
    }
    return target;
  }
  throw new Error(`install takes model-checker or renderer, not ${what}`);
}

function printCheck(rows) {
  for (const { status, id, detail } of rows) print(`${status}\t${id}\t${detail}`);
  const failed = rows.filter((r) => r.status === "FAIL").length;
  print(failed ? `${failed} prerequisite(s) missing` : "toolchain ready");
  return failed ? 1 : 0;
}

function printResolved({ rows, jar, java, runtime }, { bounds, allowed_modules }) {
  const missing = rows.filter((r) => r.status === "FAIL").map((r) => r.id);
  if (missing.length) {
    console.error(`blocked: toolchain missing: ${missing.join(", ")}`);
    return 3;
  }
  for (const [key, value] of Object.entries({ jar, java, runtime }))
    if (/['"$`\p{Cc}]/u.test(value ?? ""))
      throw new Error(
        `${key} ${JSON.stringify(value)} has a quote, $, backquote or control character, which a shell command cannot take as written.`,
      );
  print(JSON.stringify({ jar, java, runtime, bounds, allowed_modules }));
  return 0;
}

async function main(argv) {
  const { values: o, positionals } = parseArgs({
    args: argv,
    allowPositionals: true,
    options: {
      "data-dir": { type: "string" },
      jar: { type: "string" },
      java: { type: "string" },
      runtime: { type: "string" },
      "project-dir": { type: "string" },
    },
  });
  const [mode, what] = positionals;
  const opts = {
    dataDir: given(o["data-dir"]),
    jar: given(o.jar),
    java: given(o.java),
    runtime: given(o.runtime),
    settings: settings(given(o["project-dir"]) ?? process.cwd()),
  };
  if (mode === "install") {
    print(await install(what, opts));
    return 0;
  }
  if (mode === "check-jar") {
    const row = inspectModelChecker(opts);
    print(`${row.status}\t${row.id}\t${row.detail}`);
    return row.status === "PASS" ? 0 : 1;
  }
  if (mode !== "check" && mode !== "resolve") throw new Error(USAGE);
  const found = inspect(opts);
  return mode === "check" ? printCheck(found.rows) : printResolved(found, opts.settings);
}

if (isMain(import.meta.url)) {
  main(process.argv.slice(2)).then(
    (code) => process.exit(code),
    (error) => {
      console.error(error.message);
      process.exit(
        error.message === USAGE || String(error.code).startsWith("ERR_PARSE_ARGS_") ? 2 : 1,
      );
    },
  );
}
