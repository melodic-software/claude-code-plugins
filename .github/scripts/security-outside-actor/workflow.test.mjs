// test-scope: .github/scripts/pr-merge/hold-path-classes.json
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

import { fetchAtPin, importAtPin } from "../lib/ci-workflows-at-pin.mjs";
import { admits } from "../lib/gate-expression.mjs";
import { workflowText } from "../lib/workflow-text.mjs";
import { OUTSIDE_ACTOR_LABEL } from "../pr-merge/merge-holds.mjs";

const text = readFileSync(
  new URL("../../workflows/intake-label-outside-actor-activity.yml", import.meta.url),
  "utf8",
);
const wf = workflowText(text);
const CALLER_REF = /intake-label-outside-actor-activity\.yml@(main|v1)/u.exec(text)?.[1] ?? "v1";
const unlabelCondition = wf.jobIf("apply-on-unlabel");
const labelCondition = wf.jobIf("label-outside-actor");
const labelJobConditions = [
  labelCondition,
  wf.jobIf("label-outside-actor-issue"),
  wf.jobIf("label-outside-actor-comment"),
  wf.jobIf("label-outside-actor-review"),
];

const REPOSITORY = "melodic-software/claude-code-plugins";
const runsJob =
  (condition) =>
  (event, eventName = event.pull_request ? "pull_request_target" : "issues") =>
    admits(condition, { github: { event, repository: REPOSITORY, event_name: eventName } });
const runsUnlabel = runsJob(unlabelCondition);
const runsLabel = (event, eventName = event.pull_request ? "pull_request_target" : "issues") => {
  const matched = labelJobConditions.filter((cond) => runsJob(cond)(event, eventName));
  assert.ok(matched.length <= 1, `at most one label job may match ${eventName}/${event.action}`);
  return matched.length === 1;
};
const runsAny = (event) => runsUnlabel(event) || runsLabel(event);

test("the five triggers and their types, unlabeled included where the label can be removed", () => {
  const on = text.slice(text.indexOf("\non:\n"), text.indexOf("\npermissions: {}\n"));
  const triggers = [...on.matchAll(/\n {2}([a-z_]+):.*\n {4}types: \[([a-z, ]+)\]/g)].map(
    (m) => `${m[1]} ${m[2]}`,
  );
  assert.deepEqual(triggers, [
    "issues opened, edited, reopened, unlabeled",
    "issue_comment created, edited",
    "pull_request_review submitted, edited",
    "pull_request_review_comment created, edited",
    "pull_request_target opened, edited, synchronize, reopened, unlabeled",
  ]);
});

test("Bot activity is skipped on same-repo events, admitted on fork and deleted-fork pull requests", () => {
  const fork = "stranger/claude-code-plugins";
  const app = { id: 9, type: "Bot" };
  const author = { id: 1, type: "User" };
  const event = (action, repo, association = "MEMBER") => ({
    action,
    sender: app,
    pull_request: {
      user: author,
      author_association: association,
      head: { repo: repo ? { full_name: repo } : null },
    },
  });
  for (const action of ["opened", "edited", "synchronize", "reopened"]) {
    assert.equal(
      runsLabel(event(action, fork, "NONE"), "pull_request_target"),
      true,
      `a Bot ${action} on an outsider's fork pull request`,
    );
    assert.equal(
      runsLabel(event(action, REPOSITORY), "pull_request_target"),
      false,
      `a Bot ${action} on our own branch`,
    );
    assert.equal(
      runsLabel(event(action, REPOSITORY, "NONE"), "pull_request_target"),
      false,
      `a Bot ${action} on our own branch, outsider author`,
    );
  }
  assert.equal(
    runsLabel(event("synchronize", null, "NONE"), "pull_request_target"),
    true,
    "a deleted fork fails closed",
  );
  for (const eventName of ["issues", "issue_comment"]) {
    assert.equal(
      runsLabel(
        { action: "opened", sender: app, issue: { user: author, author_association: "NONE" } },
        eventName,
      ),
      false,
      `a Bot on ${eventName}`,
    );
  }
});

