#!/usr/bin/env python3
"""Shared authorship / finding / approval classifier for the babysit engine.

Single source of truth extracted per issue #534. Every babysit surface that
must agree on "who authored this", "is this a live finding", and "is this an
approval" consumes these primitives instead of hand-rolling its own copy:
`babysit_feedback` (snapshot bot/human feedback bucketing), `babysit_delta` and
`babysit_merge` (self-login self-exemption), `babysit_resolve_thread` (opening
author typing), and `babysit-readiness-gate.sh` (finding decomposition counting,
via the `babysit_findings.py` entrypoint). Divergence among those surfaces was
the six-issue misclassification class this module exists to close.

Leaf module: it depends only on `babysit_util`, never on the surfaces that
import it, so the dependency graph stays acyclic.

Three concern areas:

* Authorship (self / bot / human): `is_bot`, `actor_kind`, `normalize_login_set`,
  self-login normalization/membership, and the dependency-manager author test.
* Finding (severity occurrence + lifetime-vs-open state): the blocking-text and
  structured-severity heuristics, and the finding/classification counting the
  readiness gate delegates here (`count_findings` discounts markers carried in a
  resolved or outdated thread, so a lifetime badge no longer inflates the count;
  `count_effective_classified` credits classifications per surface so a stale
  PR-level row cannot offset an open-thread finding).
* Approval verdict: the approval / non-approval / required-fix heuristics and the
  structural approval and review-skip downgrades.
"""

from __future__ import annotations

import re
from dataclasses import dataclass, field
from typing import Any

from babysit_util import is_json_object

BLOCKING_TEXT_RE = re.compile(
    r"\b(p0|p1|p2|high[- ]severity|not approving|changes requested|"
    + r"request(?:s|ing)? changes|"
    + r"required fix|must fix|blocking|regression|vulnerability)\b",
    re.I,
)
BOT_ERROR_RE = re.compile(
    r"(encountered an error|could not|unable to|failed to run)", re.I
)
NEGATED_SEVERITY_LIST_RE = re.compile(
    r"\b(?:no|zero|without)\s+(?:actionable\s+)?p[012]"
    + r"(?:\s*,?\s*(?:(?:and|or)\s+)?p[012])*\s+"
    + r"(?:issues?|findings?|defects?|problems?|regressions?|vulnerabilities?)\b",
    re.I,
)
NEGATED_SEVERITY_MARKER_RE = re.compile(
    r"(?i:\b(?:no|zero|without)\s+(?:actionable\s+)?)"
    + r"(?:CRITICAL|IMPORTANT)"
    + r"(?:(?i:\s*,?\s*(?:(?:and|or)\s+)?)(?:CRITICAL|IMPORTANT))*"
    + r"(?i:\s+(?:issues?|findings?|defects?|problems?|regressions?|"
    + r"vulnerabilities?))\b"
)
NEGATED_BLOCKING_TERM_RE = re.compile(
    r"\b(?:no|zero|without)\s+(?:actionable\s+)?(?:p[012]|high[- ]severity|"
    + r"blocking|regressions?|vulnerabilities?|required fixes?|changes requested)\b|"
    + r"\bnot\s+(?:an?\s+)?(?:blocking|regression|vulnerability)\b",
    re.I,
)
APPROVAL_VERDICT_RE = re.compile(
    r"\bapproved?\b|\blgtm\b|\bready (?:for|to) merge\b|"
    + r"\b(?:pr|change|changes|implementation|code) (?:is|are|looks?) sound\b|"
    + r"\bnone of (?:the|these|my) (?:observations|findings|issues|comments|"
    + r"suggestions) (?:is|are) blocking\b|"
    + r"\bno blocking (?:issues?|findings?|defects?|problems?|concerns?)\b|"
    + r"\bnothing blocking\b",
    re.I,
)
NON_APPROVAL_RE = re.compile(
    r"\b(?:not?|cannot|can't|won't|wouldn't|unable to|refus\w+|declin\w+|"
    + r"do(?:es)?n't|isn't|aren't)\s+(?:be\s+|yet\s+)?"
    + r"(?:approv\w+|ready|sound|mergeable)\b|\bnot ready\b",
    re.I,
)
REQUIRED_FIX_RE = re.compile(
    r"\b(?:p0|p1|required fix(?:es)?|must fix|fix required|changes requested|"
    + r"request(?:s|ing)? changes|regression|vulnerability|high[- ]severity)\b",
    re.I,
)
BLOCKING_SEVERITY_RE = re.compile(r"\b(?:CRITICAL|IMPORTANT)\b")
AUTOMATION_REVIEW_HEADER_RE = re.compile(
    r"<!--\s*automation-review-pull-request:v1\b([^>]*)-->"
)
_AUTOMATION_KV_RE = re.compile(r"\b([a-z_]+)=([^\s>]+)")
AUTOMATION_FINDING_RE = re.compile(
    r"^[ \t]*[-*][ \t]+\[(error|warning|info)\](?:[ \t]|$)", re.I
)
REVIEW_SKIP_RE = re.compile(
    r"\bbugbot\b[^\n.]{0,80}?\b(?:skipped|did(?:n't| not) run|"
    + r"could(?:n't| not) run|was not run|unable to run|usage limit)\b"
    + r"|\busage limit (?:reached|hit|exceeded)\b",
    re.I,
)
NOT_APPROVING_RE = re.compile(r"\bnot approving\b", re.I)

