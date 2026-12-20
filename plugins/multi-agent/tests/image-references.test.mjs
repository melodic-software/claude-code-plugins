import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(HERE, "../../..");

const readFlat = (relPath) =>
  readFileSync(path.join(REPO_ROOT, relPath), "utf8").replace(/\s+/g, " ");

test("route step 10 states Codex-only local reference-image boundary with no delegate flag", () => {
  const route = readFlat("plugins/multi-agent/skills/route/SKILL.md");
  const step10 = route.split("10. **Image work and auto-delegation**")[1].split("11. **After reviewing")[0];

  assert.match(step10, /Reference images \(Codex only, for both automatic runs and the printed manual command\)/);
  assert.match(step10, /pass no `--image` flag to `delegate` or `external-agents`/);
  assert.match(step10, /PNG, JPEG, or WebP files whose path the user gave in this session/);
  assert.match(step10, /at most 5/);
  assert.match(step10, /Open each file with `Read` first and stop if it shows a credential or private data/);
  assert.match(step10, /sent to OpenAI unchanged, metadata included/);
  assert.match(step10, /`referenced_image_paths`/);
  assert.match(step10, /chosen product is `antigravity`, state that reference images are not supported there/);
});

test("vendors.md summarizes the Codex-only reference-image boundary", () => {
  const vendors = readFlat("plugins/multi-agent/reference/vendors.md");
  assert.match(vendors, /Reference images are Codex-only/);
  assert.match(vendors, /`referenced_image_paths`/);
  assert.match(vendors, /no `--image` flag on `delegate`/);
  assert.match(vendors, /not supported for Antigravity/);
});

test("ADR 0127 records the Codex-only amendment and flag-not-chosen decision", () => {
  const adr = readFlat(
    "docs/adr/0127-keep-routing-switches-in-config-layers-and-trial-outcomes-per-machine.md",
  );
  assert.match(adr, /## Amendment \(2026-12-20\): Codex-only local reference images by path in the prompt/);
  assert.match(adr, /no `--image` or `-i` flag is added to `delegate`/);
  assert.match(adr, /`referenced_image_paths`/);
  assert.match(adr, /sent to OpenAI unchanged, metadata included/);
  assert.match(adr, /Option not chosen:/);
});

test("icons.md item 10 points to route step 10 and aiforui-course.md moves L21 out of Deferred", () => {
  const icons = readFlat("plugins/user-interface/reference/types/web/icons.md");
  assert.match(icons, /`\/multi-agent:route` \(if enabled\) step 10/);

  const course = readFileSync(path.join(REPO_ROOT, "docs/upstream/aiforui-course.md"), "utf8");
  const deferred = course.split("## Deferred")[1];
  assert.doesNotMatch(deferred, /^\| L21 \|/m);
  assert.match(course, /passing reference images along: Codex-only by absolute path in the prompt under `\/multi-agent:route` step 10/);
});
