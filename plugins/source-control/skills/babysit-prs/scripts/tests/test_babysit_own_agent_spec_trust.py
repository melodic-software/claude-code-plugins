# test-scope: .github/scripts/intake-triage/admit.mjs .github/scripts/intake-triage/size-split.mjs .github/actions/resolve-config/admission-rules.json .github/actions/resolve-config/resolve-config.mjs .github/scripts/work-unblock/label-unblocked.mjs .github/actions/resolve-config/read-status.mjs .github/scripts/lib/admission-record.mjs
"""The gate's own-agent trust rule (`babysit_verify_evidence._trusted_spec`)
takes the filings intake admission admits (ADR 0111): an issue an identity in
`own-agents.identities` wrote, no other account edited, carrying exactly one
`source: <producer>` label, sized small or medium by a listed human or the
lanes App. github-actions[bot] never counts, whatever the list says. The
predicates are run beside admit.mjs under node. Network is stubbed at the
`gh_capture` seam.
"""

from __future__ import annotations

import json
import pathlib
import shutil
import subprocess
import sys
import unittest
from typing import Any
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_postmerge as postmerge
import babysit_verify_evidence as ve
from own_agent_fake import (
    ACTIONS,
    ACTIONS_ID,
    ADMIT,
    AFTER,
    APP,
    APP_ID,
    BEFORE,
    CONFIG,
    EDITED,
    HUMAN,
    HUMAN_ID,
    IDENTITY,
    LARGE,
    MEDIUM,
    OTHER_BOT,
    OTHER_BOT_ID,
    OTHER_FIELD,
    OUTCOME,
    OUTSIDER,
    OUTSIDER_ID,
    REPO,
    SIZE_FIELD,
    SIZE_SPLIT,
    SMALL,
    STOPPED,
    STOP_LINE,
    UNMAPPED,
    FakeGitHub,
    field_event,
    judge,
    ready_added,
    recorded,
    resolve_config_fold,
    stop_comment,
)


class AFilingAdmissionAdmits(unittest.TestCase):
    def test_a_small_or_medium_filing_with_one_source_label_is_trusted(self) -> None:
        for option in (SMALL, MEDIUM):
            with self.subTest(option):
                self.assertIs(judge(option=option)[0], True)

    def test_the_filing_identity_editing_its_own_body_keeps_it_trusted(self) -> None:
        self.assertIs(judge(editor=APP)[0], True)

    def test_a_size_a_listed_human_set_counts(self) -> None:
        self.assertIs(judge(events=[field_event(HUMAN)])[0], True)

    def test_a_source_label_in_any_case_counts(self) -> None:
        self.assertIs(judge(labels=["SOURCE: improvement", "bug"])[0], True)

    def test_labels_beside_the_source_label_do_not_matter(self) -> None:
        self.assertIs(judge(labels=["bug", "source: tidy lane", "area: ci"])[0], True)


class EachAdmissionConditionHolds(unittest.TestCase):
    def test_a_filing_short_of_one_condition_is_refused(self) -> None:
        for why, kwargs in {
            "no source label": {"labels": ["bug"]},
            "no labels at all": {"labels": []},
            "two source labels": {"labels": ["source: a", "source: b"]},
            "a source label with no producer": {"labels": ["source:"]},
            "a source label with no space": {"labels": ["source:tidy"]},
            "a source label naming two producers": {"labels": ["source: a, b"]},
            "a label list cut short": {"labels_total": 101},
            "size large": {"option": LARGE},
            "no size": {"option": None},
            "a size no option maps": {"option": UNMAPPED},
            "a body a listed human edited": {"editor": HUMAN},
            "a body an outsider edited": {"editor": OUTSIDER},
            "a body another bot edited": {"editor": OTHER_BOT},
            "a body github-actions edited": {"editor": ACTIONS},
            "a split child's marker": {"body": f"{ve.SPLIT_CHILD_MARKER}\nPart 1 of 2"},
        }.items():
            with self.subTest(why):
                self.assertIs(judge(**kwargs)[0], False)

    def test_a_size_only_a_trusted_setter_set_counts(self) -> None:
        for why, events in {
            "an outsider set it": [field_event(OUTSIDER)],
            "another bot set it": [field_event(OTHER_BOT)],
            "github-actions set it": [field_event(ACTIONS)],
            "an outsider changed the App's value": [
                field_event(APP),
                field_event(OUTSIDER, "IssueFieldChangedEvent"),
            ],
            "the newest event removed it": [
                field_event(APP),
                field_event(HUMAN, "IssueFieldRemovedEvent"),
            ],
            "the setter has no id": [field_event(None)],
            "only another field was set": [field_event(APP, field=OTHER_FIELD)],
            "no event names a setter": [],
        }.items():
            with self.subTest(why):
                self.assertIs(judge(events=events)[0], False)

    def test_a_trusted_setter_after_an_outsider_counts(self) -> None:
        events = [field_event(OUTSIDER), field_event(HUMAN, "IssueFieldChangedEvent")]
        self.assertIs(judge(events=events)[0], True)

    def test_a_refused_filing_reads_no_size(self) -> None:
        _, fake = judge(labels=["bug"])
        self.assertNotIn("values", fake.reads)
        self.assertNotIn("events", fake.reads)