DEPENDENCY_MANAGER_LOGINS = frozenset(
    {
        "dependabot",
        "dependabot-preview",
        "renovate",
        "renovate-bot",
    }
)
AUTOMATION_REVIEW_LOGINS = frozenset({"melodic-automation-lanes"})


@dataclass(frozen=True)
class FeedbackConfig:
    """Caller-supplied identity configuration; opt-in sets ship empty and
    `automation_review_logins` defaults to the built-in producer login set.

    `extra_bot_logins` supplements structural bot detection for accounts whose
    metadata misreports them as users. A clean approval (explicit approval
    verdict, no CRITICAL/IMPORTANT or required-fix marker) is treated as
    non-blocking for every bot structurally. `approval_downgrade_logins` names
    the reviewer logins whose approval is surfaced as a material finding rather
    than ignored in the one case the structural downgrade reaches: a review body
    carrying blocking-looking prose that still parses as an approval verdict. It
    does not affect a review already in the APPROVED state or a plain clean
    approval whose body carries no blocking-looking prose -- both are ignored
    regardless, since neither reaches the downgrade branch.
    `skip_downgrade_logins` names the reviewer logins
    whose not-approving text may be downgraded to material when their review
    provably could not run. `automation_review_logins` names the trusted
    producer logins allowed to interpret `automation-review-pull-request:v1`
    markers in `has_blocking_severity` and `approval_downgrade`.
    """

    extra_bot_logins: frozenset[str] = field(default_factory=frozenset)
    approval_downgrade_logins: frozenset[str] = field(default_factory=frozenset)
    skip_downgrade_logins: frozenset[str] = field(default_factory=frozenset)
    automation_review_logins: frozenset[str] = field(
        default_factory=lambda: AUTOMATION_REVIEW_LOGINS
    )


DEFAULT_FEEDBACK_CONFIG = FeedbackConfig()


def normalize_login_set(logins: Any) -> frozenset[str]:
    """Normalize a login collection for comparison: casefold, strip `[bot]`."""
    return frozenset(
        str(login).casefold().removesuffix("[bot]")
        for login in (logins or [])
        if str(login).strip()
    )


def normalize_self_logins(logins: Any) -> frozenset[str]:
    """Casefold a self-login collection for membership tests.

    Unlike `normalize_login_set` this preserves any `[bot]` suffix: the self set
    is matched against a comment's raw author login (which carries the suffix for
    a bot posting identity), so stripping it here would make a personal login and
    a same-stem bot login collide. Empty tokens are dropped so an unset config
    yields an empty set and every self-gated behavior stays dormant.
    """
    return frozenset(
        str(login).casefold() for login in (logins or []) if str(login).strip()
    )


