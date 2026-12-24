import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

export const plugin = join(dirname(fileURLToPath(import.meta.url)), "..");

const AsyncFunction = Object.getPrototypeOf(async () => {}).constructor;

export function loadWorkflow(name, defaultReply) {
  const source = readFileSync(join(plugin, "workflows", name), "utf8");
  const body = source.replace(/^export const meta\b/m, "const meta");
  const fn = new AsyncFunction(
    "agent",
    "parallel",
    "pipeline",
    "phase",
    "log",
    "args",
    "budget",
    "workflow",
    body,
  );

  async function run(args, { reply } = {}) {
    const calls = [];
    const logs = [];
    const agent = async (prompt, opts = {}) => {
      calls.push({ prompt, opts });
      return (reply || defaultReply)(prompt, opts, defaultReply);
    };
    const parallel = async (thunks) => Promise.all(thunks.map((t) => t().catch(() => null)));
    const pipeline = async () => {
      throw new Error("not used");
    };
    const result = await fn(
      agent,
      parallel,
      pipeline,
      () => {},
      (m) => logs.push(m),
      args,
      { total: null },
      null,
    );
    return { result, calls, logs };
  }

  return { source, run };
}

export const data = (prompt, name) =>
  JSON.parse(prompt.match(new RegExp('<data name="' + name + '">\\n([\\s\\S]*?)\\n</data>'))[1]);

export const by = (calls, prefix) => calls.filter((c) => (c.opts.label || "").startsWith(prefix));

export const docsRawPage = (url, text, kind = "page") =>
  "docs-raw: url=" +
  url +
  " state=read format=markdown validated=yes sha256=" +
  "a".repeat(64) +
  " kind=" +
  kind +
  " bytes=" +
  Buffer.byteLength(text) +
  " body_sha256=" +
  createHash("sha256").update(text).digest("hex") +
  "\n" +
  text;

const bashJqProbe = spawnSync("bash", ["-c", "command -v jq >/dev/null && echo ok"], {
  encoding: "utf8",
});
export const requireBashJq = {
  skip:
    bashJqProbe.status === 0 && bashJqProbe.stdout.trim() === "ok"
      ? false
      : "bash or jq unavailable on this host",
};

export function runDocsRaw(fixtureDir, cacheDir, homeDir, args) {
  const env = {};
  for (const [k, v] of Object.entries(process.env)) {
    if (!k.startsWith("DOCS_CACHE_")) env[k] = v;
  }
  Object.assign(env, {
    HOME: homeDir,
    XDG_CONFIG_HOME: join(homeDir, "config"),
    FETCH_DOCS_FIXTURE_DIR: fixtureDir,
    DOCS_CACHE_DIR: cacheDir,
    FETCH_DOCS_CLAUDE_BIN: "",
  });
  const res = spawnSync("bash", [join(plugin, "scripts", "docs-raw.sh"), ...args], {
    encoding: "utf8",
    env,
  });
  assert.equal(res.status, 0, res.stderr);
  return res.stdout;
}
