"""Constants, compiled patterns, configuration models, and exceptions for babysit_merge."""

from __future__ import annotations

import re
from dataclasses import dataclass
from datetime import timedelta
from pathlib import Path

import babysit_merge_policy as merge_policy
import babysit_merge_settings as merge_settings
import babysit_postmerge as postmerge
import babysit_review_evidence as review_evidence
import babysit_whole_review as whole_review
from babysit_classify import FeedbackConfig
from babysit_util import MIN_HEAD_SHA_PREFIX_LENGTH

MERGE_HOLD_LABELS = merge_policy.MERGE_HOLD_LABELS
HUMAN_GATED_SECTION = "human-gated-label"
HOLD_ROLES_SECTION = "hold-role-labels"
HOLD_STATES_SECTION = "hold-states"
HOLD_LABELS_SECTION = "merge-hold-labels"

EXPECTED_HEAD_RE = re.compile(rf"^[0-9a-fA-F]{{{MIN_HEAD_SHA_PREFIX_LENGTH},64}}$")

# GitHub reports a mergeable PR with passing status as CLEAN, or as HAS_HOOKS with pre-receive hooks:
# https://docs.github.com/en/graphql/reference/pulls
READY_MERGE_STATES = {"CLEAN", "HAS_HOOKS"}

UNARMED_STATUS_CONTEXT = "pr-merge/unarmed"

AI_REVIEW_CHECKS: dict[str, tuple[str, ...]] = {
    f"{lane}-status": merge
    for lane, (_, _, merge) in merge_settings.load().review_lane_checks.items()
}

RATE_LIMIT_RERUN_DELAY = timedelta(hours=5)
PUBLISH_RATE_LIMIT_RERUN_DELAY = timedelta(hours=1)
PUBLISH_RATE_LIMIT = "publish-rate-limit"
NO_WAIT_RERUN_CLASSES = frozenset(
    {review_evidence.INSTALL_FAILED, review_evidence.LOST}
)
LOST_CHECK_STATES = frozenset(c.upper() for c in review_evidence.LOST_CONCLUSIONS)
LEFT_TO_A_PERSON = "left to a person: "
ACTIONS_JOB_URL_RE = re.compile(r"/actions/runs/\d+/job/(\d+)")

ASYNC_MERGE_POLL_TIMEOUT_SECONDS = 90.0
ASYNC_MERGE_POLL_INTERVAL_SECONDS = 90.0
ASYNC_TERMINAL_STATUSES = frozenset({"merged", "enqueued", "failed"})
ASYNC_UUID_RE = re.compile(r"[0-9A-Za-z-]{1,64}")
QUEUE_UNCONFIRMED_LATER_READS = 2

MERGE_QUEUE_AUTO_HOLD = (
    "base branch requires a merge queue -- auto-merge is not armed over a "
    "queue; the gate enqueues once the PR is fully ready"
)
STACK_AUTO_HOLD = (
    "stack layer -- auto-merge is not armed for a stack; the gate lands the "
    "stack through the async merge API once every layer is ready"
)

RULES_SECTION = "branch-rules"

SIGNATURE_REMEDIES = {
    "unsigned": (
        "the commit carries no signature -- configure commit signing on the "
        "writing machine (never commit.gpgsign=false)"
    ),
    "no_user": (
        "the signature is valid but the author/committer email is not linked "
        "to any GitHub account -- link that email, or rewrite the commit with "
        "a linked identity (--reset-author)"
    ),
    "unknown_key": (
        "signed with a key that is not registered on the committer's GitHub "
        "account -- upload the public key to the account"
    ),
}

DECISION_DEFAULT_MARKER_RE = re.compile(r"decision[ -]defaulted", re.I)
RATIFYING_ASSOCIATIONS = frozenset({"OWNER", "MEMBER"})
RATIFICATION_SIGNAL_RE = re.compile(
    r"\b(?:ratif(?:y|ied)|approved?|confirmed?)\b", re.I
)
DECISION_REVOKE_RE = re.compile(
    r"\bdo(?:n['"
    "\u2019"
    r"]?t| not)[\s-]*merge\b"
    r"|\bdo-not(?!-merge\b)[\s-]*merge\b"
    r"|(?<!the )(?<!the `)\bdo-not-merge\b"
    r"|(?<=the )do-not-merge\b(?!\s*labels?\b)"
    r"|(?<=the `)do-not-merge\b(?!`\s*labels?\b)",
    re.I,
)

BRANCH_UPDATE_METHOD = (
    Path(__file__).resolve().parents[3] / "scripts" / "branch-update-method.sh"
)