def is_self_login(login: Any, normalized_self: frozenset[str]) -> bool:
    """True when `login` is one of the configured self identities (casefolded)."""
    return str(login or "").casefold() in normalized_self


def author_login(item: dict[str, Any]) -> str:
    author = item.get("author")
    if is_json_object(author):
        return str(author.get("login") or author.get("name") or "")
    return str(author or "")


def is_bot(
    login: object, typename: object, extra_bot_logins: Any = frozenset()
) -> bool:
    """Bot iff GitHub's authoritative actor type says so, the login carries the
    structural `[bot]` suffix every GitHub App bot account uses, or the login is
    one the caller explicitly named a bot.

    Both structural signals come from the API and cannot go stale; the
    `extra_bot_logins` fallback ships empty, so an unconfigured caller relies on
    structure alone.
    """
    if typename == "Bot":
        return True
    if not isinstance(login, str):
        return False
    if login.endswith("[bot]"):
        return True
    return login.casefold().removesuffix("[bot]") in normalize_login_set(
        extra_bot_logins
    )


def actor_kind(
    item: dict[str, Any], config: FeedbackConfig = DEFAULT_FEEDBACK_CONFIG
) -> str:
    """Classify actors from authoritative type metadata, then exact fallbacks.

    An explicitly configured `extra_bot_logins` identity outranks a `User`
    typename: a bot account whose metadata misreports it as a user is the one
    case that field exists for, so the operator's declaration wins over the
    structural signal, matching `is_bot`, which already ignores any non-`Bot`
    typename. An unconfigured caller (the empty default) never reaches this
    override and classifies from structure alone.
    """
    author = item.get("author")
    login = author_login(item).casefold()
    if is_json_object(author):
        typename = str(author.get("__typename") or "")
        if typename == "Bot" or author.get("is_bot") is True:
            return "bot"
        if config.extra_bot_logins and is_bot(login, None, config.extra_bot_logins):
            return "bot"
        if (
            typename in {"Mannequin", "Organization", "User"}
            or author.get("is_bot") is False
        ):
            return "human"
    return "bot" if is_bot(login, None, config.extra_bot_logins) else "human"


def normalized_bot_login(item: dict[str, Any]) -> str:
    return author_login(item).casefold().removesuffix("[bot]")


def normalize_dependency_login_set(logins: Any) -> frozenset[str]:
    """Normalize dependency-manager logins the way `is_dependency_author` matches:
    casefold, strip a leading `app/` and a trailing `[bot]`.

    Distinct from `normalize_login_set`, which does not strip the `app/` prefix a
    GitHub App author carries -- the dependency test compares against that
    stripped form, so a configured `app/foo` and a raw `foo` must collapse.
    """
    return frozenset(
        str(login).casefold().removeprefix("app/").removesuffix("[bot]")
        for login in (logins or [])
        if str(login).strip()
    )


def is_dependency_author(login: str, extra: Any = frozenset()) -> bool:
    """Dependency-manager author test feeding the cross-tier hold-merge rule.

    Matches the built-in `DEPENDENCY_MANAGER_LOGINS` product bots plus any
    caller-supplied `extra` logins -- a non-dependabot/renovate dependency bot an
    operator runs, which should keep the same hold-merge protection. `extra` ships
    empty, so an unconfigured caller matches the built-in set alone. Both sides are
    normalized identically (casefold, strip `app/` prefix and `[bot]` suffix).
    """
    normalized = str(login or "").casefold().removeprefix("app/").removesuffix("[bot]")
    return normalized in DEPENDENCY_MANAGER_LOGINS or normalized in (
        normalize_dependency_login_set(extra)
    )


