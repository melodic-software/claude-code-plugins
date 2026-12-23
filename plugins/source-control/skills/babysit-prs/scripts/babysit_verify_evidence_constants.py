"""Constants, artifact name grammar, refusal codes, and GraphQL queries for verifier evidence."""

from __future__ import annotations

import importlib
import itertools
import re
import sys
from datetime import timedelta
from types import ModuleType

import babysit_run_cache as run_cache


def _ve() -> ModuleType:
    return sys.modules.get("babysit_verify_evidence") or importlib.import_module(
        "babysit_verify_evidence"
    )


WORKFLOW_PATH = ".github/workflows/pr-verify.yml"
CHECKS_WORKFLOW = "pr-require-checks.yml"
DRAFT_STEP = "Note a draft"
TRUSTED_ACTORS_PATH = ".github/standards/trusted-actors/trusted-actors.json"
TOKEN_ENV = "BABYSIT_VERIFY_GH_TOKEN"  # noqa: S105 -- environment variable name, not a secret
LISTING_ENV = "BABYSIT_VERIFY_LISTING"
NO_INCREMENTAL_WAITS_ENV = "BABYSIT_VERIFY_NO_INCREMENTAL_WAITS"
HEAD_REFS_ENV = "BABYSIT_VERIFY_HEAD_REFS"
INDEX_PREFIX = "pr-verify-index-"
LEGACY_FAILS_FILE = "verify-legacy-fails.json"
LEGACY_FAILS_ENV = "BABYSIT_VERIFY_LEGACY_FAILS"
LEGACY_FAILS_VERSION = 1
INDEX_RUNS_CAP = 120
INDEX_NAMES_CAP = 100
INDEX_READS_PREFIX = "babysit-index-reads"
SUPERSEDE_PREFIX = "babysit-verify-supersede"
EMPTY_ETAG_SUFFIX = ".empty-etag"
EMPTY_ETAG_SEED_NAME = "babysit-empty-etag-seed"
EMPTY_NAMED = {"total_count": 0, "artifacts": []}
ETAG_RE = re.compile(r'(W/)?"[!#-~]{1,200}"')
NOT_MODIFIED_RE = re.compile(r"^gh: HTTP 304$", re.MULTILINE)
PULL_ENV = "BABYSIT_VERIFY_PULL"
HEAD_REFS_VERSION = 1
ARTIFACT_ID_RE = re.compile(r"[1-9][0-9]{0,15}")
NAMED_ISSUES_MAX = 10
NAME_RE = re.compile(
    r"pr-verify-([1-9][0-9]{0,9})-([0-9a-f]{40})-"
    r"(pass(?:-notes)?(?=(?:-[0-9a-f]{16})?\Z)|fail)"
    r"(?:-([0-9a-f]{16}))?"
    rf"(?:-i([1-9][0-9]{{0,9}}(?:\.[1-9][0-9]{{0,9}}){{0,{NAMED_ISSUES_MAX - 1}}}))?"
)
HEAD_REF_DIGEST_HEX = 16


def named_issues(match: re.Match[str]) -> frozenset[int]:
    """The issue numbers a `NAME_RE` match names; none for an older name."""
    return frozenset(int(n) for n in match[5].split(".")) if match[5] else frozenset()


NAME_MAX = 10 + 11 + 40 + 5 + 17 + 2 + NAMED_ISSUES_MAX * 10 + NAMED_ISSUES_MAX - 1
FAIL_PREFIX_RE = re.compile(r"pr-verify-([0-9]+)-([0-9a-f]{40})-fail")


def verdict_name(name: str) -> re.Match[str] | None:
    """`NAME_RE`'s full match of `name`, when it is at most `NAME_MAX` long
    and its issues, if any, are ascending and each listed once; else None,
    as for any other name."""
    match = NAME_RE.fullmatch(name) if len(name) <= NAME_MAX else None
    if match is None or not match[5]:
        return match
    numbers = [int(n) for n in match[5].split(".")]
    return match if all(a < b for a, b in itertools.pairwise(numbers)) else None


