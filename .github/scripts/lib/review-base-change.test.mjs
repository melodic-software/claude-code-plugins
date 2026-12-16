import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

import { DEPENDABOT_ID, DEPENDABOT_LOGIN } from "../pr-pipeline/dependabot-policy.mjs";
import { admits, evaluate } from "./gate-expression.mjs";
import { workflowText } from "./workflow-text.mjs";

const read = (path) => readFileSync(new URL(path, import.meta.url), "utf8");
const TEXT = read("../../workflows/on-pull-request-review.yml").replaceAll("labels.*.name", "label_names");
const WORKFLOW = workflowText(TEXT);
const GROUP = /^ {6}group: (.*)$/m.exec(WORKFLOW.job("review-pull-request"))[1].split(/(?<=\}\})-/);

const PULL = JSON.parse(read("../pr-pipeline/fixtures/pr-21065.json"));
const LANES_APP = JSON.parse(read("../pr-pipeline/fixtures/timeline-22249.json")).find(
  ({ event }) => event === "automatic_base_change_succeeded",
).actor;
const PERSON = PULL.user;
const DEPENDABOT = { login: DEPENDABOT_LOGIN, id: DEPENDABOT_ID };
const PULL_EVENTS = ["pull_request", "pull_request_target"];

// `webhook-pull-request-edited` `changes` from https://github.com/github/rest-api-description/blob/cf8ed2dc59bc5fcffaa530230f8ddc62512a7df6/descriptions/api.github.com/api.github.com.json
const CHANGES = JSON.parse(read("../pr-pipeline/fixtures/webhook-pull-request-edited-changes.json")).properties;
const sample = (schema, value) =>
  schema.type === "string" ? value : Object.fromEntries(schema.required.map((key) => [key, sample(schema.properties[key], value)]));
const TITLE = { title: sample(CHANGES.title, "Old title") };
const BODY = { body: sample(CHANGES.body, "Old body") };
const BASE = { base: sample(CHANGES.base, "feat/parent") };

let runId = 100;
function start(eventName, action, { changes, sender = PERSON, author = PERSON, draft = false, labels = [] } = {}) {
  const context = {
    github: {
      workflow: "On Pull Request Review",
      event_name: eventName,
      run_id: ++runId,
      ref: "refs/pull/21065/merge",
      repository: PULL.head.repo.full_name,
      repository_id: PULL.head.repo.id,
      event: { action, changes, sender, pull_request: { ...PULL, user: author, draft, label_names: labels } },
    },
    vars: { AUTOMATION_LANES_ENABLED: "true", AUTOMATION_LANES_REPO_ENABLED: "true" },
    needs: { "verify-trigger": { result: "skipped" }, "check-dispatch-head": { result: "skipped" } },
  };
  return {
    jobs: WORKFLOW.ids.filter((id) => admits(WORKFLOW.jobIf(id), context)),
    group: GROUP.map((part) => evaluate(part, context)).join("-"),
  };
}
const starts = (action, options) => PULL_EVENTS.flatMap((event) => start(event, action, options).jobs);

test("both triggers listen to edits", () => {
  const types = [...TEXT.matchAll(/^ {4}types: \[(.*)\]$/gm)].map((match) => match[1].split(", "));
  assert.equal(types.length, PULL_EVENTS.length);
  for (const list of types) assert.ok(list.includes("edited"), list.join());
});

test("a title or body edit starts no job and cannot cancel a running review", () => {
  for (const [sender, author] of [[PERSON, PERSON], [LANES_APP, PERSON], [DEPENDABOT, DEPENDABOT]]) {
    for (const changes of [TITLE, BODY, { ...TITLE, ...BODY }, {}, undefined]) {
      for (const event of PULL_EVENTS) {
        const edit = start(event, "edited", { changes, sender, author });
        assert.deepEqual(edit.jobs, [], `${event} by ${sender.login}: ${JSON.stringify(changes)}`);
        assert.notEqual(edit.group, start(event, "synchronize", { sender, author }).group);
      }
    }
  }
});

test("a base change starts one review, which replaces a running one", () => {
  for (const changes of [BASE, { ...BASE, ...TITLE }]) {
    for (const sender of [PERSON, LANES_APP]) {
      for (const author of [PERSON, DEPENDABOT]) {
        assert.deepEqual(starts("edited", { changes, sender, author }), ["review-pull-request"], `${sender.login} on ${author.login}`);
      }
      assert.equal(start("pull_request", "edited", { changes, sender }).group, start("pull_request", "synchronize").group);
    }
  }
});

test("a base change on a draft or a held pull request waits for the event that lifts it", () => {
  assert.deepEqual(starts("edited", { changes: BASE, draft: true }), []);
  assert.deepEqual(starts("edited", { changes: BASE, labels: ["do-not-merge"] }), []);
  assert.deepEqual(starts("ready_for_review"), ["review-pull-request"]);
});
