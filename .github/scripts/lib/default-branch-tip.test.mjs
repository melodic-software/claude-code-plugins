import assert from "node:assert/strict";
import { test } from "node:test";

import { readDefaultBranchTip, requireBehindTip } from "./default-branch-tip.mjs";
import { GitHubError } from "./github-client.mjs";

const REPOSITORY = "melodic-software/claude-code-plugins";
const HEAD_SHA = "1111111111111111111111111111111111111111";
const TIP_SHA = "3333333333333333333333333333333333333333";
const TAG_ROUTE = `GET /repos/${REPOSITORY}/git/ref/tags/main`;
const TIP_ROUTE = `GET /repos/${REPOSITORY}/git/ref/heads/main`;
const TIP_REF = { ref: "refs/heads/main", object: { sha: TIP_SHA, type: "commit" } };

function fakeGitHub(routes) {
  return async (method, apiPath) => {
    const key = `${method} ${apiPath}`;
    if (!(key in routes)) {
      throw new GitHubError(404, key);
    }
    const value = routes[key];
    if (value instanceof GitHubError) {
      throw value;
    }
    return structuredClone(value);
  };
}

test("default-branch tip: refused when a tag shares the branch name, the tip ref is wrong or unreadable, or the head is not behind it", async () => {
  const tip = (routes) =>
    readDefaultBranchTip(
      fakeGitHub({ [TIP_ROUTE]: TIP_REF, ...routes }),
      REPOSITORY,
      "main",
      "off-main",
    );
  assert.equal(await tip({}), TIP_SHA);
  for (const [label, routes, fault] of [
    [
      "a tag sharing the branch name",
      { [TAG_ROUTE]: { ref: "refs/tags/main", object: { sha: HEAD_SHA, type: "commit" } } },
      false,
    ],
    ["a tag lookup answered 500", { [TAG_ROUTE]: new GitHubError(500, "tag") }, true],
    [
      "a tip ref naming another branch",
      { [TIP_ROUTE]: { ...TIP_REF, ref: "refs/heads/main-old" } },
      false,
    ],
    [
      "a tip ref without a commit SHA",
      { [TIP_ROUTE]: { ...TIP_REF, object: { sha: "main" } } },
      false,
    ],
    ["a failed tip ref read", { [TIP_ROUTE]: new GitHubError(404, "tip") }, false],
  ]) {
    await assert.rejects(tip(routes), { reason: "off-main", fault }, label);
  }
  const compare = `GET /repos/${REPOSITORY}/compare/${HEAD_SHA}...${TIP_SHA}`;
  for (const status of ["ahead", "identical"]) {
    await requireBehindTip(
      fakeGitHub({ [compare]: { status } }),
      REPOSITORY,
      HEAD_SHA,
      TIP_SHA,
      "off-main",
    );
  }
  for (const status of ["diverged", "behind"]) {
    await assert.rejects(
      requireBehindTip(
        fakeGitHub({ [compare]: { status } }),
        REPOSITORY,
        HEAD_SHA,
        TIP_SHA,
        "off-main",
      ),
      { reason: "off-main" },
      status,
    );
  }
});
