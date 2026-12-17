// test-scope: .github/workflows/*.yml scripts/ci-deps/package.json
import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import { createRequire } from "node:module";
import { test } from "node:test";
import { expandOptionsJson } from "./workflow-text.mjs";

const { parse } = createRequire(new URL("../../../scripts/ci-deps/package.json", import.meta.url))("yaml");
const dir = new URL("../../workflows/", import.meta.url);

test("a Claude step with leg-timeout-minutes states the same minutes in its preamble", () => {
  let checked = 0;
  for (const file of readdirSync(dir).filter((name) => /\.ya?ml$/.test(name))) {
    const workflow = parse(readFileSync(new URL(file, dir), "utf8"));
    for (const [id, job] of Object.entries(workflow.jobs ?? {})) {
      for (const step of job.steps ?? []) {
        const inputs = step.with ? expandOptionsJson(step.with) : {};
        const leg = inputs["leg-timeout-minutes"];
        if (leg === undefined) continue;
        const where = `${file}#${id} "${step.name}"`;
        const preamble = String(inputs.preamble ?? "").trimEnd();
        assert.ok(preamble, `${where}: no preamble`);
        const stated = [...preamble.matchAll(/\bturns and (\d+) minutes?\b/g)].map((match) => match[1]);
        assert.deepEqual(stated, [String(leg)], `${where}: preamble timeout minutes`);
        checked++;
      }
    }
  }
  assert.ok(checked > 0, "no step sets leg-timeout-minutes");
});