PASSES = ("pass", "pass-notes")
BODY_NOTE = "PR body"
NOTES_MAX = 30
# Artifacts last at most 90 days in a public repository; 80 leaves ten days of margin:
# https://docs.github.com/en/organizations/managing-organization-settings/configuring-the-retention-period-for-github-actions-artifacts-and-logs-in-your-organization
TOO_OLD_DAYS = 80
# `GET /pulls/{n}/commits` lists at most 250 commits:
# https://docs.github.com/en/rest/pulls/pulls#list-commits-on-a-pull-request
COMMITS_CAP = 250
LISTING_WAITS = (2.0, 4.0)
PASS_RECORD_WAITS = (5.0, 15.0, 30.0)
LISTING_PAGE_SECONDS = 1.0
LISTING_TOP_UP_PAGES = 7
LISTING_TIMEOUT_SECONDS = 300.0
DEADLINE_ENV = "BABYSIT_VERIFY_DEADLINE_SECONDS"
CALLER_ENV = "BABYSIT_VERIFY_CALLER"
DEADLINE_MARGIN_SECONDS = 15.0
DEADLINE_UNREADABLE = "the artifact listing does not fit in the caller's limit"
LISTING_TIMEOUT_FLOOR = 60.0
LISTING_PAGES_CAP = (
    int(LISTING_TIMEOUT_SECONDS / LISTING_PAGE_SECONDS) - LISTING_TOP_UP_PAGES
)
LISTING_MAX_AGE = run_cache.MAX_AGE
LISTING_OVERLAP = timedelta(hours=2)
LISTING_CARRY_MAX_AGE = timedelta(hours=3)
LISTING_PAGE_SIZE = 100
EARLY_DELETION_LEAD = timedelta(hours=2)
NEAR_EXPIRY_PAGE_CAP = 24
NEAR_EXPIRY_ID_READ_CAP = 34
NEAR_EXPIRY_CAP_CAUSE = "near-expiry-cap"
NEAR_EXPIRY_DEADLINE_CAUSE = "near-expiry-deadline"
INCREMENTAL_WAITS = (15.0, 30.0)
INCREMENTAL_READS = 1 + len(INCREMENTAL_WAITS)


def no_incremental_waits() -> bool:
    """Whether `NO_INCREMENTAL_WAITS_ENV` is `1`: one incremental read, and a
    miss lists every page at once, with no `INCREMENTAL_WAITS`."""
    return _ve().os.environ.get(NO_INCREMENTAL_WAITS_ENV) == "1"


LISTING_MISS_PREFIX = "babysit-listing-miss"
LATE_PASS_PREFIX = "babysit-late-pass"  # noqa: S105 -- artifact prefix, not a password


class _CountMissed:
    """`Reader._incremental`'s answer when its pages read whole but do not
    hold the live count: `COUNT_MISSED` (fewer), the one case read again on
    the same base, or `COUNT_OVER` (more, a top-up's over-count left short,
    or an incremental count left short once the near-expiry caps cannot
    cover another read), which goes to the whole listings, since no wait
    removes an entry GitHub no longer counts."""


COUNT_MISSED = _CountMissed()
COUNT_OVER = _CountMissed()
FAILED_LISTING_SUFFIX = ".failed"
OVERCOUNT_FALLBACK_SUFFIX = ".overcount-fallback"


def _overcount_refusal(outcome: str) -> str:
    """A later Reader's refusal once the job's over-count whole listing was
    taken, starting with `DEADLINE_UNREADABLE` when that listing ran out of a
    caller's time, so verify-cap.mjs skips the round as it did for that one."""
    refusal = (
        "repository artifacts: the pages held more than GitHub's live "
        "artifact count, and this job already took its whole listing for that"
    )
    if outcome.startswith(DEADLINE_UNREADABLE):
        return f"{DEADLINE_UNREADABLE}: {refusal} ({outcome})"
    return refusal


