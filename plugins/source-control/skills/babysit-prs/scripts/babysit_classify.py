#!/usr/bin/env python3
from __future__ import annotations

import re
from collections import Counter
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
    extra_bot_logins: frozenset[str] = field(default_factory=frozenset)
    approval_downgrade_logins: frozenset[str] = field(default_factory=frozenset)
    skip_downgrade_logins: frozenset[str] = field(default_factory=frozenset)
    automation_review_logins: frozenset[str] = field(
        default_factory=lambda: AUTOMATION_REVIEW_LOGINS
    )


DEFAULT_FEEDBACK_CONFIG = FeedbackConfig()


def normalize_login_set(logins: Any) -> frozenset[str]:
    return frozenset(
        str(login).casefold().removesuffix("[bot]")
        for login in (logins or [])
        if str(login).strip()
    )


def normalize_self_logins(logins: Any) -> frozenset[str]:
    return frozenset(
        str(login).casefold() for login in (logins or []) if str(login).strip()
    )


def is_self_login(login: Any, normalized_self: frozenset[str]) -> bool:
    return str(login or "").casefold() in normalized_self


def author_login(item: dict[str, Any]) -> str:
    author = item.get("author")
    if is_json_object(author):
        return str(author.get("login") or author.get("name") or "")
    return str(author or "")


def is_bot(
    login: object, typename: object, extra_bot_logins: Any = frozenset()
) -> bool:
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


def _bare_app_login(login: Any) -> str:
    return str(login).casefold().removeprefix("app/").removesuffix("[bot]")


def normalize_dependency_login_set(logins: Any) -> frozenset[str]:
    return frozenset(
        _bare_app_login(login) for login in (logins or []) if str(login).strip()
    )


def is_dependency_author(login: str, extra: Any = frozenset()) -> bool:
    normalized = _bare_app_login(login or "")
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
    redacted = NEGATED_SEVERITY_LIST_RE.sub("", text)
    redacted = NEGATED_BLOCKING_TERM_RE.sub("", redacted)
    return bool(BLOCKING_TEXT_RE.search(redacted))


@dataclass(frozen=True)
class AutomationReviewSummary:
    outcome: str
    code: str
    security: str
    errors: int
    warnings: int
    infos: int

    @property
    def blocks(self) -> bool:
        return (
            self.errors > 0
            or self.warnings > 0
            or self.outcome not in ("", "pass")
            or self.code == "fail"
            or self.security == "fail"
        )


def parse_automation_review(text: str) -> AutomationReviewSummary | None:
    match = AUTOMATION_REVIEW_HEADER_RE.search(text)
    if not match:
        return None
    fields = dict(_AUTOMATION_KV_RE.findall(match.group(1)))
    levels = Counter(
        finding.group(1).lower()
        for line in text.splitlines()
        if (finding := AUTOMATION_FINDING_RE.match(line))
    )
    return AutomationReviewSummary(
        outcome=fields.get("outcome", "").lower(),
        code=fields.get("code", "").lower(),
        security=fields.get("security", "").lower(),
        errors=levels["error"],
        warnings=levels["warning"],
        infos=levels["info"],
    )


def is_automation_review_author(
    author: Any,
    automation_review_logins: Any = AUTOMATION_REVIEW_LOGINS,
) -> bool:
    if not isinstance(author, str) or not author.strip():
        return False
    return _bare_app_login(author) in normalize_dependency_login_set(
        automation_review_logins
    )


def has_blocking_severity(
    text: str,
    *,
    author: str | None = None,
    automation_review_logins: Any = AUTOMATION_REVIEW_LOGINS,
) -> bool:
    if is_automation_review_author(author, automation_review_logins):
        parsed = parse_automation_review(text)
        if parsed is not None and parsed.blocks:
            return True
    return bool(BLOCKING_SEVERITY_RE.search(_redact_negated_severity(text)))


def approval_downgrade(
    text: str,
    *,
    author: str | None = None,
    automation_review_logins: Any = AUTOMATION_REVIEW_LOGINS,
) -> bool:
    if is_automation_review_author(author, automation_review_logins):
        parsed = parse_automation_review(text)
        if parsed is not None:
            if parsed.outcome != "pass" or parsed.blocks:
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
CLASSIFY_ROW_RE = re.compile(r"^[ \t]*(?=\|).*" + _CLASSIFY_CELL, re.IGNORECASE)


def thread_is_open(comment: dict[str, Any]) -> bool:
    return not (bool(comment.get("isResolved")) or bool(comment.get("isOutdated")))


THREAD_SURFACE = "thread"
PR_LEVEL_SURFACE = "pr_level"
UNKNOWN_SURFACE = "unknown"


def comment_surface(comment: dict[str, Any]) -> str:
    if "in_review_thread" in comment:
        return THREAD_SURFACE if comment["in_review_thread"] else PR_LEVEL_SURFACE
    comment_type = comment.get("type")
    if comment_type == "inline":
        return THREAD_SURFACE
    if comment_type in ("general", "review"):
        return PR_LEVEL_SURFACE
    return UNKNOWN_SURFACE


def severity_occurrences(text: str) -> int:
    return (
        len(SEVERITY_WORDS_RE.findall(text))
        + len(SEVERITY_BADGE_RE.findall(text))
        + len(SEVERITY_PLAIN_RE.findall(text))
    )


def _is_countable_automation_finding(line: str) -> bool:
    finding = AUTOMATION_FINDING_RE.match(line)
    return finding is not None and finding.group(1).lower() in ("error", "warning")


def finding_lines(text: str) -> int:
    is_auto_review = AUTOMATION_REVIEW_HEADER_RE.search(text) is not None
    return sum(
        1
        for line in text.splitlines()
        if severity_occurrences(NEGATED_SEVERITY_RE.sub("", line))
        or (is_auto_review and _is_countable_automation_finding(line))
    )


def count_findings(comments: list[dict[str, Any]], self_logins: frozenset[str]) -> int:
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
    return "\n".join(
        line for line in body.splitlines() if not CLASSIFY_ROW_RE.search(line)
    )


def count_classified(
    comments: list[dict[str, Any]], self_logins: frozenset[str]
) -> int:
    return sum(
        1
        for comment in comments
        if is_json_object(comment)
        and thread_is_open(comment)
        and is_self_login(str(comment.get("author") or ""), self_logins)
        for line in str(comment.get("body") or "").splitlines()
        if CLASSIFY_ROW_RE.search(line)
    )


def count_effective_classified(
    comments: list[dict[str, Any]], self_logins: frozenset[str]
) -> int:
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
