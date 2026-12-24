import assert from "node:assert/strict";
import { describe, test } from "node:test";

import {
  HOLD_REASONS,
  holdReasonMarker,
  isPersonReason,
  PERSON_REASONS,
  parseHoldReason,
  parseReason,
  personReasonLines,
  reasonLine,
  reasonMarker,
  STOP_REASONS,
  stopReason,
  workflowOnlyHold,
} from "./stop-reason.mjs";

test("the codes are the owner's four reasons for a person, and none", () => {
  assert.deepEqual([...STOP_REASONS], ["intent", "design", "security", "cost", "none"]);
  assert.deepEqual([...PERSON_REASONS], ["intent", "design", "security", "cost"]);
  assert.equal(isPersonReason("none"), false);
  assert.equal(isPersonReason("security"), true);
});

test("a code outside the list is refused", () => {
  for (const code of ["", "intent-change", "Intent", undefined, "other"]) {
    assert.throws(() => stopReason(code), /is not one of/, String(code));
    assert.throws(() => reasonLine(code), /is not one of/, String(code));
  }
});

test("the marker and the line name the code, and the marker reads back", () => {
  assert.equal(
    reasonMarker("work-resolve-issue", "design"),
    "<!-- stop-reason lane=work-resolve-issue reason=design -->",
  );
  assert.equal(reasonLine("cost"), "Reason: `cost`");
  assert.deepEqual(parseReason(`<!-- other -->\n${reasonMarker("intake-triage", "none")}\ntext`), {
    lane: "intake-triage",
    reason: "none",
  });
  assert.equal(parseReason("<!-- stop-reason lane=x reason=other -->"), null);
  assert.equal(parseReason("quoting <!-- stop-reason lane=x reason=cost --> inline"), null);
  assert.throws(() => reasonMarker("Bad Lane", "cost"), /lane name/);
});

test("a comment that hands work to a person carries a person reason, never none", () => {
  assert.deepEqual(personReasonLines("work-resolve-issue", "intent"), [
    "<!-- stop-reason lane=work-resolve-issue reason=intent -->",
    "Reason: `intent`",
  ]);
  assert.throws(
    () => personReasonLines("work-resolve-issue", "none"),
    /never hands work to a person/,
  );
});

test("a needs-human hold reason is a person reason or workflow, and its marker reads back", () => {
  assert.deepEqual([...HOLD_REASONS], ["intent", "design", "security", "cost", "workflow"]);
  assert.equal(
    holdReasonMarker("intake-triage", "workflow"),
    "<!-- needs-human lane=intake-triage reason=workflow -->",
  );
  assert.deepEqual(parseHoldReason(`text\n${holdReasonMarker("intake-triage", "security")}`), {
    lane: "intake-triage",
    reason: "security",
  });
  assert.equal(parseHoldReason("<!-- needs-human lane=x reason=none -->"), null);
  assert.equal(parseHoldReason("quoting <!-- needs-human lane=x reason=workflow --> inline"), null);
  assert.throws(() => holdReasonMarker("intake-triage", "none"), /is not one of/);
  assert.throws(() => holdReasonMarker("Bad Lane", "workflow"), /lane name/);
});

describe("workflowOnlyHold", () => {
  const OURS = 7;
  const isOurs = (actor) => actor?.id === OURS;
  const add = (at, id = OURS) => ({
    event: "labeled",
    label: { name: "needs-human" },
    actor: { id },
    created_at: at,
  });
  const drop = (at) => ({
    event: "unlabeled",
    label: { name: "needs-human" },
    actor: { id: 1 },
    created_at: at,
  });
  const note = (reason, at, id = OURS) => ({
    user: { id },
    created_at: at,
    body: `${holdReasonMarker("intake-triage", reason)}\nheld`,
  });
  const check = (events, comments) =>
    workflowOnlyHold({ label: "needs-human", events, comments, isOurs });

  test("our add with only workflow markers since the last removal stands for a workflow reason", () => {
    assert.equal(
      check([add("2026-01-02T00:00:00Z")], [note("workflow", "2026-01-02T00:00:00Z")]),
      true,
    );
    assert.equal(
      check(
        [add("2026-01-01T00:00:00Z"), drop("2026-01-02T00:00:00Z"), add("2026-01-03T00:00:00Z")],
        [note("security", "2026-01-01T00:00:00Z"), note("workflow", "2026-01-03T00:00:00Z")],
      ),
      true,
    );
  });

  test("a person reason, no marker, a person's add or an unreadable time holds", () => {
    for (const reason of ["security", "cost", "intent", "design"]) {
      assert.equal(
        check(
          [add("2026-01-02T00:00:00Z")],
          [note("workflow", "2026-01-02T00:00:00Z"), note(reason, "2026-01-02T00:01:00Z")],
        ),
        false,
        reason,
      );
    }
    assert.equal(check([add("2026-01-02T00:00:00Z")], []), false, "unmarked");
    const relayed = {
      user: { id: OURS },
      created_at: "2026-01-02T00:00:00Z",
      body: `<!-- some lane -->\nmodel text\n${holdReasonMarker("intake-triage", "workflow")}`,
    };
    assert.equal(
      check([add("2026-01-02T00:00:00Z")], [relayed]),
      false,
      "a marker below a comment's first line, as relayed model text could carry, counts for nothing",
    );
    assert.equal(
      check([add("2026-01-02T00:00:00Z")], [note("workflow", "2026-01-02T00:00:00Z", 9)]),
      false,
      "a marker by an account not ours",
    );
    assert.equal(
      check([add("2026-01-02T00:00:00Z", 1)], [note("workflow", "2026-01-02T00:00:00Z")]),
      false,
      "a person's add",
    );
    assert.equal(
      check(
        [drop("2026-01-02T00:00:00Z"), add("2026-01-03T00:00:00Z")],
        [note("workflow", "2026-01-03T00:00:00Z"), note("security", "no time")],
      ),
      false,
      "unreadable time",
    );
  });

  test("a person reason below an escalation marker's first line holds, and a workflow one there counts for nothing", () => {
    const at = "2026-01-02T00:01:00Z";
    const escalation = (line) => ({
      user: { id: OURS },
      created_at: at,
      body: `<!-- work-items:escalation lane=pr-unblock kind=escalated -->\r\n<!-- pr-unblock resume-key=a -->\r\n${line}\r\nHeld.`,
    });
    const workflow = [add("2026-01-02T00:00:00Z")];
    for (const reason of ["security", "cost", "intent", "design"]) {
      assert.equal(
        check(workflow, [
          note("workflow", "2026-01-02T00:00:00Z"),
          escalation(holdReasonMarker("pr-unblock", reason)),
        ]),
        false,
        `needs-human ${reason}`,
      );
      assert.equal(
        check(workflow, [
          note("workflow", "2026-01-02T00:00:00Z"),
          escalation(personReasonLines("work-resolve-issue", reason)[0]),
        ]),
        false,
        `stop-reason ${reason}`,
      );
    }
    assert.equal(
      check(workflow, [
        note("workflow", "2026-01-02T00:00:00Z"),
        escalation(holdReasonMarker("pr-unblock", "workflow")),
      ]),
      true,
      "a lower workflow marker adds nothing",
    );
    assert.equal(
      check(workflow, [escalation(holdReasonMarker("pr-unblock", "workflow"))]),
      false,
      "and supplies none",
    );
    assert.equal(
      check(workflow, [
        note("workflow", "2026-01-02T00:00:00Z"),
        { ...escalation(holdReasonMarker("pr-unblock", "security")), user: { id: 9 } },
      ]),
      true,
      "a person reason by an account not ours",
    );
  });
});
