// test-scope: .github/capabilities/upstream-changelog/select-unchecked-release.ts .github/capabilities/upstream-changelog/npm-latest-release.ts .github/scripts/upstream-apply-changelog/upstream-apply-changelog.mjs .github/workflows/on-claude-code-release.yml .github/workflows/_upstream-apply-changelog-scrub.yml .github/workflows/_upstream-apply-changelog-native.yml .github/actions/log-api-budget/rate-guard.mjs .github/scripts/lib/step-runtime.mjs .github/scripts/lib/workflow-text.mjs .github/scripts/pr-merge/merge-holds.mjs .github/scripts/pr-merge/merge-holds/*.mjs .github/scripts/pr-merge/hold-path-classes.json
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { test } from "node:test";

import { workflowText } from "../../scripts/lib/workflow-text.mjs";
import { main, selectRelease } from "./select-unchecked-release.ts";

const RELEASE = "2.1.350";
const ENV = { EVENT_NAME: "schedule", GITHUB_REPOSITORY: "o/r" };
const MAIN = { head_branch: "main", head_repository_id: 1, repository_id: 1 };
const FORK = { head_branch: "main", head_repository_id: 2, repository_id: 1 };

const npm = (version: unknown, status = 200): typeof fetch =>
  (async () => new Response(JSON.stringify({ version }), { status })) as typeof fetch;

type Stored = Readonly<Record<string, readonly object[]>>;

function artifacts(stored: Stored) {
  const paths: string[] = [];
  const listArtifacts = async (url: string): Promise<unknown> => {
    paths.push(url);
    const result = /name=on-claude-code-release-(.+)-2\.1\.350$/.exec(url)?.[1] ?? "";
    return { artifacts: stored[result] ?? [] };
  };
  return { paths, listArtifacts };
}

const upload = (workflowRun: object, expired = false): object => ({
  expired,
  workflow_run: workflowRun,
});
const DONE = [upload(MAIN)];

async function needed(stored: Stored): Promise<string[]> {
  const { scrub, flags } = await selectRelease(ENV, {
    fetchImpl: npm(RELEASE),
    listArtifacts: artifacts(stored).listArtifacts,
  });
  return [...(scrub ? ["scrub"] : []), ...(flags ? ["flags"] : [])];
}

test("a schedule runs each check until it passes once or fails twice on main", async () => {
  assert.deepEqual(await needed({}), ["scrub", "flags"]);
  assert.deepEqual(
    await needed({ "scrub-passed": DONE }),
    ["flags"],
    "a passed check is not run again",
  );
  assert.deepEqual(await needed({ "flags-passed": DONE }), ["scrub"]);
  assert.deepEqual(await needed({ "scrub-passed": DONE, "flags-passed": DONE }), []);
  assert.deepEqual(
    await needed({ "flags-failed": DONE }),
    ["scrub", "flags"],
    "one failure is tried again",
  );
  assert.deepEqual(
    await needed({ "flags-failed": [...DONE, ...DONE] }),
    ["scrub"],
    "two failures stop that check alone",
  );
  assert.deepEqual(
    await needed({ "scrub-passed": [upload(FORK)] }),
    ["scrub", "flags"],
    "a fork's artifact is not a result",
  );
  assert.deepEqual(
    await needed({ "scrub-passed": [upload(MAIN, true)] }),
    ["scrub", "flags"],
    "an expired artifact is not a result",
  );
});

test("a schedule asks for the results of the npm latest release by name", async () => {
  const { paths, listArtifacts } = artifacts({});
  await selectRelease(ENV, { fetchImpl: npm(RELEASE), listArtifacts });
  assert.deepEqual(
    paths,
    ["scrub-passed", "scrub-failed", "flags-passed", "flags-failed"].map(
      (result) =>
        `/repos/o/r/actions/artifacts?per_page=100&name=on-claude-code-release-${result}-${RELEASE}`,
    ),
  );
});