LISTING_READS = 3
NETWORK_ERRORS = (
    "error connecting to",
    "connection reset by peer",
    "connection refused",
    "i/o timeout",
    "tls handshake timeout",
    "unexpected eof",
    "unexpected end of json input",
)
PAGE_NOT_JSON = re.compile(r"\bpage \d+ is not json$")
FAIL = "verify:fail"
EARLIER_FAIL = "verify:earlier-fail"
REPEATED_FAIL = "verify:repeated-fail"
MISSING = "verify:missing"
UNREADABLE = "verify:unreadable"
QUEUE_READS = "verify:queue-reads"
TOO_OLD = "verify:too-old"
UNTRUSTED_SPEC = "verify:untrusted-spec"
SPEC_CHANGED = "verify:spec-changed"
INELIGIBLE = "verify:ineligible"
INTENT_PULL_REQUEST = "pull-request"
NEEDS_HUMAN = (UNTRUSTED_SPEC,)
VERIFY_FINAL = (REPEATED_FAIL,)
CLOSE_VERIFY = "verify"
NOT_CONVERGING = "feedback-not-converging"
CLOSE_REASONS = (CLOSE_VERIFY, NOT_CONVERGING)
LANE_STOPPED_FEEDBACK = "<!-- pr-unblock:lane-stopped activity=address-feedback -->"
SIBLING_UNREADABLE = "a FAIL run of a pull request for the same issue"
CAPPED_CLOSE_RE = re.compile(
    r"<!-- verify-capped-close pr=([1-9][0-9]{0,9}) heads=((?:[0-9a-f]{40},)*(?:[0-9a-f]{40})?)"
    r"(?: attempt=([0-9]+) of=([0-9]+)( parked)?)? -->"
)
STANDING = (FAIL, REPEATED_FAIL)
# An issue's comments, a page of up to 100 (GraphQL `first` is 1-100) with the cursor to the next:
# https://docs.github.com/en/graphql/overview/rate-limits-and-query-limits-for-the-graphql-api
COMMENT_FIELDS = (
    "totalCount pageInfo{hasNextPage endCursor} nodes{databaseId createdAt "
    "updatedAt lastEditedAt body author{...actor} editor{...actor}}"
)
COMMENT_PAGES = 10
ISSUE_FIELDS = (
    "number lastEditedAt repository{nameWithOwner} "
    "labels(first:100){totalCount nodes{name}} "
    f"comments(first:100){{{COMMENT_FIELDS}}} "
    "closedByPullRequestsReferences(first:50,includeClosedPrs:true){totalCount "
    "nodes{number state author{...actor} repository{nameWithOwner}}}"
)
ISSUE_LISTS = ("comments", "closedByPullRequestsReferences")
ACTOR_FRAGMENT = (
    "fragment actor on Actor{__typename login "
    "... on User{databaseId} ... on Bot{databaseId}}"
)
CLOSING_QUERY = (
    "query($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){"
    "pullRequest(number:$n){body closingIssuesReferences(first:10){totalCount "
    f"nodes{{{ISSUE_FIELDS}}}}}}}}}}}{ACTOR_FRAGMENT}"
)
REFS_MARK = "refsLink"
REFS_QUERY = (
    "query($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){"
    f"issueOrPullRequest(number:$n){{__typename ... on Issue{{{ISSUE_FIELDS}}}}}}}}}"
    f"{ACTOR_FRAGMENT}"
)
SPLIT_CHILD_QUERY = (
    "query($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){"
    "issue(number:$n){body lastEditedAt author{...actor} editor{...actor} "
    "parent{number repository{nameWithOwner} body lastEditedAt author{...actor} "
    f"editor{{...actor}} comments(first:100){{{COMMENT_FIELDS}}}}}}}}}}}"
    f"{ACTOR_FRAGMENT}"
)
COMMENT_PAGE_QUERY = (
    "query($o:String!,$r:String!,$n:Int!,$after:String!){repository(owner:$o,name:$r){"
    f"issue(number:$n){{number comments(first:100,after:$after){{{COMMENT_FIELDS}}}}}}}}}"
    f"{ACTOR_FRAGMENT}"
)
RELINK_QUERY = (
    "query($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){"
    "pullRequest(number:$n){userContentEdits(first:100){totalCount "
    "nodes{editedAt editor{...actor}}} "
    "timelineItems(first:100,itemTypes:[CONNECTED_EVENT,DISCONNECTED_EVENT]){"
    "filteredCount nodes{... on ConnectedEvent{createdAt actor{...actor}} "
    "... on DisconnectedEvent{createdAt actor{...actor}}}}}}}"
    f"{ACTOR_FRAGMENT}"
)
ADMISSION_RULES_PATH = ".github/scripts/lib/admission-rules.json"
RECURRING_SCHEDULE_PATH = ".github/recurring-schedule.json"
ACTIONS_ISSUE_QUERY = (
    "query($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){"
    "issue(number:$n){title body lastEditedAt author{...actor} editor{...actor}}}}"
    f"{ACTOR_FRAGMENT}"
)
# magic-id: allow GitHub platform github-actions[bot] user ID (https://docs.github.com/en/rest/users/users)
ACTIONS_BOT_ID = 41898282
SCHEDULE_MARKER_RE = re.compile(r"^<!-- recurring-schedule id=(\S+) -->\r?$", re.M)
DRIFT_MARKER_RE = re.compile(
    r"<!-- upstream-drift: ([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+) -->"
)
VENDORED_REPORT_PATH = "scripts/upstream-drift-vendored-report.sh"
VENDORED_ROW_RE = re.compile(
    r'\s*"([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)\|plugins/([A-Za-z0-9][A-Za-z0-9_.-]*)/[^|"]*\|[^|"]*(\|files-only)?"\s*'
)
VENDORED_ROW_ID_RE = re.compile(r'\s*"([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)\|')
MAIN_RED_TITLE = "Restore the failing required checks on main"
MAIN_RED_MARKER_RE = re.compile(
    r"<!-- automation-console key=incident:main-red fp=[0-9a-f]{16} -->"
)
PIN_PREFIX = "**Last audited upstream state:**"
PIN_MARKER_RE = re.compile(
    r"\*\*Last audited upstream state:\*\* `([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)@[0-9a-f]{40}`"
)
UPSTREAM_PAGE_RE = re.compile(r"docs/upstream/(?:[^/]+/)*[^/]+\.md")
COMPARE_FILES_CAP = 300
REFINE_MARKER = "<!-- intake-triage refinement -->"
SPLIT_CHILD_MARKER = "<!-- intake-triage size-split child -->"
SPLIT_PART_RE = re.compile(r"Part ([1-9][0-9]?) of ([1-9][0-9]?) of #")
SPLIT_SOURCE_RE = re.compile(
    r"<!-- size-split refinement=([1-9][0-9]{0,15}) updated_at=([0-9A-Za-z:.+-]{1,40}) -->"
)
JS_SPACE = "\t\n\v\f\r \xa0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000\ufeff"