MERGE_QUEUE_QUERY = (
    "query($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){"
    "pullRequest(number:$n){merged isInMergeQueue isMergeQueueEnabled "
    "mergeQueueEntry{state position} autoMergeRequest{enabledAt} "
    f"timelineItems(last:{merge_policy.MAX_QUEUE_EJECTIONS_LIMIT},itemTypes:["
    "REMOVED_FROM_MERGE_QUEUE_EVENT,PULL_REQUEST_COMMIT,HEAD_REF_FORCE_PUSHED_EVENT])"
    "{nodes{__typename ... on RemovedFromMergeQueueEvent{reason createdAt}}} "
    "queueEvents:timelineItems(last:3,itemTypes:[ADDED_TO_MERGE_QUEUE_EVENT,"
    "REMOVED_FROM_MERGE_QUEUE_EVENT,PULL_REQUEST_COMMIT,HEAD_REF_FORCE_PUSHED_EVENT])"
    "{nodes{__typename ... on RemovedFromMergeQueueEvent{reason createdAt} "
    "... on AddedToMergeQueueEvent{createdAt "
    "actor{__typename ... on User{databaseId} ... on Bot{databaseId}} "
    "enqueuer{login databaseId}}}}}}}"
)
HEAD_CHANGES = ("PullRequestCommit", "HeadRefForcePushedEvent")
ADDED = "AddedToMergeQueueEvent"
REMOVED = "RemovedFromMergeQueueEvent"

# https://docs.github.com/en/graphql/reference/pulls#enqueuepullrequest
# `jump` is never sent: it puts the PR at the front of the queue.
ENQUEUE_MUTATION = (
    "mutation($id:ID!,$head:GitObjectID!){enqueuePullRequest("
    "input:{pullRequestId:$id,expectedHeadOid:$head}){mergeQueueEntry{state position}}}"
)

PENDING_MERGES_FILE = "merge-requests.json"

SQUASH_SIGNATURE_CAUSE = (
    "if the base requires signed commits, the likely cause is a body line that "
    "GitHub's 72-character wrap starts with 'committer ', which breaks the squash "
    "commit's signature; reword the body before requeuing"
)

RISK_MARKER = whole_review.RISK_MARKER
RISK_ESCALATION_LINE = (
    "This refusal has stood unchanged at this head, so a person is needed: "
    "the pr-merge lane added the human-gated label."
)
VERIFY_ESCALATION_MARKER = "<!-- babysit-merge-verify-escalation -->"
QUEUE_EJECTION_MARKER = "<!-- babysit-merge-queue-ejections -->"
MAJOR_ESCALATION_MARKER = "<!-- babysit-merge-dependabot-major -->"
SHARED_COPY_ESCALATION_MARKER = "<!-- babysit-merge-shared-copy-escalation -->"
ATTEND_QUEUE_MARKER = "<!-- work-items:escalation lane=pr-merge kind=escalated -->"
UNATTENDED_REFUSED = "unattended merge refused: "
STOP_REFUSALS = (
    "kill-switch:",
    "post-merge:",
    "rung-off:",
    merge_policy.DEFAULT_BRANCH_UNREADABLE,
    merge_policy.AUTHORITY_DIFFERS,
)
SWEEP = "queue-sweep"
UNATTENDED_QUEUE_QUERY = (
    "query($o:String!,$r:String!,$b:String!){repository(owner:$o,name:$r){"
    "mergeQueue(branch:$b){entries(first:100){totalCount nodes{enqueuedAt position "
    "enqueuer{__typename login} pullRequest{id number}}}}}}"
)
DISARM_MUTATION = postmerge.DISARM_MUTATION
_CONTROL = re.compile(r"[\x00-\x08\x0b-\x1f\x7f-\x9f\u2028\u2029]")

_FORCE_PUSHES_QUERY = (
    "query($o:String!,$r:String!,$n:Int!,$c:String){repository(owner:$o,name:$r){"
    "pullRequest(number:$n){timelineItems(first:100,after:$c,itemTypes:[HEAD_REF_FORCE_PUSHED_EVENT])"
    "{pageInfo{hasNextPage endCursor}"
    "nodes{... on HeadRefForcePushedEvent{beforeCommit{oid}}}}}}}"
)
_FORCE_PUSH_PAGES = 10
_LANE_AUTHORS = review_evidence.LANE_AUTHORS
_EDITS_QUERY = (
    "query($ids:[ID!]!){nodes(ids:$ids){... on IssueComment"
    "{id lastEditedAt editor{__typename login} userContentEdits(first:100)"
    "{totalCount nodes{editedAt deletedAt editor{__typename login} diff}}}}}"
)
_LANE_WORKFLOWS = {lane: path for lane, (path, _) in review_evidence.LANES.items()}