class ARunStoppedOverTheScanCap(unittest.TestCase):
    def test_the_stop_refuses_the_filing(self) -> None:
        self.assertIs(judge(comments=[stop_comment()])[0], False)

    def test_a_listed_humans_later_agent_ready_lifts_the_stop(self) -> None:
        trusted, _ = judge(comments=[stop_comment()], issue_events=[ready_added(AFTER)])
        self.assertIs(trusted, True)

    def test_an_add_that_does_not_reset_leaves_the_stop(self) -> None:
        for why, event in {
            "a listed human's add before the stop": ready_added(BEFORE),
            "the lanes App's own add": ready_added(AFTER, APP_ID),
            "an outsider's add": ready_added(AFTER, OUTSIDER_ID),
            "a listed human adding another label": ready_added(
                AFTER, label="status: ready"
            ),
        }.items():
            with self.subTest(why):
                trusted, _ = judge(comments=[stop_comment()], issue_events=[event])
                self.assertIs(trusted, False)

    def test_a_comment_that_is_no_stop_refuses_nothing(self) -> None:
        for why, comment in {
            "an outsider's copy of the comment": stop_comment(user=OUTSIDER_ID),
            "another stop": stop_comment(line=STOP_LINE.replace("scan-refused", "x")),
            "another outcome": stop_comment(marker=OUTCOME.replace("intake", "closed")),
        }.items():
            with self.subTest(why):
                self.assertIs(judge(comments=[comment])[0], True)

    def test_a_failed_read_is_unreadable(self) -> None:
        for read in ("comments", "issue-events"):
            with self.subTest(read), self.assertRaises(ve._Unreadable):
                judge(fail=read)

    def test_both_reads_use_the_actions_token(self) -> None:
        _, fake = judge()
        for read in ("comments", "issue-events"):
            with self.subTest(read):
                self.assertEqual(fake.tokens[read], {"GH_TOKEN": "actions-token"})


STATUS_FIELD = 503
CUTOFF = "2026-11-10T02:30:00Z"
STATUS_CONFIG = (
    f"{CONFIG}  issue-status:\n"
    f"    field-id: {STATUS_FIELD}\n"
    f'    field-events-since: "{CUTOFF}"\n'
)


CAPTURED_FIELD_EVENTS = {
    node["__typename"]: node
    for node in json.loads(
        (
            pathlib.Path(__file__).parent / "fixtures/field-events-issue-20051.json"
        ).read_text(encoding="utf-8")
    )["data"]["repository"]["issue"]["timelineItems"]["nodes"]
}


def status_set(
    actor: dict[str, Any] | None,
    value: str = "agent-ready",
    at: str = AFTER,
    kind: str = "IssueFieldChangedEvent",
    field: int = STATUS_FIELD,
) -> dict[str, Any]:
    """A Work status timeline node: GitHub's captured answer to the field
    events query for an add or a change (a removal is the add without its
    value, as the query selects), its actor, value, time and field swapped."""
    removed = kind == "IssueFieldRemovedEvent"
    node = CAPTURED_FIELD_EVENTS["IssueFieldAddedEvent" if removed else kind] | {
        "__typename": kind,
        "actor": actor,
        "createdAt": at,
        "issueField": {"fullDatabaseId": str(field)},
    }
    if removed:
        del node["value"]
    else:
        node["newValue" if kind == "IssueFieldChangedEvent" else "value"] = value
    return node