LANES_APP_IDENTITY = "lanes-app"
OWN_AGENT_DEFAULT_IDENTITIES = (LANES_APP_IDENTITY,)
OWN_AGENT_SIZES = ("small", "medium")
SOURCE_PREFIX_RE = re.compile(r"source:", re.I | re.A)
SOURCE_LABEL_RE = re.compile(rf"source: [^{JS_SPACE},][^,]*", re.I | re.A)
MAX_SAFE_INTEGER = 2**53 - 1
OWN_AGENT_ISSUE_QUERY = (
    "query($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){"
    "issue(number:$n){body lastEditedAt author{...actor} editor{...actor} "
    "labels(first:100){totalCount nodes{name}}}}}"
    f"{ACTOR_FRAGMENT}"
)
BRIEFED_ISSUE_QUERY = (
    "query($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){"
    "issue(number:$n){title body author{...actor} "
    "labels(first:100){totalCount nodes{name}} "
    "comments(first:100){totalCount pageInfo{hasNextPage endCursor} "
    "nodes{databaseId createdAt updatedAt lastEditedAt body author{...actor} "
    "editor{...actor}}}}}}"
    f"{ACTOR_FRAGMENT}"
)
ADMISSION_RECORD_MARKER = "<!-- issue-admission-record -->"
VERDICT_MARKER = "<!-- intake-triage verdict -->"
VERDICT_HEADING = "### intake-triage / apply-verdict"
VERDICT_CLEAR = "The latest triage verdict holds nothing: "
VERDICT_CLEARED = "Cleared: the triage verdict holds nothing, and "
VERDICT_CLEAR_OUTCOMES = ("the issue is at `", "admission moved the issue to `")
JUDGED_RE = re.compile(
    r"<!-- intake-triage judged title_sha256:([0-9a-f]{64}) body_sha256:([0-9a-f]{64}) -->"
)
HEX64_RE = re.compile(r"[0-9a-f]{64}")
UNTRUSTED_PROVENANCE_LABEL = "provenance: untrusted"
BRIEF_HOLD_RE = re.compile(
    "(?:^|(?<=[\n\r\N{LINE SEPARATOR}\N{PARAGRAPH SEPARATOR}]))["
    + "".join(c for c in JS_SPACE if c not in "\r\n")
    + "]*hold:",
    re.IGNORECASE | re.ASCII,
)
SIZE_FIELD_KEY = "models.issue-dimensions.fields.size"
AGENT_READY_LABEL = "agent-ready"
PATCH_CAP_STOP_LINE = (
    "The work-resolve-issue lane stopped on this issue (`scan-refused-patch`):"
)
INTAKE_OUTCOME_RE = re.compile(
    rf"<!-- work-resolve-issue outcome=intake(?: [a-z]+=[^{JS_SPACE}]+)* -->"
)