def body_text(item: dict[str, Any]) -> str:
    keys = ("body", "bodyText", "state", "comment", "message")
    values = (item.get(key) for key in keys)
    return "\n".join(value for value in values if isinstance(value, str))


def _redact_negated_severity(text: str) -> str:
    redacted = NEGATED_SEVERITY_LIST_RE.sub("", text)
    redacted = NEGATED_SEVERITY_MARKER_RE.sub("", redacted)
    return NEGATED_BLOCKING_TERM_RE.sub("", redacted)


def has_blocking_text(text: str) -> bool:
    """Apply blocking heuristics after redacting common negated findings."""
    redacted = NEGATED_SEVERITY_LIST_RE.sub("", text)
    redacted = NEGATED_BLOCKING_TERM_RE.sub("", redacted)
    return bool(BLOCKING_TEXT_RE.search(redacted))


@dataclass(frozen=True)
class AutomationReviewSummary:
    """Parsed metadata and finding counts from `automation-review-pull-request:v1`."""

    outcome: str
    code: str
    security: str
    errors: int
    warnings: int
    infos: int


def parse_automation_review(text: str) -> AutomationReviewSummary | None:
    """Parse an `automation-review-pull-request:v1` comment body, or return None."""
    match = AUTOMATION_REVIEW_HEADER_RE.search(text)
    if not match:
        return None
    fields = dict(_AUTOMATION_KV_RE.findall(match.group(1)))
    errors = warnings = infos = 0
    for line in text.splitlines():
        finding = AUTOMATION_FINDING_RE.match(line)
        if not finding:
            continue
        level = finding.group(1).lower()
        if level == "error":
            errors += 1
        elif level == "warning":
            warnings += 1
        elif level == "info":
            infos += 1
    return AutomationReviewSummary(
        outcome=fields.get("outcome", "").lower(),
        code=fields.get("code", "").lower(),
        security=fields.get("security", "").lower(),
        errors=errors,
        warnings=warnings,
        infos=infos,
    )


def is_automation_review_author(
    author: Any,
    automation_review_logins: Any = AUTOMATION_REVIEW_LOGINS,
) -> bool:
    """True when `author` matches a configured automation-review producer login."""
    if not isinstance(author, str) or not author.strip():
        return False
    normalized = author.casefold().removeprefix("app/").removesuffix("[bot]")
    return normalized in normalize_dependency_login_set(automation_review_logins)


def has_blocking_severity(
    text: str,
    *,
    author: str | None = None,
    automation_review_logins: Any = AUTOMATION_REVIEW_LOGINS,
) -> bool:
    """True when a CRITICAL/IMPORTANT severity marker survives negation redaction,
    or when an `automation-review-pull-request:v1` comment from a configured
    producer login reports `[error]`/`[warning]` findings or a non-pass outcome.

    A companion to `has_blocking_text` for the structured severity vocabulary
    the readiness gate counts as findings. A bot review that raises a genuine
    high-severity finding is blocking even when its prose contains none of
    `BLOCKING_TEXT_RE`'s imperative terms.
    """
    if is_automation_review_author(author, automation_review_logins):
        parsed = parse_automation_review(text)
        if parsed is not None and (
            parsed.errors > 0
            or parsed.warnings > 0
            or parsed.outcome not in ("", "pass")
            or parsed.code == "fail"
            or parsed.security == "fail"
        ):
            return True
    return bool(BLOCKING_SEVERITY_RE.search(_redact_negated_severity(text)))


