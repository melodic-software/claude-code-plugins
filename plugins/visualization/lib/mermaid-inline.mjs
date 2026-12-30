#!/usr/bin/env node
import { createHash } from "node:crypto";
import {
  existsSync,
  mkdirSync,
  readFileSync,
  realpathSync,
  renameSync,
  writeFileSync,
} from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

export const PIN = {
  url: "https://cdn.jsdelivr.net/npm/mermaid@13.0.0/dist/mermaid.min.js",
  integrity: "sha256-v4VTMtkJyKXsmUwXPgEhEN6gCf8fxdVizXNqdtSXG8U=",
};

const MARKER = /<!--\s*mermaid:\s*(.+?)\s*-->/g;
const REMOTE =
  /<script\b[^>]*\bsrc\s*=\s*["']?\s*(?:https?:)?\/\/|\bimport\s*\(\s*["'`]\s*(?:https?:)?\/\/|\bfrom\s+["']\s*(?:https?:)?\/\//i;

export const versionOf = (url) => /\/mermaid@([^/]+)\//.exec(url)?.[1];
const pinInfo = (pin) => ({ version: versionOf(pin.url), integrity: pin.integrity });
export const bundlePath = (dataDir, pin = PIN) =>
  join(dataDir, "mermaid", `mermaid-${versionOf(pin.url)}.min.js`);

function hashOf(bytes, like) {
  const algorithm = like.slice(0, like.indexOf("-"));
  return `${algorithm}-${createHash(algorithm).update(bytes).digest("base64")}`;
}

function verify(bytes, pin, what) {
  const got = hashOf(bytes, pin.integrity);
  if (got !== pin.integrity)
    throw new Error(
      `${what} is ${got}, which does not match the pinned ${pin.integrity}, so it is refused`,
    );
}

function verifiedBytes(dataDir, pin) {
  const path = bundlePath(dataDir, pin);
  if (!existsSync(path)) {
    throw new Error(
      `the Mermaid ${versionOf(pin.url)} bundle is not installed in ${dataDir}; run once: node "${fileURLToPath(import.meta.url)}" install --data-dir "${dataDir}"`,
    );
  }
  const bytes = readFileSync(path);
  verify(bytes, pin, path);
  return { path, bytes };
}

export async function install(dataDir, { pin = PIN, fetchImpl = fetch } = {}) {
  const path = bundlePath(dataDir, pin);
  const done = { ...pinInfo(pin), path };
  if (status(dataDir, { pin }).ready) return { status: "present", ...done };
  const response = await fetchImpl(pin.url, { redirect: "error" });
  if (!response.ok) throw new Error(`GET ${pin.url} answered ${response.status}`);
  const bytes = Buffer.from(await response.arrayBuffer());
  verify(bytes, pin, pin.url);
  mkdirSync(dirname(path), { recursive: true });
  writeFileSync(`${path}.tmp`, bytes);
  renameSync(`${path}.tmp`, path);
  return { status: "installed", ...done };
}

export function status(dataDir, { pin = PIN } = {}) {
  try {
    const { path } = verifiedBytes(dataDir, pin);
    return { ready: true, ...pinInfo(pin), path };
  } catch (error) {
    return { ready: false, ...pinInfo(pin), reason: error.message };
  }
}

const escapeHtml = (text) =>
  text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");

// Script element content restrictions:
// https://html.spec.whatwg.org/multipage/scripting.html#restrictions-for-contents-of-script-elements
function runtime(bytes, pin) {
  return [
    `<script>/* mermaid ${versionOf(pin.url)} ${pin.integrity}, embedded by visualization's mermaid-inline.mjs */`,
    `(0, eval)(new TextDecoder().decode(Uint8Array.from(atob("${bytes.toString("base64")}"), (c) => c.charCodeAt(0))));`,
    'mermaid.initialize({ startOnLoad: false, securityLevel: "strict", theme: matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "default" });',
    "mermaid.run();",
    "</script>",
  ].join("\n");
}

export function embed({ dataDir, input, output, pin = PIN }) {
  const draft = readFileSync(input, "utf8");
  if (REMOTE.test(draft))
    throw new Error(
      `${input} loads a script or module from the network; a local page must be self-contained`,
    );
  const fileOf = (name) => resolve(dirname(input), name);
  const files = [...draft.matchAll(MARKER)].map((m) => fileOf(m[1]));
  if (!files.length) throw new Error(`${input} has no <!-- mermaid: <file> --> marker to render`);
  const other = files.find((file) => !/\.(mmd|mermaid)$/.test(file));
  if (other) throw new Error(`${other} is not a .mmd or .mermaid file`);
  const { bytes } = verifiedBytes(dataDir, pin);
  const body = draft.replace(
    MARKER,
    (_, name) => `<pre class="mermaid">${escapeHtml(readFileSync(fileOf(name), "utf8"))}</pre>`,
  );
  const close = body.search(/<\/body>/i);
  const page =
    close < 0
      ? `${body}\n${runtime(bytes, pin)}\n`
      : `${body.slice(0, close)}${runtime(bytes, pin)}\n${body.slice(close)}`;
  writeFileSync(output, page);
  return { blocks: files.length, ...pinInfo(pin), output };
}

class UsageError extends Error {}

function parse(argv) {
  const [mode, ...rest] = argv;
  const opts = {};
  for (let i = 0; i < rest.length; i++) {
    const key = { "--data-dir": "dataDir", "--in": "input", "--out": "output" }[rest[i]];
    if (!key || !rest[i + 1]) throw new UsageError(`unexpected argument ${rest[i]}`);
    opts[key] = rest[++i];
  }
  if (!["install", "status", "embed"].includes(mode)) throw new UsageError(`unknown mode ${mode}`);
  if (!opts.dataDir || opts.dataDir.startsWith("${"))
    throw new UsageError("--data-dir needs the plugin data directory");
  if (mode === "embed" && (!opts.input || !opts.output))
    throw new UsageError("embed needs --in and --out");
  return { mode, ...opts };
}

if (
  process.argv[1] &&
  existsSync(process.argv[1]) &&
  realpathSync(process.argv[1]) === realpathSync(fileURLToPath(import.meta.url))
) {
  let opts;
  try {
    opts = parse(process.argv.slice(2));
  } catch (error) {
    console.error(
      `${error.message}\nusage: mermaid-inline.mjs install|status --data-dir <dir>\n       mermaid-inline.mjs embed --data-dir <dir> --in <draft> --out <page>`,
    );
    process.exit(2);
  }
  try {
    if (opts.mode === "status") {
      const r = status(opts.dataDir);
      process.stdout.write(`${JSON.stringify(r)}\n`);
      process.exitCode = r.ready ? 0 : 1;
    } else {
      const r = opts.mode === "install" ? await install(opts.dataDir) : embed(opts);
      process.stdout.write(`${JSON.stringify(r)}\n`);
    }
  } catch (error) {
    console.error(`mermaid-inline: ${error.message}`);
    process.exitCode = 1;
  }
}