MERGE_GROUP_FAILURES_SECTION = "merge-group-failures-paged"
INFRA_ENTRY_SECTION = "infra-queue-entry"
MAIN_RUNS_SECTION = "main-workflow-runs"
MERGE_GROUP_RUN_FIELDS = (
    "id",
    "run_attempt",
    "status",
    "head_branch",
    "head_sha",
    "html_url",
    "created_at",
    "updated_at",
    "workflow_id",
)
MERGE_GROUP_FAILURE_PAGES = 5

REMOVAL_RUN_WINDOW = timedelta(minutes=2)
SERVER_ERROR_HOLD = (
    r"\bHTTP 5\d\d with a Retry-After(?:: no call to it before"
    r"|; no call to it before|, which holds ')"
)
RATE_LIMIT_ANNOTATION_RE = re.compile(
    r"rate limited past rate-limit-wait-seconds"
    r"|\bGitHub's (?:[\w-]+ )?API rate limit (?:holds until|blocks)\b"
    r"|\bhit GitHub's (?:[\w-]+ )?API rate limit\b"
    rf"|{SERVER_ERROR_HOLD}"
)
HOLD_RESET_RE = re.compile(
    rf"rate.limit|floor share|{SERVER_ERROR_HOLD}", re.IGNORECASE
)
GENERIC_FAILURE_RE = re.compile(
    r"Process completed with exit code \d+\.|.*; re-run this run\.", re.DOTALL
)
CONSEQUENCE_RE = re.compile(
    r"#\d+: pr-verify has not passed this head; .*"
    r"|Cannot verify the merge group's managed files \(\d+ problem\(s\) above\)\."
    r"|The queued pull request could not be resolved; refusing to pass the .*"
)
HYGIENE_HEADLINE_RE = re.compile(
    r"Hygiene check \S+ finished with outcome: \w+\. (?:Last lines of its "
    r"output:|This gate runs as a composite action;[^\n]*:)\s*"
)
LINE_WRAPPER_RE = re.compile(r"^(?:::error::|[\w-]*[./][\w./-]*:(?:\d+:)? )+")
PRODUCER_LINE_RE = re.compile(
    r"gh: |could not read [^:;]+: |'gh api [^']*' |(?:GET|POST|PUT|PATCH|DELETE) https://\S+ "
    r"|#\d+: |The (?:self-hosted )?runner\b"
)
INFRA_CAUSE_LINES = {
    "rate-limit": re.compile(
        rf"{RATE_LIMIT_ANNOTATION_RE.pattern}|\bAPI rate limit exceeded\b"
    ),
    "read-floor": re.compile(r"\b(?:read|stop)-floor share\b"),
    "verify-unreadable": re.compile(r"\bverify:unreadable\b"),
    "kill-switch": re.compile(r"\bthe lanes kill switch is on\b"),
    "lost-runner": re.compile(
        r"lost communication with the server|runner has received a shutdown signal",
        re.IGNORECASE,
    ),
}
MAIN_RED = "main-red"
MAIN_RED_WINDOW = timedelta(hours=3)
ISO_STAMP_RE = re.compile(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ")
DEFAULT_RESET = timedelta(hours=1)
PASSING_JOB_CONCLUSIONS = frozenset({"success", "skipped", "neutral"})


@dataclass(frozen=True)
class ReviewSettleConfig:
    """Hold a merge while a configured reviewer's current-head review is in flight.

    A reviewer that re-reviews on push posts minutes after the head moves, so a
    gate that reads only GitHub's mergeability can report CLEAN during that
    window and merge past findings that land seconds later (#1629). Both fields
    are required together: no duration is defaulted here, because how long a
    reviewer takes is a property of the reviewer, not of this gate.
    """

    reviewer_logins: frozenset[str]
    settle_seconds: int


@dataclass(frozen=True)
class AutopilotMergeTierConfig:
    """The extra criteria the #476 autopilot merge tier gates on, over the base
    readiness gate that every tier already shares.

    Present only when the caller passes `--autopilot-merge-tier`; absent (None)
    the gate behaves exactly as it always has, so worker/autopilot's existing
    gate-proven merges are unchanged. Every field is caller-supplied and the
    umbrella flag refuses to run with any of the three required sets empty, so
    the tier is fail-closed: it can never merge without knowing which authors are
    pipeline lanes, which login the distinct bot approver posts under, and which
    labels veto a merge.
    """

    lane_logins: frozenset[str]
    approver_bot_logins: frozenset[str]
    block_labels: frozenset[str]

    @property
    def automation_actor_config(self) -> FeedbackConfig:
        """Classify every configured pipeline identity as a bot for the
        blocking-comment and ratification scans.

        A lane or approver account GitHub misreports as a `User` (no `[bot]`
        suffix) passes the structural `is_bot` fallback in
        `find_distinct_bot_approval` but would otherwise read as a human here: a
        configured identity is *always* automation for these scans -- never a
        human blocking comment, never a maintainer ratifying its own decision-default
        marker (the #450 attribution-drift hazard the ratification design
        excludes).
        """
        return FeedbackConfig(
            extra_bot_logins=self.approver_bot_logins | self.lane_logins
        )


class HeadPusherUnprovenError(Exception):
    """A head commit's pusher cannot be shown not to be a human."""


HeadPusherUnproven = HeadPusherUnprovenError


class HeadFileUnprovenError(RuntimeError):
    """A verdict about one path (`_head_file`): it 404s at the head and the
    comparison does not prove it removed. Another path may still read."""


HeadFileUnproven = HeadFileUnprovenError

__all__ = [
    "ACTIONS_JOB_URL_RE",
    "ADDED",
    "AI_REVIEW_CHECKS",
    "ASYNC_MERGE_POLL_INTERVAL_SECONDS",
    "ASYNC_MERGE_POLL_TIMEOUT_SECONDS",
    "ASYNC_TERMINAL_STATUSES",
    "ASYNC_UUID_RE",
    "ATTEND_QUEUE_MARKER",
    "BRANCH_UPDATE_METHOD",
    "CONSEQUENCE_RE",
    "DECISION_DEFAULT_MARKER_RE",
    "DECISION_REVOKE_RE",
    "DEFAULT_RESET",
    "DISARM_MUTATION",
    "ENQUEUE_MUTATION",
    "EXPECTED_HEAD_RE",
    "GENERIC_FAILURE_RE",
    "HEAD_CHANGES",
    "HOLD_LABELS_SECTION",
    "HOLD_RESET_RE",
    "HOLD_ROLES_SECTION",
    "HUMAN_GATED_SECTION",
    "HYGIENE_HEADLINE_RE",
    "INFRA_CAUSE_LINES",
    "INFRA_ENTRY_SECTION",
    "ISO_STAMP_RE",
    "LEFT_TO_A_PERSON",
    "LINE_WRAPPER_RE",
    "LOST_CHECK_STATES",
    "MAIN_RED",
    "MAIN_RED_WINDOW",
    "MAIN_RUNS_SECTION",
    "MAJOR_ESCALATION_MARKER",
    "MERGE_GROUP_FAILURES_SECTION",
    "MERGE_GROUP_FAILURE_PAGES",
    "MERGE_GROUP_RUN_FIELDS",
    "MERGE_HOLD_LABELS",
    "MERGE_QUEUE_AUTO_HOLD",
    "MERGE_QUEUE_QUERY",
    "NO_WAIT_RERUN_CLASSES",
    "PASSING_JOB_CONCLUSIONS",
    "PENDING_MERGES_FILE",
    "PRODUCER_LINE_RE",
    "PUBLISH_RATE_LIMIT",
    "PUBLISH_RATE_LIMIT_RERUN_DELAY",
    "QUEUE_EJECTION_MARKER",
    "QUEUE_UNCONFIRMED_LATER_READS",
    "RATE_LIMIT_ANNOTATION_RE",
    "RATE_LIMIT_RERUN_DELAY",
    "RATIFICATION_SIGNAL_RE",
    "RATIFYING_ASSOCIATIONS",
    "READY_MERGE_STATES",
    "REMOVAL_RUN_WINDOW",
    "REMOVED",
    "RISK_ESCALATION_LINE",
    "RISK_MARKER",
    "RULES_SECTION",
    "SERVER_ERROR_HOLD",
    "SHARED_COPY_ESCALATION_MARKER",
    "SIGNATURE_REMEDIES",
    "SQUASH_SIGNATURE_CAUSE",
    "STACK_AUTO_HOLD",
    "STOP_REFUSALS",
    "SWEEP",
    "UNARMED_STATUS_CONTEXT",
    "UNATTENDED_QUEUE_QUERY",
    "UNATTENDED_REFUSED",
    "VERIFY_ESCALATION_MARKER",
    "_CONTROL",
    "_EDITS_QUERY",
    "_FORCE_PUSHES_QUERY",
    "_FORCE_PUSH_PAGES",
    "_LANE_AUTHORS",
    "_LANE_WORKFLOWS",
    "AutopilotMergeTierConfig",
    "HeadFileUnproven",
    "HeadPusherUnproven",
    "ReviewSettleConfig",
]