def approval_downgrade(
    text: str,
    *,
    author: str | None = None,
    automation_review_logins: Any = AUTOMATION_REVIEW_LOGINS,
) -> bool:
    """True when a reviewer bot states an explicit approval verdict.

    Requires a clear approval/non-blocking conclusion, no negated approval
    language, and neither a required-fix term nor a CRITICAL/IMPORTANT severity
    marker surviving negation redaction. Anything ambiguous -- and any genuine
    high-severity finding carried in an approval-verdict body that reaches this
    check -- stays blocking. A review submitted in the formal APPROVED/DISMISSED
    state is routed to `ignored` upstream, before this predicate; whether that
    short-circuit should be severity-scanned first is tracked as a follow-up in
    issue #621.
    """
    if is_automation_review_author(author, automation_review_logins):
        parsed = parse_automation_review(text)
        if parsed is not None:
            if (
                parsed.outcome != "pass"
                or parsed.code == "fail"
                or parsed.security == "fail"
                or parsed.errors > 0
                or parsed.warnings > 0
            ):
                return False
            return not BLOCKING_SEVERITY_RE.search(_redact_negated_severity(text))
    if NON_APPROVAL_RE.search(text):
        return False
    if not APPROVAL_VERDICT_RE.search(text):
        return False
    redacted = _redact_negated_severity(text)
    if BLOCKING_SEVERITY_RE.search(redacted):
        return False
    return not REQUIRED_FIX_RE.search(redacted)


def skip_downgrade(text: str) -> bool:
    """True when a reviewer bot withholds approval only because its review
    could not run.

    A not-approving comment whose stated reason is a skipped review run (for
    example a usage limit) and which carries no findings of its own is a
    user-triage item, not a code blocker. Any residual blocking language --
    imperative blocking text or a surviving CRITICAL/IMPORTANT severity marker
    -- keeps it blocking.
    """
    if not REVIEW_SKIP_RE.search(text):
        return False
    remainder = NOT_APPROVING_RE.sub("", text)
    remainder = REVIEW_SKIP_RE.sub("", remainder)
    return not has_blocking_text(remainder) and not has_blocking_severity(remainder)


SEVERITY_WORDS_RE = re.compile(r"\b(?:CRITICAL|IMPORTANT|SUGGESTION)\b")
SEVERITY_BADGE_RE = re.compile(r"/badge/P[0-3]-")
SEVERITY_PLAIN_RE = re.compile(r"\[P[0-3]\]")
_SEVERITY_WORD = r"(?:CRITICAL|IMPORTANT|SUGGESTION)"
NEGATED_SEVERITY_RE = re.compile(
    r"\b(?i:no|zero|0|without)\s+"
    + _SEVERITY_WORD
    + r"(?:(?:\s*[,/]\s*|\s+(?i:or|and|nor)\s+)(?:(?i:no|zero|0)\s+)?"
    + _SEVERITY_WORD
    + r")*\b"
    + r"|\b"
    + _SEVERITY_WORD
    + r"\s*[:=]\s*0\b"
)
_CELL_DECORATION = r"[^A-Za-z0-9_|]*"
_CELL_ANNOTATION = r"(?:[ \t]*[^A-Za-z0-9_ \t|][^|]*)?[ \t]*"
_CLASSIFY_CELL = (
    r"\|"
    + _CELL_DECORATION
    + r"(?:VALID|INCORRECT|UNCERTAIN|INTENTIONAL)"
    + _CELL_ANNOTATION
    + r"(?:\||$)"
)
CLASSIFY_TOKEN_RE = re.compile(_CLASSIFY_CELL, re.IGNORECASE)
CLASSIFY_ROW_RE = re.compile(r"^[ \t]*(?=\|).*" + _CLASSIFY_CELL, re.IGNORECASE)
PIPE_ROW_RE = re.compile(r"^[ \t]*\|")


def thread_is_open(comment: dict[str, Any]) -> bool:
    """False when a comment is carried in a resolved or outdated review thread.

    This is the lifetime-vs-open discriminator behind #465: a severity marker in
    a thread GitHub reports `isResolved` or `isOutdated` is a lifetime artifact
    of an already-addressed round, not a currently-open finding, so it must not
    inflate the denominator. A comment with neither field set (issue-level or
    review-summary comments, which are not review threads, and the bash-compatible
    fixture shape) counts -- there is nothing to discount.
    """
    return not (bool(comment.get("isResolved")) or bool(comment.get("isOutdated")))