test("a run started by hand checks its release again and reads nothing", async () => {
  const { paths, listArtifacts } = artifacts({ "scrub-passed": DONE, "flags-passed": DONE });
  const manual = { ...ENV, EVENT_NAME: "workflow_dispatch", RELEASE_INPUT: RELEASE };
  const { scrub, flags } = await selectRelease(manual, { fetchImpl: npm("0"), listArtifacts });
  assert.deepEqual([scrub, flags], [true, true]);
  assert.deepEqual(paths, []);
  await assert.rejects(
    selectRelease({ ...manual, RELEASE_INPUT: "latest" }),
    /MAJOR\.MINOR\.PATCH/,
  );
});

test("a read that fails stops the run and starts no check", async () => {
  const dir = mkdtempSync(path.join(tmpdir(), "select-unchecked-release-"));
  try {
    const output = path.join(dir, "output");
    const listArtifacts = async (): Promise<unknown> => {
      throw new Error("GET artifacts answered 502");
    };
    for (const deps of [
      { fetchImpl: npm("", 503) },
      {
        fetchImpl: async () => {
          throw new Error("network unreachable");
        },
      },
      { fetchImpl: npm("next") },
      { fetchImpl: npm(RELEASE), listArtifacts },
    ]) {
      writeFileSync(output, "");
      assert.equal(await main({ ...ENV, GITHUB_OUTPUT: output }, deps), 1);
      assert.equal(readFileSync(output, "utf8"), "");
    }
    assert.equal(
      await main(
        { ...ENV, GITHUB_OUTPUT: output },
        {
          fetchImpl: npm(RELEASE),
          listArtifacts: artifacts({ "scrub-passed": DONE }).listArtifacts,
        },
      ),
      0,
    );
    assert.equal(
      readFileSync(output, "utf8"),
      `proceed=true\nrelease=${RELEASE}\nscrub=false\nflags=true\n`,
    );
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

const workflow = (name: string) =>
  workflowText(readFileSync(new URL(`../../workflows/${name}`, import.meta.url), "utf8"));
const jobOutputs = (name: string, job: string): Record<string, string> =>
  workflow(name).outputs(job);

test("each check that reached a result is recorded on its own, and one that did not pass fails the run", () => {
  const caller = workflow("on-claude-code-release.yml");
  assert.equal(
    jobOutputs("_upstream-apply-changelog-scrub.yml", "verify-env-scrub").result,
    "${{ steps.check.outputs.result }}",
  );
  assert.match(
    jobOutputs("_upstream-apply-changelog-native.yml", "read-release-models").result ?? "",
    /^\$\{\{ steps\.models\.outcome == 'success' && 'passed' \|\| steps\.models\.outcome == 'failure' && 'failed' \|\| '' \}\}$/,
  );
  const job = caller.job("record-result");
  const legs = [
    "verify-env-scrub",
    "verify-env-scrub-subscription",
    "verify-env-scrub-fallback",
  ].map((leg) => `needs.${leg}.outputs.result`);
  assert.ok(job.includes(`      SCRUB: \${{ ${legs.join(" || ")} }}\n`));
  assert.ok(job.includes("      FLAGS: ${{ needs.check-release-surfaces.outputs.result }}\n"));
  for (const [check, result] of [
    ["scrub", "SCRUB"],
    ["flags", "FLAGS"],
  ] as const) {
    const step = caller.stepNamed("record-result", `Record the ${check} result`);
    assert.equal(step.if, `env.${result} != ''`);
    assert.equal(
      step.inputs.name,
      `on-claude-code-release-${check}-\${{ env.${result} }}-\${{ env.RELEASE }}`,
    );
  }
  assert.equal(
    caller.stepNamed("record-result", "Fail when a check did not pass").if,
    "(needs.select-release.outputs.scrub == 'true' && env.SCRUB != 'passed') || (needs.select-release.outputs.flags == 'true' && env.FLAGS != 'passed')",
  );
});