class AStopOnWorkStatusFieldStorage(unittest.TestCase):
    """With `models.issue-status`, a listed human's Work status set to
    agent-ready resets the stop, and agent-ready label adds count only before
    `field-events-since`, as admission reads them through statusEvents."""

    def capped(self, field: list[dict[str, Any]], labels: list[Any]) -> bool:
        trusted, _ = judge(
            config=STATUS_CONFIG,
            comments=[stop_comment()],
            events=[field_event(APP), *field],
            issue_events=labels,
        )
        return not trusted

    def test_a_listed_humans_later_field_set_lifts_the_stop(self) -> None:
        for kind in ("IssueFieldAddedEvent", "IssueFieldChangedEvent"):
            with self.subTest(kind):
                self.assertIs(self.capped([status_set(HUMAN, kind=kind)], []), False)

    def test_a_field_set_that_does_not_reset_leaves_the_stop(self) -> None:
        for why, event in {
            "a listed human's set before the stop": status_set(HUMAN, at=BEFORE),
            "the lanes App's set": status_set(APP),
            "an outsider's set": status_set(OUTSIDER),
            "a bot using a listed id": status_set({**HUMAN, "__typename": "Bot"}),
            "a set to another state": status_set(HUMAN, value="ready"),
            "a set of another field": status_set(HUMAN, field=OTHER_FIELD),
            "a removal": status_set(HUMAN, kind="IssueFieldRemovedEvent"),
        }.items():
            with self.subTest(why):
                self.assertIs(self.capped([event], []), True)

    def test_a_label_add_counts_only_before_the_cutoff(self) -> None:
        self.assertIs(self.capped([], [ready_added(AFTER)]), True)
        late = STATUS_CONFIG.replace(CUTOFF, "2026-11-10T04:00:00Z")
        trusted, _ = judge(
            config=late, comments=[stop_comment()], issue_events=[ready_added(AFTER)]
        )
        self.assertIs(trusted, True)

    def test_label_storage_reads_no_status_field(self) -> None:
        trusted, _ = judge(
            comments=[stop_comment()], events=[field_event(APP), status_set(HUMAN)]
        )
        self.assertIs(trusted, False)


class OnlyTheListedIdentitiesCount(unittest.TestCase):
    def test_with_no_list_the_lanes_app_alone_counts(self) -> None:
        self.assertIs(judge(rules={"task-list": "- [ ] "})[0], True)
        self.assertIs(judge(author=OTHER_BOT)[0], False)

    def test_an_account_id_on_the_list_counts(self) -> None:
        rules = {"own-agents": {"identities": [OTHER_BOT_ID]}}
        self.assertIs(judge(author=OTHER_BOT, rules=rules)[0], True)

    def test_the_lanes_app_off_the_list_does_not_count(self) -> None:
        rules = {"own-agents": {"identities": [OTHER_BOT_ID]}}
        trusted, fake = judge(rules=rules)
        self.assertIs(trusted, False)
        self.assertNotIn("issue", fake.reads)

    def test_no_agent_identity_leaves_the_lanes_app_uncounted(self) -> None:
        self.assertIs(judge(identity=None)[0], False)

    def test_github_actions_never_counts_even_when_listed(self) -> None:
        rules = {"own-agents": {"identities": ["lanes-app", ACTIONS_ID]}}
        trusted, fake = judge(author=ACTIONS, rules=rules)
        self.assertIs(trusted, False)
        self.assertNotIn("issue", fake.reads)

    def test_a_person_never_counts_as_an_identity(self) -> None:
        rules = {"own-agents": {"identities": [OUTSIDER_ID]}}
        trusted, fake = judge(author=OUTSIDER, rules=rules)
        self.assertIs(trusted, False)
        self.assertNotIn("rules", fake.reads)

    def test_a_person_using_a_listed_id_is_no_own_agent(self) -> None:
        impostor = {**OTHER_BOT, "__typename": "User"}
        rules = {"own-agents": {"identities": [OTHER_BOT_ID]}}
        self.assertIs(judge(author=impostor, rules=rules)[0], False)

    def test_a_malformed_list_is_unreadable(self) -> None:
        for why, section in {
            "identities not a list": {"identities": "lanes-app"},
            "an unknown name": {"identities": ["someone"]},
            "a negative id": {"identities": [-1]},
            "a boolean": {"identities": [True]},
            "a section that is no object": ["lanes-app"],
        }.items():
            with self.subTest(why), self.assertRaises(ve._Unreadable):
                judge(rules={"own-agents": section})


class AFailedReadRefusesAsUnreadable(unittest.TestCase):
    def test_each_read_behind_the_rule(self) -> None:
        for read in ("rules", "issue", "values", "events", "config"):
            with self.subTest(read), self.assertRaises(ve._Unreadable):
                judge(fail=read)

    def test_a_config_with_no_size_field_is_unreadable(self) -> None:
        with self.assertRaises(ve._Unreadable):
            judge(config="models:\n  other: 1\n")