test("removing security: outside-actor starts apply-on-unlabel for any sender; removing another label starts neither job", () => {
  assert.ok(
    unlabelCondition.includes(`github.event.label.name == '${OUTSIDE_ACTOR_LABEL}'`),
    "the unlabel gate names the label from merge-holds.mjs",
  );
  const ownPull = (association) => ({
    user: { id: 1 },
    author_association: association,
    head: { repo: { full_name: REPOSITORY } },
  });
  for (const sender of [
    { id: 1, type: "User" },
    { id: 2, type: "User" },
    { id: 9, type: "Bot" },
  ]) {
    for (const association of ["OWNER", "MEMBER", "NONE"]) {
      const label = { name: OUTSIDE_ACTOR_LABEL };
      assert.equal(
        runsUnlabel({ action: "unlabeled", label, sender, pull_request: ownPull(association) }),
        true,
        `${sender.type} ${sender.id} on a ${association} pull request`,
      );
      assert.equal(
        runsLabel({ action: "unlabeled", label, sender, pull_request: ownPull(association) }),
        false,
        "unlabeled does not start label-outside-actor",
      );
      assert.equal(
        runsUnlabel({
          action: "unlabeled",
          label,
          sender,
          issue: { user: { id: 1 }, author_association: association },
        }),
        true,
        `${sender.type} ${sender.id} on a ${association} issue`,
      );
      for (const other of ["needs-human", "bug"]) {
        assert.equal(
          runsAny({
            action: "unlabeled",
            label: { name: other },
            sender,
            issue: { user: { id: 1 }, author_association: association },
          }),
          false,
          `${other} removed`,
        );
      }
    }
  }
});

test("job-level gates skip OWNER/MEMBER same-author non-fork no-ops before allocating a runner and preserve every flag.mjs outside-actor case", async () => {
  const owner = { id: 1, type: "User" };
  const member = { id: 2, type: "User" };
  const outsider = { id: 3, type: "User" };
  const ownRepo = { full_name: REPOSITORY };
  const forkRepo = { full_name: "stranger/claude-code-plugins" };

  const mod = await importAtPin(CALLER_REF, ".github/actions/label-outside-actor/flag.mjs");
  const effective = (event, eventName) =>
    runsLabel(event, eventName) && mod.shouldProcessEvent(eventName, event, REPOSITORY);

  assert.equal(
    runsLabel(
      { action: "opened", sender: owner, issue: { user: owner, author_association: "OWNER" } },
      "issues",
    ),
    false,
    "OWNER opening own issue skips before runner boot",
  );
  assert.equal(
    runsLabel(
      {
        action: "created",
        sender: member,
        issue: { user: outsider, author_association: "NONE" },
        comment: { user: member, author_association: "MEMBER" },
      },
      "issue_comment",
    ),
    false,
    "MEMBER commenting on outsider issue skips before runner boot",
  );
  assert.equal(
    effective(
      {
        action: "created",
        sender: outsider,
        issue: { user: owner, author_association: "OWNER" },
        comment: { user: outsider, author_association: "NONE" },
      },
      "issue_comment",
    ),
    true,
  );
  assert.equal(
    runsLabel(
      {
        action: "submitted",
        sender: owner,
        pull_request: { user: outsider, author_association: "NONE", head: { repo: ownRepo } },
        review: { user: owner, author_association: "OWNER" },
      },
      "pull_request_review",
    ),
    false,
    "OWNER reviewing outsider PR skips before runner boot",
  );
  assert.equal(
    effective(
      {
        action: "submitted",
        sender: outsider,
        pull_request: { user: owner, author_association: "OWNER", head: { repo: ownRepo } },
        review: { user: outsider, author_association: "NONE" },
      },
      "pull_request_review",
    ),
    true,
  );
  assert.equal(
    runsLabel(
      {
        action: "created",
        sender: owner,
        pull_request: { user: owner, author_association: "OWNER", head: { repo: ownRepo } },
        comment: { user: owner, author_association: "OWNER" },
      },
      "pull_request_review_comment",
    ),
    false,
    "OWNER review comment skips before runner boot",
  );
  assert.equal(
    effective(
      {
        action: "created",
        sender: outsider,
        pull_request: { user: owner, author_association: "OWNER", head: { repo: ownRepo } },
        comment: { user: outsider, author_association: "NONE" },
      },
      "pull_request_review_comment",
    ),
    true,
  );
  assert.equal(
    runsLabel(
      {
        action: "synchronize",
        sender: owner,
        pull_request: { user: owner, author_association: "OWNER", head: { repo: ownRepo } },
      },
      "pull_request_target",
    ),
    false,
    "OWNER pushing to own branch PR skips before runner boot",
  );
  assert.equal(
    runsLabel(
      {
        action: "opened",
        sender: owner,
        pull_request: { user: owner, author_association: "OWNER", head: { repo: forkRepo } },
      },
      "pull_request_target",
    ),
    true,
  );
  assert.equal(
    effective(
      {
        action: "opened",
        sender: outsider,
        pull_request: { user: outsider, author_association: "NONE", head: { repo: forkRepo } },
      },
      "pull_request_target",
    ),
    true,
  );
  assert.equal(
    effective(
      { action: "edited", sender: member, issue: { user: owner, author_association: "OWNER" } },
      "issues",
    ),
    true,
  );
  assert.equal(
    effective(
      {
        action: "edited",
        sender: member,
        issue: { user: owner, author_association: "OWNER" },
        comment: { user: owner, author_association: "OWNER" },
      },
      "issue_comment",
    ),
    true,
    "cross-sender edit of OWNER issue comment reaches flag.mjs",
  );
  assert.equal(
    effective(
      {
        action: "edited",
        sender: member,
        pull_request: { user: owner, author_association: "OWNER", head: { repo: ownRepo } },
        comment: { user: owner, author_association: "OWNER" },
      },
      "pull_request_review_comment",
    ),
    true,
    "cross-sender edit of OWNER review comment reaches flag.mjs",
  );
  assert.equal(
    effective(
      {
        action: "edited",
        sender: member,
        pull_request: { user: owner, author_association: "OWNER", head: { repo: ownRepo } },
        review: { user: owner, author_association: "OWNER" },
      },
      "pull_request_review",
    ),
    true,
    "cross-sender edit of OWNER PR review reaches flag.mjs",
  );
  assert.equal(
    effective(
      {
        action: "synchronize",
        sender: member,
        pull_request: { user: owner, author_association: "OWNER", head: { repo: ownRepo } },
      },
      "pull_request_target",
    ),
    true,
    "cross-sender push to OWNER same-repo PR reaches flag.mjs",
  );
  assert.equal(
    effective(
      {
        action: "opened",
        sender: outsider,
        issue: { user: outsider, author_association: "COLLABORATOR" },
      },
      "issues",
    ),
    true,
  );
});

