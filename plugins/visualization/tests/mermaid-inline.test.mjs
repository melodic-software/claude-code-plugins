import { strict as assert } from "node:assert";
import { spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { after, describe, test } from "node:test";
import vm from "node:vm";
import { fileURLToPath } from "node:url";
import { bundlePath, embed, install, PIN, status, versionOf } from "../lib/mermaid-inline.mjs";

const CLI = join(dirname(fileURLToPath(import.meta.url)), "../lib/mermaid-inline.mjs");
const scratch = mkdtempSync(join(tmpdir(), "mermaid-inline-"));
after(() => rmSync(scratch, { recursive: true, force: true }));
let n = 0;
const fresh = () => {
  const dir = join(scratch, `d${++n}`);
  mkdirSync(dir, { recursive: true });
  return dir;
};

const BUNDLE = 'window.mermaid={initialize(){},run(){}};var s="</script><!--<script>";';
const sri = (text) => `sha256-${createHash("sha256").update(text).digest("base64")}`;
const pinFor = (body, version = "9.9.9") => ({ url: `https://cdn.jsdelivr.net/npm/mermaid@${version}/dist/mermaid.min.js`, integrity: sri(body) });
const fetchOf = (body, calls = []) => async (url, init) => {
  calls.push({ url, init });
  return { ok: true, status: 200, arrayBuffer: async () => Buffer.from(body) };
};
const installed = async (body = BUNDLE, pin = pinFor(BUNDLE)) => {
  const dataDir = fresh();
  await install(dataDir, { pin, fetchImpl: fetchOf(body) });
  return { dataDir, pin };
};
const draftWith = (dir, mmd, extra = "") => {
  writeFileSync(join(dir, "order.mmd"), mmd);
  const draft = join(dir, "draft.html");
  writeFileSync(draft, `<!doctype html><html><body><h1>Orders</h1><!-- mermaid: ${join(dir, "order.mmd")} -->${extra}</body></html>`);
  return draft;
};

describe("the recorded pin", () => {
  test("names the version and an SRI hash of the mermaid browser bundle", () => {
    assert.match(PIN.url, /^https:\/\/cdn\.jsdelivr\.net\/npm\/mermaid@\d+\.\d+\.\d+\/dist\/mermaid\.min\.js$/);
    assert.match(PIN.integrity, /^sha256-[A-Za-z0-9+/]{43}=$/);
    assert.equal(versionOf(PIN.url), /mermaid@([^/]+)\//.exec(PIN.url)[1]);
  });

  const cdnPinsRecord = join(dirname(dirname(dirname(dirname(fileURLToPath(import.meta.url))))), "lib", "cdn-pins", "pins.json");
  const inMarketplaceCheckout = { skip: existsSync(cdnPinsRecord) ? false : "not in the marketplace checkout" };

  test("equals the tarball-verified mermaid pin in lib/cdn-pins/pins.json", inMarketplaceCheckout, () => {
    const { cdn, packages } = JSON.parse(readFileSync(cdnPinsRecord, "utf8"));
    const { version, file, integrity } = packages.mermaid;
    assert.deepEqual(PIN, { url: `${cdn}mermaid@${version}/${file}`, integrity }, "copy the mermaid url and integrity from lib/cdn-pins/pins.json into PIN");
  });
});

describe("install", () => {
  test("stores the bundle under the data directory when its hash matches the pin", async () => {
    const dataDir = fresh();
    const pin = pinFor(BUNDLE);
    const calls = [];
    const r = await install(dataDir, { pin, fetchImpl: fetchOf(BUNDLE, calls) });
    assert.equal(r.status, "installed");
    assert.equal(r.version, "9.9.9");
    assert.equal(readFileSync(bundlePath(dataDir, pin), "utf8"), BUNDLE);
    assert.equal(calls[0].url, pin.url);
    assert.equal(calls[0].init.redirect, "error");
  });

  test("is a no-op when a verified copy is already there", async () => {
    const { dataDir, pin } = await installed();
    const calls = [];
    const r = await install(dataDir, { pin, fetchImpl: fetchOf(BUNDLE, calls) });
    assert.equal(r.status, "present");
    assert.equal(calls.length, 0);
  });

  test("refuses bytes whose hash differs from the pin and writes nothing", async () => {
    const dataDir = fresh();
    const pin = pinFor(BUNDLE);
    await assert.rejects(install(dataDir, { pin, fetchImpl: fetchOf(`${BUNDLE}/*tampered*/`) }), /does not match the pinned sha256-/);
    assert.equal(existsSync(bundlePath(dataDir, pin)), false);
  });
});

describe("status", () => {
  test("is ready with the version and hash of a verified copy", async () => {
    const { dataDir, pin } = await installed();
    assert.deepEqual(status(dataDir, { pin }), { ready: true, version: "9.9.9", integrity: pin.integrity, path: bundlePath(dataDir, pin) });
  });

  test("is not ready when nothing is installed, and names the install command", () => {
    const r = status(fresh(), { pin: pinFor(BUNDLE) });
    assert.equal(r.ready, false);
    assert.match(r.reason, /not installed/);
    assert.match(r.reason, /mermaid-inline\.mjs" install --data-dir/);
  });

  test("is not ready when the stored copy no longer matches the pin", async () => {
    const { dataDir, pin } = await installed();
    writeFileSync(bundlePath(dataDir, pin), `${BUNDLE}//changed`);
    const r = status(dataDir, { pin });
    assert.equal(r.ready, false);
    assert.match(r.reason, /does not match the pinned/);
  });

  test("is not ready for a copy of another version once the pin moves", async () => {
    const { dataDir } = await installed();
    const r = status(dataDir, { pin: pinFor(BUNDLE, "10.0.0") });
    assert.equal(r.ready, false);
  });
});

describe("embed", () => {
  test("replaces each marker with an escaped mermaid block and inlines the verified bundle", async () => {
    const { dataDir, pin } = await installed();
    const dir = fresh();
    const draft = draftWith(dir, "flowchart LR\n  A[a & <b>] --> B\n");
    const out = join(dir, "visualize.html");
    const r = embed({ dataDir, input: draft, output: out, pin });
    assert.equal(r.blocks, 1);
    assert.equal(r.version, "9.9.9");
    assert.equal(r.integrity, pin.integrity);
    const page = readFileSync(out, "utf8");
    assert.match(page, /<pre class="mermaid">flowchart LR\n {2}A\[a &amp; &lt;b&gt;\] --&gt; B\n<\/pre>/);
    assert.doesNotMatch(page, /<!-- mermaid:/);
    const encoded = Buffer.from(BUNDLE).toString("base64");
    assert.ok(page.includes(encoded), "the bundle bytes are carried verbatim, base64-encoded");
    assert.ok(page.includes(`mermaid 9.9.9 ${pin.integrity}`), "the page records the version and hash");
    assert.ok(page.indexOf(encoded) < page.indexOf("</body>"));
  });

  test("renders several markers in order, one file twice, with names read from beside the draft", async () => {
    const { dataDir, pin } = await installed();
    const dir = fresh();
    writeFileSync(join(dir, "a.mmd"), "first");
    writeFileSync(join(dir, "b.mermaid"), "second");
    const draft = join(dir, "draft.html");
    writeFileSync(draft, "<body><!-- mermaid: a.mmd --><!-- mermaid: b.mermaid --><!-- mermaid: a.mmd --></body>");
    const out = join(dir, "visualize.html");
    assert.equal(embed({ dataDir, input: draft, output: out, pin }).blocks, 3);
    const shown = [...readFileSync(out, "utf8").matchAll(/<pre class="mermaid">(.*?)<\/pre>/g)].map((m) => m[1]);
    assert.deepEqual(shown, ["first", "second", "first"]);
  });

  test("writes a page with no remote src, href or import", async () => {
    const { dataDir, pin } = await installed();
    const dir = fresh();
    const out = join(dir, "visualize.html");
    embed({ dataDir, input: draftWith(dir, "stateDiagram-v2\n  Pending --> Paid\n"), output: out, pin });
    const page = readFileSync(out, "utf8");
    assert.doesNotMatch(page, /\b(?:src|href)\s*=|\bimport\s*\(|\bfrom\s+["']|https?:\/\//i);
    assert.equal((page.match(/<\/script/gi) ?? []).length, 1, "the bundle cannot close its own script element");
  });

  test("the embedded script runs the bundle as a global and renders on load", async () => {
    const bundle = 'var mermaid = { initialize(o) { calls.push(["initialize", o.securityLevel, o.startOnLoad]); }, run() { calls.push(["run"]); } };';
    const { dataDir, pin } = await installed(bundle, pinFor(bundle));
    const dir = fresh();
    const out = join(dir, "visualize.html");
    embed({ dataDir, input: draftWith(dir, "flowchart LR\n  A --> B\n"), output: out, pin });
    const script = /<script>([\s\S]*?)<\/script>/.exec(readFileSync(out, "utf8"))[1];
    const context = vm.createContext({ calls: [], atob, TextDecoder, Uint8Array, matchMedia: () => ({ matches: false }) });
    vm.runInContext(script, context);
    assert.deepEqual(JSON.parse(JSON.stringify(context.calls)), [["initialize", "strict", false], ["run"]]);
  });

  test("refuses, writing nothing, when the stored bundle's hash changed", async () => {
    const { dataDir, pin } = await installed();
    writeFileSync(bundlePath(dataDir, pin), `${BUNDLE}//changed`);
    const dir = fresh();
    const out = join(dir, "visualize.html");
    assert.throws(() => embed({ dataDir, input: draftWith(dir, "flowchart LR\n  A --> B\n"), output: out, pin }), /does not match the pinned/);
    assert.equal(existsSync(out), false);
  });

  test("refuses a draft with no marker", async () => {
    const { dataDir, pin } = await installed();
    const dir = fresh();
    const draft = join(dir, "draft.html");
    writeFileSync(draft, "<html><body></body></html>");
    assert.throws(() => embed({ dataDir, input: draft, output: join(dir, "o.html"), pin }), /no <!-- mermaid: <file> --> marker/);
  });

  test("refuses a marker that names a file other than a Mermaid diagram", async () => {
    const { dataDir, pin } = await installed();
    const dir = fresh();
    writeFileSync(join(dir, "notes.txt"), "secret");
    const draft = join(dir, "draft.html");
    writeFileSync(draft, `<html><body><!-- mermaid: ${join(dir, "notes.txt")} --></body></html>`);
    assert.throws(() => embed({ dataDir, input: draft, output: join(dir, "o.html"), pin }), /not a \.mmd or \.mermaid file/);
  });

  test("refuses a draft that already loads a script from a URL", async () => {
    const { dataDir, pin } = await installed();
    const dir = fresh();
    const draft = draftWith(dir, "flowchart LR\n  A --> B\n", '<script src="https://cdn.example/x.js"></script>');
    assert.throws(() => embed({ dataDir, input: draft, output: join(dir, "o.html"), pin }), /loads .* from the network/);
  });
});

describe("command line", () => {
  test("status prints JSON and exits 1 when nothing is installed", () => {
    const r = spawnSync(process.execPath, [CLI, "status", "--data-dir", fresh()], { encoding: "utf8" });
    assert.equal(r.status, 1);
    assert.equal(JSON.parse(r.stdout).ready, false);
  });

  test("embed exits 1 with a reason and writes nothing when no bundle is installed", () => {
    const dir = fresh();
    const out = join(dir, "visualize.html");
    const r = spawnSync(process.execPath, [CLI, "embed", "--data-dir", fresh(), "--in", draftWith(dir, "flowchart LR\n  A --> B\n"), "--out", out], { encoding: "utf8" });
    assert.equal(r.status, 1);
    assert.match(r.stderr, /not installed/);
    assert.equal(existsSync(out), false);
  });

  test("a missing --data-dir is a usage error", () => {
    const r = spawnSync(process.execPath, [CLI, "status"], { encoding: "utf8" });
    assert.equal(r.status, 2);
  });
});