class TheReadsAreTheGatesOwn(unittest.TestCase):
    def test_the_issue_and_its_size_are_read_under_the_actions_token(self) -> None:
        _, fake = judge()
        for read in ("issue", "values", "events"):
            with self.subTest(read):
                self.assertEqual(fake.tokens[read], {"GH_TOKEN": "actions-token"})

    def test_a_filing_judged_twice_is_read_once(self) -> None:
        fake = FakeGitHub(
            {
                "body": "b",
                "author": APP,
                "lastEditedAt": None,
                "editor": None,
                "labels": {"totalCount": 1, "nodes": [{"name": "source: x"}]},
            },
            SMALL,
            [field_event(APP)],
            {"task-list": "- [ ] "},
            None,
            CONFIG,
        )
        with (
            mock.patch.dict("os.environ", {}, clear=False) as env,
            mock.patch.object(postmerge, "gh_capture", side_effect=fake),
            mock.patch.object(ve.merge_policy, "gh_capture", side_effect=fake),
        ):
            env.pop("BABYSIT_RUN_CACHE", None)
            reader = ve.Reader(REPO, "main", agent_identity=IDENTITY)
            record = {"linked_issues": [recorded(APP)]}
            self.assertIs(reader._trusted_spec(record), True)
            self.assertIs(reader._trusted_spec(record), True)
        self.assertEqual(
            (fake.reads["issue"], fake.reads["values"], fake.reads["comments"]),
            (1, 1, 1),
        )

    def test_comments_stay_a_listed_humans(self) -> None:
        with mock.patch.object(
            ve.Reader, "_trusted_humans", return_value=frozenset({HUMAN_ID})
        ):
            reader = ve.Reader(REPO, "main", agent_identity=IDENTITY)
            self.assertIs(reader._trusted_actor("Bot", APP_ID), False)
            self.assertIs(reader._trusted_actor("User", HUMAN_ID), True)


LABEL_CASES: list[tuple[list[str], bool]] = [
    (["source: improvement"], True),
    (["Source: improvement"], True),
    (["SOURCE: a b c"], True),
    (["source: a", "bug"], True),
    (["bug"], False),
    ([], False),
    (["source: a", "source: b"], False),
    (["source: a", "SOURCE: b"], False),
    (["source:"], False),
    (["source: "], False),
    (["source:a"], False),
    (["source:  a"], False),
    (["source: a,b"], False),
    (["source: ,a"], False),
    (["source:\ta"], False),
    (["source: \ta"], False),
    (["source: \u00a0a"], False),
    (["source: \ufeffa"], False),
    (["source: \u2003a"], False),
    (["\u017fource: a"], False),
    (["source: a", "\u017fource: b"], True),
    (["sources: a"], False),
    ([" source: a"], False),
    (["source: a\n"], True),
]
TEXT_CASES: list[tuple[dict[str, Any], Any, list[int], bool]] = [
    (APP, None, [APP_ID], True),
    (APP, APP, [APP_ID], True),
    (APP, HUMAN, [APP_ID], False),
    (APP, OUTSIDER, [APP_ID], False),
    (APP, OTHER_BOT, [APP_ID], False),
    (APP, None, [OTHER_BOT_ID], False),
    (OTHER_BOT, OTHER_BOT, [APP_ID, OTHER_BOT_ID], True),
    (OTHER_BOT, APP, [APP_ID, OTHER_BOT_ID], False),
    (HUMAN, None, [HUMAN_ID], False),
    ({**APP, "__typename": "User"}, None, [APP_ID], False),
    (APP, {**APP, "__typename": "User"}, [APP_ID], False),
]
ID_CASES: list[tuple[list[Any], list[int]]] = [
    (["lanes-app"], [APP_ID]),
    ([], []),
    ([OTHER_BOT_ID], [OTHER_BOT_ID]),
    (["lanes-app", OTHER_BOT_ID], [OTHER_BOT_ID, APP_ID]),
]
NODE = """
import { LANES_APP_IDENTITY, OWN_AGENT_DEFAULTS, OWN_AGENT_SIZES, SOURCE_LABEL,
  ownAgentIds, ownAgentText, sourceLabels } from %s;
import { SPLIT_CHILD_MARKER } from %s;
const { labels, texts, ids, app } = JSON.parse(process.argv[1]);
console.log(JSON.stringify({
  identity: LANES_APP_IDENTITY,
  defaults: OWN_AGENT_DEFAULTS.identities,
  sizes: OWN_AGENT_SIZES,
  marker: SPLIT_CHILD_MARKER,
  labels: labels.map((names) => {
    const found = sourceLabels(names.map((name) => ({ name })));
    return found.length === 1 && SOURCE_LABEL.test(found[0]);
  }),
  texts: texts.map(([author, editor, listed]) =>
    ownAgentText({ author, editor, lastEditedAt: editor ? "2026-11-10T00:00:00Z" : null }, new Set(listed))),
  ids: ids.map((identities) => [...ownAgentIds({ "own-agents": { identities } }, app)].sort((a, b) => a - b)),
}));
"""


