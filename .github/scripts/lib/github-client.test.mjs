import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { test } from "node:test";

import { REPO_ROOT } from "./github-repo-root.mjs";

test("a read that rides out a short rate limit leaves the process green", () => {
  const script = `
    import { createGitHub } from "./.github/scripts/lib/github-client.mjs";
    const answers = [
      new Response('{"message":"You have exceeded a secondary rate limit."}', { status: 403, headers: { "retry-after": "1" } }),
      new Response('[{"number":7}]', { status: 200 }),
    ];
    const github = createGitHub({ token: "t", fetchImpl: async () => answers.shift() });
    console.log("read=" + JSON.stringify(await github("GET", "/repos/o/r/pulls")));
    process.exitCode = 0;
  `;
  const run = spawnSync(process.execPath, ["--input-type=module", "-e", script], {
    cwd: REPO_ROOT,
    encoding: "utf8",
    env: { ...process.env, RUNNER_TEMP: "", API_BUDGET_HOLD: "" },
  });
  assert.match(run.stdout, /read=\[\{"number":7\}\]/);
  assert.doesNotMatch(run.stdout, /::error::/);
  assert.equal(run.status, 0);
});

test("one limit stops every helper in the process, and the process exits red unless the step holds", () => {
  const script = `
    import { createGitHub } from "./.github/scripts/lib/github-client.mjs";
    let sent = 0;
    const fetchImpl = async () => {
      sent += 1;
      return new Response(JSON.stringify({ message: "API rate limit exceeded" }), {
        status: 403,
        headers: { "x-ratelimit-remaining": "0", "x-ratelimit-reset": String(Math.floor(Date.now() / 1000) + 3600), "x-ratelimit-limit": "5000" },
      });
    };
    const github = createGitHub({ token: "t", fetchImpl });
    await github("GET", "/repos/o/r").catch(() => {});
    const second = createGitHub({ token: "t", fetchImpl });
    const refused = await second("GET", "/repos/o/r/pulls").then(() => "sent", (error) => error.name);
    console.log("sent=" + sent + " refused=" + refused);
    process.exitCode = 0;
  `;
  const root = REPO_ROOT;
  const run = (hold) =>
    spawnSync(process.execPath, ["--input-type=module", "-e", script], {
      cwd: root,
      encoding: "utf8",
      env: { ...process.env, RUNNER_TEMP: "", API_BUDGET_HOLD: hold },
    });
  const red = run("");
  assert.match(red.stdout, /sent=1 refused=RateLimitStop/);
  assert.match(
    red.stdout,
    /::error::GET \/repos\/o\/r|::error::GET https:\/\/api\.github\.com\/repos\/o\/r /,
  );
  assert.equal(red.status, 1);
  const held = run("1");
  assert.match(held.stdout, /sent=1 refused=RateLimitStop/);
  assert.match(
    held.stdout,
    /::notice::GET https:\/\/api\.github\.com\/repos\/o\/r hit GitHub's core API rate limit/,
  );
  assert.doesNotMatch(held.stdout, /::error::/);
  assert.equal(held.status, 0);
});
