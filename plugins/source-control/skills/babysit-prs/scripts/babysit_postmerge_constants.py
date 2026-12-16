"""Constants, regular expressions, GraphQL queries, and type aliases for post-merge checks."""

from __future__ import annotations

import re
from collections.abc import Callable
from datetime import timedelta
from typing import Any

import babysit_merge_policy as policy
from babysit_merge_policy_models import DEFAULT_HUMAN_GATED_LABEL

FULL_RUN_WORKFLOW = "pr-require-checks.yml"
CANARY_WORKFLOW = "post-merge-detect-silent-revert.yml"
CANARY_PATH = f".github/workflows/{CANARY_WORKFLOW}"
LANE_DISPATCH_WORKFLOW = ".github/workflows/on-pull-request-merge.yml"
LANE_DISPATCH_ARTIFACT = "pr-merge-dispatched-"
LANE_DISPATCH_ACTOR = "github-actions[bot]"
LANE_RERUN_ARTIFACT = "pr-merge-rerun-"
LANE_DISPATCH_EVENTS = frozenset({"schedule", "workflow_dispatch", "push"})
LANE_RERUN_EVENTS = frozenset({"schedule", "workflow_dispatch"})
LANE_ALERT_ARTIFACT = "pr-merge-alerted-"
LANE_ALERT_EVENTS = LANE_RERUN_EVENTS
LANE_RECORDS_ENV = "BABYSIT_POSTMERGE_LANE_RECORDS"
LANE_RECORDS_VERSION = 1
_LANE_RECORD_NAME = re.compile(
    r"pr-merge-(?:dispatched-[1-9][0-9]{0,15}|rerun-[1-9][0-9]{0,15}-attempt-2)"
)
ATTEMPTS_ENV = "BABYSIT_POSTMERGE_ATTEMPTS"
ATTEMPTS_VERSION = 1
ATTEMPT_JOBS_VERSION = 1
COMPARE_SECTION = "postmerge-compare"
_ATTEMPT_KEY = re.compile(r"[1-9][0-9]{0,15}:[1-9][0-9]{0,2}")
ATTEMPT_JOBS_MAX_AGE = timedelta(days=30)
ATTEMPT_JOBS_MAX = 400
ATTEMPT_JOBS_BYTES = 32_768
FULL_RUN_ALLOWANCE = timedelta(minutes=80)
DISPATCH_DEADLINE = timedelta(hours=6)
DEMOTION_FILERS = ("github-actions[bot]",)
HUMAN_GATED_ROLE = "human-gated"
SELF_CLEARING_SIGNALS = ("schedule", "dispatch")
_RECORD_TEXT = re.compile(r"[^- A-Za-z0-9._:,/();]")
DEFAULT_ROLE_LABEL = DEFAULT_HUMAN_GATED_LABEL
OWNER_DECISION_ROLE = "owner-decision"
DEFAULT_OWNER_DECISION_LABEL = "needs-owner-decision"
STANDARDS_SYNC_ROLE = "standards-sync"
DEFAULT_STANDARDS_SYNC_LABEL = "standards-sync"
FAILURE_NOTE = "The post-merge check found this failure again: "
MERGED_PAGE_SIZE = 100
RUN_PAGE_SIZE = 100
RUN_WINDOW_READS = 16
_SECOND = timedelta(seconds=1)
MERGED_PAGE_LIMIT = 30
FAILED_CONCLUSIONS = (
    "failure",
    "timed_out",
    "cancelled",
    "startup_failure",
    "action_required",
)
HYGIENE_AGGREGATE_STEP = "Aggregate hygiene results"
UNATTRIBUTABLE_GATES = frozenset({"gitleaks failed"})
SUITE_STEPS = {
    "Run this leg's shell suites": "bash",
    "Run this leg's Python suites": "python",
}
PLAN_SCRIPT = "scripts/plan-test-lanes.sh"
SELECTOR_PATHS = (
    "scripts/plan-test-lanes.",
    "scripts/affected-tests",
    "scripts/lib/",
    "scripts/suite-seconds.txt",
    "scripts/outside-node-",
    "scripts/test-windows-",
    "scripts/run-plugin-tests",
    "scripts/sync-shared-copies.sh",
    "scripts/shared-copies.txt",
)
PLAN_TIMEOUT_SECONDS = 600
GATE_SUITE_PREFIXES = (
    "plugins/source-control/skills/babysit-prs/scripts/",
    "docs/conventions/pr-pipeline/",
    ".github/actions/",
    ".github/scripts/pr-merge/",
    ".github/scripts/post-merge-demotion-alert/",
    "scripts/post-merge-demotion-alert.",
    "scripts/plan-test-lanes.",
    "scripts/affected-tests.",
)
QUARANTINE_NOTE = "The quarantined suite failed again: "
QUARANTINE_CHANGED = "quarantine_changed"
BORN_TRIAGED = "<!-- work-items:born-triaged -->"
_SUITE_RE = re.compile(r"[A-Za-z0-9_][A-Za-z0-9._/-]*")
_FULL_SHA = re.compile(r"[0-9a-f]{40}")