test("intake-label-outside-actor-activity delegates to ci-workflows reusable with least privilege and no secrets", () => {
  assert.match(text, /\npermissions: \{\}\n/);
  assert.match(
    text,
    /uses: melodic-software\/ci-workflows\/\.github\/workflows\/intake-label-outside-actor-activity\.yml@v1/,
  );
  assert.doesNotMatch(text, /fromJSON\(/);
  assert.doesNotMatch(
    text,
    /secrets\.|id-token|request-lane-token|create-github-app-token|claude-code-action|run-claude-cli|invoke-agent-adapter/,
  );
  const forkRead = "github.event.pull_request.head.repo.full_name != github.repository";
  assert.equal(text.split(forkRead).length, 2, "the fork test appears once");
  assert.ok(labelCondition.includes(forkRead), "the fork test sits in label-outside-actor's if");
  assert.doesNotMatch(text.replace(forkRead, ""), /pull_request\.head|github\.head_ref/);
});

test("upstream ci-workflows reusable preserves per-item concurrency, no PR checkout, and fail-closed trusted-actor enforcement", async () => {
  const [reusableText, flagText, trust] = await Promise.all([
    fetchAtPin(CALLER_REF, ".github/workflows/intake-label-outside-actor-activity.yml"),
    fetchAtPin(CALLER_REF, ".github/actions/label-outside-actor/flag.mjs"),
    importAtPin(CALLER_REF, ".github/actions/check-trusted-trigger/trusted-actors.mjs"),
  ]);
  assert.match(
    reusableText,
    /group: security-outside-actor-\$\{\{ github\.event\.issue\.number \|\| github\.event\.pull_request\.number \}\}/,
  );
  assert.match(reusableText, /cancel-in-progress: false/);
  assert.doesNotMatch(reusableText, /actions\/checkout/);
  assert.match(flagText, /from "\.\.\/check-trusted-trigger\/trusted-actors\.mjs"/);
  for (const association of ["OWNER", "MEMBER"])
    assert.equal(trust.isTrustedAccount({ id: 3, association }, new Set()), true, association);
  for (const association of ["COLLABORATOR", "CONTRIBUTOR", "NONE", undefined]) {
    assert.equal(
      trust.isTrustedAccount({ id: 3, association }, new Set()),
      false,
      `${association} off the list`,
    );
    assert.equal(
      trust.isTrustedAccount({ id: 3, association }, new Set([3])),
      true,
      `${association} on the list`,
    );
  }
  const warnings = [];
  const unread = trust.readTrustedList({}, (message) => warnings.push(message));
  assert.deepEqual(
    [unread.ids.size, unread.humans.size, warnings.length],
    [0, 0, 1],
    "an unreadable list trusts nobody and warns",
  );
  assert.match(flagText, /payload\.action === "unlabeled"/);
});