THREAD_SURFACE = "thread"
PR_LEVEL_SURFACE = "pr_level"
UNKNOWN_SURFACE = "unknown"


def comment_surface(comment: dict[str, Any]) -> str:
    """Classify the surface a comment lives on for per-surface credit (#642).

    Two signals identify the surface, in order of authority:

    * `in_review_thread` -- the explicit stamp the live entrypoint applies (true
      for a review-thread comment, false for a PR-level one). When present it
      decides, so a live PR-level comment is never re-inferred as a thread.
    * `type` -- the `fetch-all-pr-comments.sh` schema tag on the
      `--comments-json` reuse path: `inline` is a review thread, `general` /
      `review` are the two PR-level surfaces. Honoring it keeps that path
      surface-aware; without it an inline finding and a detached PR-level
      classification share a bucket and the row cross-credits the finding -- the
      #642 fail-open, on the reuse path.

    A comment bearing neither signal (the bash-degrade shape and legacy
    `{author, body}` fixtures) is `UNKNOWN_SURFACE`: isolated in its own bucket so
    its rows cannot offset -- and its findings cannot be offset by -- a known
    surface. That is the fail-closed direction for unknown provenance and it
    preserves the "no signal = PR-level lifetime" model `thread_is_open`
    documents; uniform unsignaled input collapses to one bucket, identical to a
    flat count.
    """
    if "in_review_thread" in comment:
        return THREAD_SURFACE if comment["in_review_thread"] else PR_LEVEL_SURFACE
    comment_type = comment.get("type")
    if comment_type == "inline":
        return THREAD_SURFACE
    if comment_type in ("general", "review"):
        return PR_LEVEL_SURFACE
    return UNKNOWN_SURFACE


def severity_occurrences(text: str) -> int:
    """Count source-finding severity markers in one body.

    Public because the finding vocabulary has exactly one home: the resolver's
    per-thread finding count (`babysit_resolve_thread.project_thread`) scans a
    GraphQL comment body with the same three patterns `finding_lines` uses for
    the REST-shaped snapshot, and a second copy of them is the divergence class
    this module exists to close. The resolver keeps per-marker counting because
    its multi-finding guard fails closed: an over-count there only refuses.
    """
    return (
        len(SEVERITY_WORDS_RE.findall(text))
        + len(SEVERITY_BADGE_RE.findall(text))
        + len(SEVERITY_PLAIN_RE.findall(text))
    )


def _is_countable_automation_finding(line: str) -> bool:
    finding = AUTOMATION_FINDING_RE.match(line)
    return finding is not None and finding.group(1).lower() in ("error", "warning")


def finding_lines(text: str) -> int:
    """Count the lines of one body that carry a live severity marker.

    One finding per line, not per marker: a line that names several severities
    (`[P1] CRITICAL: ...`) is one item, and a finding whose detail runs onto
    unmarked continuation lines is still one. Negated or zero-tally mentions
    (`No CRITICAL or IMPORTANT issues`, `0 SUGGESTION`, `CRITICAL: 0`) are
    removed before the scan, so a review summary counts only the severities it
    reports as present. On `automation-review-pull-request:v1` summaries,
    `[error]` and `[warning]` bullets count as findings while `[info]` bullets
    stay non-blocking advisories. A residual over-count (a summary line
    restating a tally, a continuation line repeating a severity word) is
    resolved by a classification row for that line, never by editing the
    reviewer's text.
    """
    is_auto_review = AUTOMATION_REVIEW_HEADER_RE.search(text) is not None
    return sum(
        1
        for line in text.splitlines()
        if severity_occurrences(NEGATED_SEVERITY_RE.sub("", line))
        or (is_auto_review and _is_countable_automation_finding(line))
    )