_LOG_STAMP = re.compile(r"^\ufeff?\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d+)?Z ?")
_BASH_START = re.compile(r"=== (\S+\.test\.sh) ===")
_BASH_PASS = re.compile(r"PASS: (\S+)")
_BASH_FAIL = re.compile(r"FAIL: (\S+\.test\.sh)")
_BASH_NO_RESULT = re.compile(
    r"FAIL: (\S+\.test\.sh) \(no result recorded; the worker never reported\)"
)
_BASH_NONCE = re.compile(r"Advisory nonce: ([0-9a-f]{16})")
_BASH_ADVISORY = re.compile(
    r"(?:::warning(?: title=[^:]*)?::|##\[warning\])(\S+) failed \(exit \d+\) but is advisory"
    r" on this run \(nonce ([0-9a-f]{16})[;)]"
)
_PYTEST_CALL = re.compile(r"python -m pytest .* -- (\S+) # nonce ([0-9a-f]{16})")
_PYTEST_EXIT = re.compile(r"pytest exit (\d+) -- (\S+) # nonce ([0-9a-f]{16})")

SIGNAL_SCHEDULE = "schedule"
SIGNAL_DISPATCH = "dispatch"
SIGNAL_CANARY = "canary"
SIGNAL_READ_BACK = "read-back"
FULL_RUN_EVENTS = {SIGNAL_SCHEDULE: "schedule", SIGNAL_DISPATCH: "workflow_dispatch"}

GREEN, FLAKE, RED, RERUN, PENDING = "green", "flake", "red", "rerun", "pending"
SETTLED = "settled"
SETTLE_COMPARE_CAP = 5
SETTLE_COMPARE_BUDGET = 20

EXIT_FAILURE, EXIT_UNREADABLE, EXIT_WRITE_FAILED, EXIT_UNVERIFIED = 1, 3, 4, 5
EXIT_NOT_ALERTED = 4
EXIT_UNCOVERED = 6

HOLD_UNLISTED_RECORD = "unlisted-record"
HOLD_RECOVERY_UNRECORDED = "recovery-unrecorded"

IsHuman = Callable[[Any], bool]
AutoMerge = policy.AutoMerge