@unittest.skipUnless(shutil.which("node"), "node not installed")
class TheGateAndAdmissionAgree(unittest.TestCase):
    answer: dict[str, Any]

    @classmethod
    def setUpClass(cls) -> None:
        payload = {
            "labels": [names for names, _ in LABEL_CASES],
            "texts": [case[:3] for case in TEXT_CASES],
            "ids": [identities for identities, _ in ID_CASES],
            "app": APP_ID,
        }
        proc = subprocess.run(
            [
                "node",
                "--input-type=module",
                "-e",
                NODE % (json.dumps(ADMIT.as_uri()), json.dumps(SIZE_SPLIT.as_uri())),
                json.dumps(payload),
            ],
            capture_output=True,
            text=True,
            check=True,
        )
        cls.answer = json.loads(proc.stdout)

    def test_the_constants_are_admissions(self) -> None:
        self.assertEqual(self.answer["identity"], ve.LANES_APP_IDENTITY)
        self.assertEqual(self.answer["defaults"], list(ve.OWN_AGENT_DEFAULT_IDENTITIES))
        self.assertEqual(self.answer["sizes"], list(ve.OWN_AGENT_SIZES))
        self.assertEqual(self.answer["marker"], ve.SPLIT_CHILD_MARKER)

    def test_both_read_the_same_source_labels(self) -> None:
        for (names, expected), js in zip(
            LABEL_CASES, self.answer["labels"], strict=True
        ):
            with self.subTest(names):
                self.assertEqual(js, expected, "admission")
                self.assertEqual(ve.one_source_label(names), expected, "the gate")

    def test_both_read_the_same_own_agent_text(self) -> None:
        for (author, editor, listed, expected), js in zip(
            TEXT_CASES, self.answer["texts"], strict=True
        ):
            issue = {
                "author": author,
                "editor": editor,
                "lastEditedAt": EDITED if editor else None,
            }
            with self.subTest(author=author, editor=editor, listed=listed):
                self.assertEqual(js, expected, "admission")
                self.assertEqual(
                    ve.own_agent_text(issue, frozenset(listed)), expected, "the gate"
                )

    def test_both_resolve_the_same_identities(self) -> None:
        for (identities, expected), js in zip(
            ID_CASES, self.answer["ids"], strict=True
        ):
            with self.subTest(identities):
                self.assertEqual(js, expected, "admission")
                got = ve.own_agent_ids({"identities": identities}, APP_ID)
                self.assertEqual(sorted(got), expected, "the gate")

    def test_both_read_the_same_patch_cap_stop(self) -> None:
        cases = {
            "no comments": ([], [], False),
            "the App's stop": ([stop_comment()], [], True),
            "the App's stop with CRLF": ([stop_comment(eol="\r\n")], [], True),
            "a marker with fields": (
                [stop_comment(marker=OUTCOME.replace(" -->", " run=12 -->"))],
                [],
                True,
            ),
            "a marker with an upper-case field": (
                [stop_comment(marker=OUTCOME.replace(" -->", " RUN=12 -->"))],
                [],
                False,
            ),
            "a marker with a trailing space": (
                [stop_comment(marker=f"{OUTCOME} ")],
                [],
                False,
            ),
            "an indented marker": ([stop_comment(marker=f" {OUTCOME}")], [], False),
            "the stop line with more after it": (
                [stop_comment(line=f"{STOP_LINE} more")],
                [],
                True,
            ),
            "the stop line indented": (
                [stop_comment(line=f" {STOP_LINE}")],
                [],
                False,
            ),
            "another author": ([stop_comment(user=OUTSIDER_ID)], [], False),
            "no author": ([stop_comment(user=None)], [], False),
            "a human's later add": ([stop_comment()], [ready_added(AFTER)], False),
            "a human's add at the same second": (
                [stop_comment()],
                [ready_added(STOPPED)],
                False,
            ),
            "a human's earlier add": ([stop_comment()], [ready_added(BEFORE)], True),
            "the App's later add": (
                [stop_comment()],
                [ready_added(AFTER, APP_ID)],
                True,
            ),
            "another label's later add": (
                [stop_comment()],
                [ready_added(AFTER, label="agent-ready-x")],
                True,
            ),
            "an unlabeled event": (
                [stop_comment()],
                [ready_added(AFTER) | {"event": "unlabeled"}],
                True,
            ),
            "an add with no time": (
                [stop_comment()],
                [ready_added("not a time")],
                True,
            ),
            "a stop with no time": ([stop_comment(at="not a time")], [], False),
            "a stop after the newest of two adds": (
                [stop_comment(AFTER)],
                [ready_added(BEFORE), ready_added(STOPPED)],
                True,
            ),
            "a stop between two adds": (
                [stop_comment()],
                [ready_added(BEFORE), ready_added(AFTER)],
                False,
            ),
            "one stop before and one after the add": (
                [stop_comment(BEFORE), stop_comment(AFTER)],
                [ready_added(STOPPED)],
                True,
            ),
        }
        script = (
            f"import {{ patchCapStopped }} from {json.dumps(ADMIT.as_uri())};"
            " const { cases, humans, app } = JSON.parse(process.argv[1]);"
            " console.log(JSON.stringify(cases.map(([comments, events]) =>"
            " patchCapStopped(comments, events, new Set(humans), app))));"
        )
        payload = {
            "cases": [case[:2] for case in cases.values()],
            "humans": [HUMAN_ID],
            "app": APP_ID,
        }
        proc = subprocess.run(
            ["node", "--input-type=module", "-e", script, json.dumps(payload)],
            capture_output=True,
            text=True,
            check=True,
        )
        for (why, (comments, events, expected)), js in zip(
            cases.items(), json.loads(proc.stdout), strict=True
        ):
            with self.subTest(why):
                self.assertEqual(js, expected, "admission")
                gate = ve.patch_cap_stopped(
                    comments, events, frozenset({HUMAN_ID}), APP_ID
                )
                self.assertEqual(gate, expected, "the gate")

    def test_both_read_the_same_patch_cap_stop_on_field_storage(self) -> None:
        cases = {
            "a human's later field set": ([status_set(HUMAN)], [], False),
            "a human's earlier field set": ([status_set(HUMAN, at=BEFORE)], [], True),
            "the App's later field set": ([status_set(APP)], [], True),
            "an outsider's later field set": ([status_set(OUTSIDER)], [], True),
            "a later set to another state": (
                [status_set(HUMAN, value="ready")],
                [],
                True,
            ),
            "a later set of another field": (
                [status_set(HUMAN, field=OTHER_FIELD)],
                [],
                True,
            ),
            "a human's label add before the cutoff": (
                [],
                [ready_added("2026-11-10T02:15:00Z")],
                False,
            ),
            "a human's label add after the cutoff": ([], [ready_added(AFTER)], True),
        }
        root = ADMIT.parents[2]
        script = (
            f"import {{ patchCapStopped }} from {json.dumps(ADMIT.as_uri())};"
            " import { statusEvents } from"
            f" {json.dumps((root / 'actions/resolve-config/read-status.mjs').as_uri())};"
            " import { personAdmissions } from"
            f" {json.dumps((root / 'scripts/lib/admission-record.mjs').as_uri())};"
            f"\n{resolve_config_fold()}\n"
            " const { cases, humans, app, config } = JSON.parse(process.argv[1]);"
            " const people = new Set(humans); const out = [];"
            " for (const [nodes, events] of cases) {"
            "   const github = async () => events;"
            "   const rows = eventsFrom(nodes);"
            "   const seen = await statusEvents({ github, repository: 'o/r', number: 7,"
            "     config, fieldEvents: async () => rows });"
            "   const sets = personAdmissions(rows, { fieldId: config['field-id'],"
            "     humans: people }).map(({ at }) => at);"
            "   out.push(patchCapStopped([COMMENT], seen, people, app, sets));"
            " }"
            " console.log(JSON.stringify(out));"
        ).replace("COMMENT", json.dumps(stop_comment()))
        config = {
            "field-id": STATUS_FIELD,
            "field-events-since": CUTOFF,
            "labels": {"agent-ready": ["agent-ready"], "ready": ["status: ready"]},
        }
        payload = {
            "cases": [case[:2] for case in cases.values()],
            "humans": [HUMAN_ID],
            "app": APP_ID,
            "config": config,
        }
        proc = subprocess.run(
            ["node", "--input-type=module", "-e", script, json.dumps(payload)],
            capture_output=True,
            text=True,
            check=True,
        )
        status = {"id": STATUS_FIELD, "since": ve._event_time(CUTOFF)}
        for (why, (nodes, events, expected)), js in zip(
            cases.items(), json.loads(proc.stdout), strict=True
        ):
            with self.subTest(why):
                self.assertEqual(js, expected, "admission")
                gate = ve.patch_cap_stopped(
                    [stop_comment()],
                    events,
                    frozenset({HUMAN_ID}),
                    APP_ID,
                    nodes,
                    status,
                )
                self.assertEqual(gate, expected, "the gate")

    def test_both_take_the_same_newest_setter_of_the_size_field(self) -> None:
        tables = {
            "the App set it": ([field_event(APP)], True),
            "a listed human set it": ([field_event(HUMAN)], True),
            "an outsider set it": ([field_event(OUTSIDER)], False),
            "another bot set it": ([field_event(OTHER_BOT)], False),
            "an outsider changed the App's value": (
                [field_event(APP), field_event(OUTSIDER, "IssueFieldChangedEvent")],
                False,
            ),
            "a human changed an outsider's value": (
                [field_event(OUTSIDER), field_event(HUMAN, "IssueFieldChangedEvent")],
                True,
            ),
            "the newest event removed it": (
                [field_event(APP), field_event(HUMAN, "IssueFieldRemovedEvent")],
                False,
            ),
            "the setter has no id": ([field_event(None)], False),
            "another field's setter": ([field_event(APP, field=OTHER_FIELD)], False),
            "another field set after it": (
                [field_event(OUTSIDER), field_event(APP, field=OTHER_FIELD)],
                False,
            ),
            "no events": ([], False),
        }
        script = (
            f"{resolve_config_fold()}\n"
            " const { tables, field, humans, app } = JSON.parse(process.argv[1]);"
            " const out = tables.map((nodes) => {"
            "   const setter = settersOf(eventsFrom(nodes))[String(field)];"
            "   return humans.includes(setter) || setter === app;"
            " });"
            " console.log(JSON.stringify(out));"
        )
        payload = {
            "tables": [events for events, _ in tables.values()],
            "field": SIZE_FIELD,
            "humans": [HUMAN_ID],
            "app": APP_ID,
        }
        proc = subprocess.run(
            ["node", "--input-type=module", "-e", script, json.dumps(payload)],
            capture_output=True,
            text=True,
            check=True,
        )
        size = {"id": SIZE_FIELD, "options": {str(SMALL): "small"}}
        values = [{"issue_field_id": SIZE_FIELD, "single_select_option": {"id": SMALL}}]
        for (why, (events, expected)), js in zip(
            tables.items(), json.loads(proc.stdout), strict=True
        ):
            with self.subTest(why):
                self.assertEqual(js, expected, "admission")
                counted = ve.counted_size(
                    values, events, size, lambda a: a in {HUMAN_ID, APP_ID}
                )
                self.assertEqual(counted == "small", expected, "the gate")

    def test_the_gate_folds_the_whitespace_javascript_does(self) -> None:
        script = (
            "const found = [];"
            " for (let c = 0; c < 0x10000; c += 1) {"
            "   if (/\\s/.test(String.fromCharCode(c))) found.push(c);"
            " }"
            " console.log(JSON.stringify(found));"
        )
        proc = subprocess.run(
            ["node", "--input-type=module", "-e", script],
            capture_output=True,
            text=True,
            check=True,
        )
        self.assertEqual(sorted(map(ord, ve.JS_SPACE)), json.loads(proc.stdout))

    def test_the_repository_own_list_never_names_github_actions(self) -> None:
        rules = json.loads(
            (
                ADMIT.parents[2] / "actions/resolve-config/admission-rules.json"
            ).read_text()
        )
        self.assertNotIn(ACTIONS_ID, rules["own-agents"]["identities"])