__all__ = [
    "ACTIONS_BOT_ID",
    "ACTIONS_ISSUE_QUERY",
    "ACTOR_FRAGMENT",
    "ADMISSION_RECORD_MARKER",
    "ADMISSION_RULES_PATH",
    "AGENT_READY_LABEL",
    "ARTIFACT_ID_RE",
    "BODY_NOTE",
    "BRIEFED_ISSUE_QUERY",
    "BRIEF_HOLD_RE",
    "CALLER_ENV",
    "CAPPED_CLOSE_RE",
    "CHECKS_WORKFLOW",
    "CLOSE_REASONS",
    "CLOSE_VERIFY",
    "CLOSING_QUERY",
    "COMMENT_FIELDS",
    "COMMENT_PAGES",
    "COMMENT_PAGE_QUERY",
    "COMMITS_CAP",
    "COMPARE_FILES_CAP",
    "COUNT_MISSED",
    "COUNT_OVER",
    "DEADLINE_ENV",
    "DEADLINE_MARGIN_SECONDS",
    "DEADLINE_UNREADABLE",
    "DRAFT_STEP",
    "DRIFT_MARKER_RE",
    "EARLIER_FAIL",
    "EARLY_DELETION_LEAD",
    "EMPTY_ETAG_SEED_NAME",
    "EMPTY_ETAG_SUFFIX",
    "EMPTY_NAMED",
    "ETAG_RE",
    "FAIL",
    "FAILED_LISTING_SUFFIX",
    "FAIL_PREFIX_RE",
    "HEAD_REFS_ENV",
    "HEAD_REFS_VERSION",
    "HEAD_REF_DIGEST_HEX",
    "HEX64_RE",
    "INCREMENTAL_READS",
    "INCREMENTAL_WAITS",
    "INDEX_NAMES_CAP",
    "INDEX_PREFIX",
    "INDEX_READS_PREFIX",
    "INDEX_RUNS_CAP",
    "INELIGIBLE",
    "INTAKE_OUTCOME_RE",
    "INTENT_PULL_REQUEST",
    "ISSUE_FIELDS",
    "ISSUE_LISTS",
    "JS_SPACE",
    "JUDGED_RE",
    "LANES_APP_IDENTITY",
    "LANE_STOPPED_FEEDBACK",
    "LATE_PASS_PREFIX",
    "LEGACY_FAILS_ENV",
    "LEGACY_FAILS_FILE",
    "LEGACY_FAILS_VERSION",
    "LISTING_CARRY_MAX_AGE",
    "LISTING_ENV",
    "LISTING_MAX_AGE",
    "LISTING_MISS_PREFIX",
    "LISTING_OVERLAP",
    "LISTING_PAGES_CAP",
    "LISTING_PAGE_SECONDS",
    "LISTING_PAGE_SIZE",
    "LISTING_READS",
    "LISTING_TIMEOUT_FLOOR",
    "LISTING_TIMEOUT_SECONDS",
    "LISTING_TOP_UP_PAGES",
    "LISTING_WAITS",
    "MAIN_RED_MARKER_RE",
    "MAIN_RED_TITLE",
    "MAX_SAFE_INTEGER",
    "MISSING",
    "NAMED_ISSUES_MAX",
    "NAME_MAX",
    "NAME_RE",
    "NEAR_EXPIRY_CAP_CAUSE",
    "NEAR_EXPIRY_DEADLINE_CAUSE",
    "NEAR_EXPIRY_ID_READ_CAP",
    "NEAR_EXPIRY_PAGE_CAP",
    "NEEDS_HUMAN",
    "NETWORK_ERRORS",
    "NOTES_MAX",
    "NOT_CONVERGING",
    "NOT_MODIFIED_RE",
    "NO_INCREMENTAL_WAITS_ENV",
    "OVERCOUNT_FALLBACK_SUFFIX",
    "OWN_AGENT_DEFAULT_IDENTITIES",
    "OWN_AGENT_ISSUE_QUERY",
    "OWN_AGENT_SIZES",
    "PAGE_NOT_JSON",
    "PASSES",
    "PASS_RECORD_WAITS",
    "PATCH_CAP_STOP_LINE",
    "PIN_MARKER_RE",
    "PIN_PREFIX",
    "PULL_ENV",
    "QUEUE_READS",
    "RECURRING_SCHEDULE_PATH",
    "REFINE_MARKER",
    "REFS_MARK",
    "REFS_QUERY",
    "RELINK_QUERY",
    "REPEATED_FAIL",
    "SCHEDULE_MARKER_RE",
    "SIBLING_UNREADABLE",
    "SIZE_FIELD_KEY",
    "SOURCE_LABEL_RE",
    "SOURCE_PREFIX_RE",
    "SPEC_CHANGED",
    "SPLIT_CHILD_MARKER",
    "SPLIT_CHILD_QUERY",
    "SPLIT_PART_RE",
    "SPLIT_SOURCE_RE",
    "STANDING",
    "SUPERSEDE_PREFIX",
    "TOKEN_ENV",
    "TOO_OLD",
    "TOO_OLD_DAYS",
    "TRUSTED_ACTORS_PATH",
    "UNREADABLE",
    "UNTRUSTED_PROVENANCE_LABEL",
    "UNTRUSTED_SPEC",
    "UPSTREAM_PAGE_RE",
    "VENDORED_REPORT_PATH",
    "VENDORED_ROW_ID_RE",
    "VENDORED_ROW_RE",
    "VERDICT_CLEAR",
    "VERDICT_CLEARED",
    "VERDICT_CLEAR_OUTCOMES",
    "VERDICT_HEADING",
    "VERDICT_MARKER",
    "VERIFY_FINAL",
    "WORKFLOW_PATH",
    "_CountMissed",
    "_overcount_refusal",
    "_ve",
    "named_issues",
    "no_incremental_waits",
    "verdict_name",
]