ENQUEUE_EVENTS = 10
MERGED_QUERY = (
    "query PostMergeMerged($o:String!,$r:String!,$b:String!,$c:String){"
    "repository(owner:$o,name:$r){pullRequests(baseRefName:$b,states:MERGED,"
    f"first:{MERGED_PAGE_SIZE},after:$c,orderBy:{{field:UPDATED_AT,direction:DESC}}){{"
    "pageInfo{hasNextPage endCursor} nodes{number url mergedAt updatedAt headRefOid "
    "mergedBy{__typename login} author{__typename login} isCrossRepository "
    "mergeCommit{oid parents(first:1){nodes{oid}}} "
    f"timelineItems(itemTypes:[ADDED_TO_MERGE_QUEUE_EVENT],last:{ENQUEUE_EVENTS}){{"
    "pageInfo{hasPreviousPage} nodes{"
    "... on AddedToMergeQueueEvent{createdAt actor{__typename login} enqueuer{__typename login}}}} "
    "autoMerge:timelineItems(itemTypes:[AUTO_MERGE_ENABLED_EVENT,AUTO_MERGE_DISABLED_EVENT],last:1){nodes{"
    "__typename ... on AutoMergeEnabledEvent{createdAt actor{__typename login}} "
    "... on AutoMergeDisabledEvent{createdAt actor{__typename login}}}}}}}}"
)
QUEUE_QUERY = (
    "query PostMergeQueue($o:String!,$r:String!,$b:String!){repository(owner:$o,name:$r){"
    "mergeQueue(branch:$b){entries(first:100){totalCount nodes{"
    "enqueuer{__typename login} pullRequest{id number}}}}}}"
)
DEQUEUE_MUTATION = "mutation PostMergeDequeue($id:ID!){dequeuePullRequest(input:{id:$id}){clientMutationId}}"
ARMED_QUERY = (
    "query PostMergeArmed($o:String!,$r:String!,$b:String!,$c:String){"
    "repository(owner:$o,name:$r){pullRequests(states:OPEN,baseRefName:$b,"
    "first:100,after:$c){pageInfo{hasNextPage endCursor} nodes{id number "
    "author{__typename login} autoMergeRequest{enabledBy{__typename login}}}}}}"
)
ARMED_PAGE_LIMIT = 10
DISARM_MUTATION = (
    "mutation PostMergeDisarm($id:ID!){"
    "disablePullRequestAutoMerge(input:{pullRequestId:$id}){clientMutationId}}"
)

PIN_RUNGS = ("C2", "C3")
PIN_RE = re.compile(
    r"^<!-- babysit-merge-pin sha=([0-9a-f]{40})(?: rung=(C2|C3))? -->$"
)
PIN_RECORD_RE = re.compile(
    rf"{PIN_RE.pattern}|^<!-- babysit-merge-unpin sha=([0-9a-f]{{40}}) -->$"
)
PIN_QUERY = (
    "query PostMergePin($o:String!,$r:String!,$n:Int!,$c:String){repository(owner:$o,name:$r){"
    "pullRequest(number:$n){author{__typename login} "
    "reviews(last:1){nodes{author{__typename login} submittedAt}} "
    "comments(first:100,after:$c){pageInfo{hasNextPage endCursor} nodes{"
    "author{__typename login} body createdAt lastEditedAt}}}}}"
)
PIN_PAGE_LIMIT = 30
PIN_BATCH = 20
PIN_COMMENTS = (
    "author{__typename login} "
    "comments(first:100){pageInfo{hasNextPage endCursor} nodes{"
    "author{__typename login} body lastEditedAt}}"
)
SETTLED_RE = re.compile(r"^<!-- babysit-merge-settled sha=([0-9a-f]{40}) -->$")

_QUARANTINE_RE = re.compile(r"<!-- post-merge-quarantine suite=(\S+) -->")
_UNREAD = object()
NEEDS_HUMAN_STATE = "needs-human"

ANCHOR_ARTIFACT = "pr-merge-post-merge-anchor"
ANCHOR_FILE = "anchor.json"
ANCHOR_ENV = "BABYSIT_POSTMERGE_ANCHOR"
ANCHOR_VERSION = 1
ANCHOR_EVENTS = LANE_RERUN_EVENTS
ANCHOR_LISTING_PAGES = 2
ANCHOR_READ_LIMIT = 8
_SENDER_READS = 3

VERIFYING_WORKFLOWS = frozenset(
    f".github/workflows/{w}" for w in (FULL_RUN_WORKFLOW, CANARY_WORKFLOW)
)
IDLE_HEADROOM = timedelta(minutes=10)
QUARANTINE_MARKER = "<!-- post-merge-quarantine "
UNREADABLE_KEY = "unreadableRecompute"