BRIEF_BODY = "## Done when\n\n- [ ] The thing is done.\n"
BRIEF_TITLE = "Tidy the thing"


def record_comment(
    author: dict[str, Any] = APP,
    title: str = BRIEF_TITLE,
    body: str = BRIEF_BODY,
    edited: str | None = None,
    at: str = BEFORE,
) -> dict[str, Any]:
    """An admission record comment as GraphQL answers it, its text as
    lib/admission-record.mjs recordBody writes it."""

    def digest(text: str) -> str:
        return ve.hashlib.sha256(text.encode()).hexdigest()

    record = {
        "v": 1,
        "actor_id": APP_ID,
        "title_sha256": digest(title),
        "body_sha256": digest(body),
    }
    text = f"{ve.ADMISSION_RECORD_MARKER}\n{json.dumps(record, separators=(',', ':'))}"
    return {"createdAt": at, "lastEditedAt": edited, "body": text, "author": author}


def brief(**kwargs: Any) -> bool:
    kwargs.setdefault("labels", [])
    kwargs.setdefault("briefed", [record_comment()])
    return judge(**kwargs)[0]


class ABriefedFilingNoOneHoldsIsTrusted(unittest.TestCase):
    """The owner's standing rule: a lanes App filing intake briefed (its
    newest admission record names its title and body as they are) that no
    one holds is spec."""

    def test_a_briefed_filing_is_trusted(self) -> None:
        self.assertIs(brief(), True)

    def test_an_older_record_for_other_text_does_not_matter(self) -> None:
        older = record_comment(body="old", at="2026-11-09T00:00:00Z")
        self.assertIs(brief(briefed=[older, record_comment()]), True)

    def test_an_unbriefed_or_held_filing_is_refused(self) -> None:
        held = f"{BRIEF_BODY}Hold: wait for the owner\n"
        for why, kwargs in {
            "no admission record": {"briefed": []},
            "the record in a listed human's comment": {
                "briefed": [record_comment(author=HUMAN)]
            },
            "the record in github-actions' comment": {
                "briefed": [record_comment(author=ACTIONS)]
            },
            "an edited record": {"briefed": [record_comment(edited=AFTER)]},
            "a newer record for other text": {
                "briefed": [record_comment(), record_comment(body="new", at=AFTER)]
            },
            "the body changed after the record": {"body": f"{BRIEF_BODY}More.\n"},
            "held needs-human": {"labels": ["needs-human"]},
            "held Needs-Owner-Decision": {"labels": ["Needs-Owner-Decision"]},
            "provenance: untrusted": {"labels": ["provenance: untrusted"]},
            "a hold: body line": {
                "body": held,
                "briefed": [record_comment(body=held)],
            },
            "labels cut short": {"labels_total": 101},
            "filed by another bot": {"author": OTHER_BOT},
        }.items():
            with self.subTest(why):
                self.assertIs(brief(**kwargs), False)

    def test_a_record_150_comments_back_still_counts(self) -> None:
        chatter = {
            "createdAt": AFTER,
            "lastEditedAt": None,
            "body": "ok",
            "author": APP,
        }
        self.assertIs(brief(briefed=[record_comment(), *[chatter] * 150]), True)

    def test_a_record_on_the_second_page_counts(self) -> None:
        chatter = {
            "createdAt": BEFORE,
            "lastEditedAt": None,
            "body": "ok",
            "author": APP,
        }
        last = record_comment(at=AFTER)
        self.assertIs(brief(briefed=[*[chatter] * 150, last]), True)

    def test_a_comment_list_that_stays_short_is_unreadable(self) -> None:
        fake_short = [record_comment()] * 2
        with mock.patch.object(
            FakeGitHub,
            "comment_page",
            lambda self, start: {
                "totalCount": 5,
                "pageInfo": {"hasNextPage": False},
                "nodes": fake_short,
            },
        ):
            with self.assertRaises(ve._Unreadable):
                brief()

    def test_a_malformed_app_record_refuses(self) -> None:
        bad = record_comment() | {"body": f"{ve.ADMISSION_RECORD_MARKER}\n{{}}"}
        self.assertIs(brief(briefed=[bad, record_comment()]), False)