def count_findings(comments: list[dict[str, Any]], self_logins: frozenset[str]) -> int:
    """Count currently-open source findings across every comment body.

    Counts one finding per marked line (`finding_lines`) with two rules the
    readiness gate documents:

    * Self classification-table rows are excluded from the finding corpus so a
      reply row that repeats the source severity word does not mint a phantom
      finding. Non-table self content (a maintainer authoring a genuine source
      finding) still counts.
    * A marker carried in a resolved or outdated thread does not count
      (`thread_is_open`), the #465 lifetime-vs-open discount.
    """
    total = 0
    for comment in comments:
        if not is_json_object(comment) or not thread_is_open(comment):
            continue
        author = str(comment.get("author") or "")
        body = str(comment.get("body") or "")
        if is_self_login(author, self_logins):
            body = strip_classification_rows(body)
        total += finding_lines(body)
    return total


def strip_classification_rows(body: str) -> str:
    """Drop classification-table rows (a VALID/INCORRECT/UNCERTAIN/INTENTIONAL cell).

    Shared beyond `count_findings`: any severity scan over a SELF-authored
    body faces the same false-positive -- the mandated disposition table
    (`review-discipline.md`) restates the source finding's own severity marker
    as one of its columns, so scanning it raw would re-trip a severity guard
    on the worker's own echo of a finding it already classified. Stripping
    only the table rows (not the whole body) preserves the "non-table self
    content still counts" rule `count_findings` documents.
    """
    return "\n".join(
        line for line in body.splitlines() if not CLASSIFY_ROW_RE.search(line)
    )


def count_classified(
    comments: list[dict[str, Any]], self_logins: frozenset[str]
) -> int:
    """Count classification table rows across self comment bodies.

    A classification is a markdown `|`-prefixed line carrying a
    VALID/INCORRECT/UNCERTAIN/INTENTIONAL token, counted one per line so prose
    repetition never inflates the count. Only self authors' bodies contribute -- the
    classification reply is the self surface's mandated per-finding format.

    A classification carried in a resolved or outdated thread is a lifetime
    artifact of an already-addressed round (`thread_is_open`), mirroring
    `count_findings`'s discount -- otherwise a stale classification could keep
    inflating the denominator against a fresh, still-unclassified finding.
    """
    return sum(
        1
        for comment in comments
        if is_json_object(comment)
        and thread_is_open(comment)
        and is_self_login(str(comment.get("author") or ""), self_logins)
        for line in str(comment.get("body") or "").splitlines()
        if PIPE_ROW_RE.search(line) and CLASSIFY_TOKEN_RE.search(line)
    )


def count_effective_classified(
    comments: list[dict[str, Any]], self_logins: frozenset[str]
) -> int:
    """Classifications that effectively cover findings, credited per surface.

    The readiness gate blocks while findings outnumber their classifications. A
    raw global count lets a classification row on one surface offset a finding on
    another: a stale pipe-row in a PR-level (non-thread) comment -- which can
    never be thread-resolved -- would keep covering a finding raised fresh in an
    open review thread, a fail-open past a live unclassified finding (#642).

    Credit is therefore bucketed by surface (`comment_surface`: review-thread,
    PR-level, or isolated unknown) and capped within each bucket -- a
    classification can only offset a finding on its own surface. Resolved/outdated
    thread comments are already discounted by `thread_is_open` inside both
    counters, so they contribute to no bucket. On unsignaled input (every comment
    in one bucket, the bash-degrade shape) this collapses to
    `min(classified, findings)`, keeping the Python count convergent with the bash
    degrade's own cap.
    """
    buckets: dict[str, list[dict[str, Any]]] = {
        THREAD_SURFACE: [],
        PR_LEVEL_SURFACE: [],
        UNKNOWN_SURFACE: [],
    }
    for comment in comments:
        if is_json_object(comment):
            buckets[comment_surface(comment)].append(comment)
    return sum(_capped_credit(bucket, self_logins) for bucket in buckets.values())


def _capped_credit(comments: list[dict[str, Any]], self_logins: frozenset[str]) -> int:
    return min(
        count_classified(comments, self_logins),
        count_findings(comments, self_logins),
    )