__all__ = [
    "ANCHOR_ARTIFACT",
    "ANCHOR_ENV",
    "ANCHOR_EVENTS",
    "ANCHOR_FILE",
    "ANCHOR_LISTING_PAGES",
    "ANCHOR_READ_LIMIT",
    "ANCHOR_VERSION",
    "ARMED_PAGE_LIMIT",
    "ARMED_QUERY",
    "ATTEMPTS_ENV",
    "ATTEMPTS_VERSION",
    "ATTEMPT_JOBS_BYTES",
    "ATTEMPT_JOBS_MAX",
    "ATTEMPT_JOBS_MAX_AGE",
    "ATTEMPT_JOBS_VERSION",
    "AutoMerge",
    "BORN_TRIAGED",
    "CANARY_PATH",
    "CANARY_WORKFLOW",
    "COMPARE_SECTION",
    "DEFAULT_OWNER_DECISION_LABEL",
    "DEFAULT_ROLE_LABEL",
    "DEFAULT_STANDARDS_SYNC_LABEL",
    "DEMOTION_FILERS",
    "DEQUEUE_MUTATION",
    "DISARM_MUTATION",
    "DISPATCH_DEADLINE",
    "ENQUEUE_EVENTS",
    "EXIT_FAILURE",
    "EXIT_NOT_ALERTED",
    "EXIT_UNCOVERED",
    "EXIT_UNREADABLE",
    "EXIT_UNVERIFIED",
    "EXIT_WRITE_FAILED",
    "FAILED_CONCLUSIONS",
    "FAILURE_NOTE",
    "FLAKE",
    "FULL_RUN_ALLOWANCE",
    "FULL_RUN_EVENTS",
    "FULL_RUN_WORKFLOW",
    "GATE_SUITE_PREFIXES",
    "GREEN",
    "HOLD_RECOVERY_UNRECORDED",
    "HOLD_UNLISTED_RECORD",
    "HUMAN_GATED_ROLE",
    "OWNER_DECISION_ROLE",
    "HYGIENE_AGGREGATE_STEP",
    "IDLE_HEADROOM",
    "IsHuman",
    "LANE_ALERT_ARTIFACT",
    "LANE_ALERT_EVENTS",
    "LANE_DISPATCH_ACTOR",
    "LANE_DISPATCH_ARTIFACT",
    "LANE_DISPATCH_EVENTS",
    "LANE_DISPATCH_WORKFLOW",
    "LANE_RECORDS_ENV",
    "LANE_RECORDS_VERSION",
    "LANE_RERUN_ARTIFACT",
    "LANE_RERUN_EVENTS",
    "MERGED_PAGE_LIMIT",
    "MERGED_PAGE_SIZE",
    "MERGED_QUERY",
    "NEEDS_HUMAN_STATE",
    "PENDING",
    "PIN_BATCH",
    "PIN_COMMENTS",
    "PIN_PAGE_LIMIT",
    "PIN_QUERY",
    "PIN_RE",
    "PIN_RECORD_RE",
    "PIN_RUNGS",
    "PLAN_SCRIPT",
    "PLAN_TIMEOUT_SECONDS",
    "QUARANTINE_CHANGED",
    "QUARANTINE_MARKER",
    "QUARANTINE_NOTE",
    "QUEUE_QUERY",
    "RED",
    "RERUN",
    "RUN_PAGE_SIZE",
    "RUN_WINDOW_READS",
    "SELECTOR_PATHS",
    "SELF_CLEARING_SIGNALS",
    "SETTLED",
    "SETTLED_RE",
    "SETTLE_COMPARE_BUDGET",
    "SETTLE_COMPARE_CAP",
    "SIGNAL_CANARY",
    "SIGNAL_DISPATCH",
    "SIGNAL_READ_BACK",
    "SIGNAL_SCHEDULE",
    "STANDARDS_SYNC_ROLE",
    "SUITE_STEPS",
    "UNATTRIBUTABLE_GATES",
    "UNREADABLE_KEY",
    "VERIFYING_WORKFLOWS",
    "_ATTEMPT_KEY",
    "_BASH_ADVISORY",
    "_BASH_FAIL",
    "_BASH_NONCE",
    "_BASH_NO_RESULT",
    "_BASH_PASS",
    "_BASH_START",
    "_FULL_SHA",
    "_LANE_RECORD_NAME",
    "_LOG_STAMP",
    "_PYTEST_CALL",
    "_PYTEST_EXIT",
    "_QUARANTINE_RE",
    "_RECORD_TEXT",
    "_SECOND",
    "_SENDER_READS",
    "_SUITE_RE",
    "_UNREAD",
]