@unittest.skipUnless(shutil.which("node"), "node not installed")
class TheGateAndPrVerifyAgreeOnABrief(unittest.TestCase):
    def test_briefed_issue_matches_admit_briefed_issue(self) -> None:
        held = f"{BRIEF_BODY}  hold: later\n"
        issues = {
            "briefed": ({}, [record_comment()]),
            "no record": ({}, []),
            "a human's record": ({}, [record_comment(author=HUMAN)]),
            "edited record": ({}, [record_comment(edited=AFTER)]),
            "body changed": ({"body": "other"}, [record_comment()]),
            "needs-spec": (
                {"labels": {"totalCount": 1, "nodes": [{"name": "needs-spec"}]}},
                [record_comment()],
            ),
            "hold line": ({"body": held}, [record_comment(body=held)]),
            "cut labels": (
                {"labels": {"totalCount": 3, "nodes": []}},
                [record_comment()],
            ),
        }
        nodes = {
            why: {
                "title": BRIEF_TITLE,
                "body": BRIEF_BODY,
                "author": APP,
                "labels": {"totalCount": 0, "nodes": []},
            }
            | extra
            | {"comments": comments}
            for why, (extra, comments) in issues.items()
        }
        script = (
            f"import {{ briefedIssue }} from {json.dumps(ADMIT.as_uri())};"
            f" const nodes = {json.dumps(nodes)};"
            f" console.log(JSON.stringify(Object.values(nodes).map((n) => briefedIssue(n, {APP_ID}))));"
        )
        proc = subprocess.run(
            ["node", "--input-type=module", "-e", script],
            capture_output=True,
            text=True,
            check=True,
        )
        js = json.loads(proc.stdout)
        for (why, node), expected in zip(nodes.items(), js, strict=True):
            with self.subTest(why):
                gate = node | {"comments": {"nodes": node["comments"]}}
                self.assertIs(ve.briefed_issue(gate, APP_ID), expected)
        self.assertEqual(js, [True, False, False, False, False, False, False, False])


if __name__ == "__main__":
    unittest.main()
