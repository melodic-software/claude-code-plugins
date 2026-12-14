// test-scope: .github/workflows/*.yml scripts/ci-deps/package.json
import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import { createRequire } from "node:module";
import { test } from "node:test";

const { parse } = createRequire(new URL("../../../scripts/ci-deps/package.json", import.meta.url))("yaml");
const dir = new URL("../../workflows/", import.meta.url);

test("a Claude step's preamble states the same minutes as its leg-timeout-minutes", () => {
  const checked = [];
  for (const file of readdirSync(dir).filter((name) => /\.ya?ml$/.test(name))) {
    const workflow = parse(readFileSync(new URL(file, dir), "utf8"));
    for (const [id, job] of Object.entries(workflow.jobs ?? {})) {
      for (const step of job.steps ?? []) {
        const stated = / (\d+) minutes\.$/.exec(String(step.with?.preamble ?? ""))?.[1];
        if (stated === undefined) continue;
        const where = `${file}#${id} "${step.name}"`;
        assert.equal(String(step.with["leg-timeout-minutes"]), stated, where);
        checked.push(where);
      }
    }
  }
  assert.ok(checked.length >= 12, `preamble steps checked: ${checked.length}`);
});
