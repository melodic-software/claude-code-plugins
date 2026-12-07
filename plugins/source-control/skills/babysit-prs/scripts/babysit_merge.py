#!/usr/bin/env python3
"""Guarded merge-readiness check and gated merge for babysit PRs.

This is a narrow, self-validating privileged helper. It exists so the babysit
workflow can be granted exactly one capability -- "merge a PR that is provably,
100% ready" -- instead of a broad `gh pr merge` / `gh api graphql` allow rule.

Contract enforced here:
- Owner must be in `--allowed-owners` (empty/missing hard-refuses, exit 3).
- Default action is read-only; `--merge` acts only when every readiness gate
  passes (exit 0 ready/merged/enqueued/armed, 10 not ready/pending, 11 deadline,
  2 usage/runtime error, 3 owner out of scope).
- Merges use the repository's allowed method (squash preferred), never pass
  `--admin` or `bypass_rules`, pin the vetted head SHA, and verify async/queue
  outcomes through pending state under `--state-dir`.
- Supports `--stacked-prs`, `--review-bot-logins`/`--review-settle-minutes`,
  `--autopilot-merge-tier`, and `--unattended` (`--authority pr-merge` or
  `local-babysit`).
"""

from __future__ import annotations

import argparse
import functools
import json
import os
import re
import sys
import time
from collections.abc import Callable, Iterable, Mapping, Sequence
from dataclasses import dataclass, replace
from datetime import UTC, datetime, timedelta
from pathlib import Path
from typing import Any, cast
from urllib.parse import quote

import babysit_check_inputs as check_inputs
import babysit_checks
import babysit_classify
import babysit_dependabot as dependabot
import babysit_feedback
import babysit_gh
import babysit_lane_binding as lane_binding
import babysit_merge_async as _async
import babysit_merge_autopilot as _autopilot
import babysit_merge_cli as _cli
import babysit_merge_constants as _constants
import babysit_merge_enqueue as _enqueue
import babysit_merge_escalation_text as _escalation_text
import babysit_merge_escalations as _escalations
import babysit_merge_evaluate as _evaluate
import babysit_merge_evidence as _evidence
import babysit_merge_evidence_edits as _evidence_edits
import babysit_merge_infra as _infra
import babysit_merge_infra_lines as _infra_lines
import babysit_merge_pending as _pending
import babysit_merge_policy as merge_policy
import babysit_merge_primitives as _primitives
import babysit_merge_queue as _queue
import babysit_merge_reruns as _reruns
import babysit_merge_rules as _rules
import babysit_merge_settings as merge_settings
import babysit_merge_settle as _settle
import babysit_merge_stacks as _stacks
import babysit_merge_unattended as _unattended
import babysit_merge_writes as _writes
import babysit_postmerge as postmerge
import babysit_repo_config as repo_policy
import babysit_review_evidence as review_evidence
import babysit_review_trigger
import babysit_run_cache as run_cache
import babysit_state
import babysit_util
import babysit_verify_evidence as verify_evidence
import babysit_whole_review as whole_review
import diff_risk

SHARE_BASE_READS = False
SHARED_RULES: dict[str, dict[str, object]] = {}

_EXTERNAL_MODULES = (
    Any,
    Callable,
    Iterable,
    Mapping,
    Path,
    Sequence,
    UTC,
    argparse,
    cast,
    check_inputs,
    dataclass,
    datetime,
    dependabot,
    diff_risk,
    functools,
    json,
    lane_binding,
    merge_policy,
    merge_settings,
    os,
    postmerge,
    quote,
    re,
    replace,
    repo_policy,
    review_evidence,
    run_cache,
    sys,
    time,
    timedelta,
    verify_evidence,
    whole_review,
)

_REEXPORT_MAP = (
    (babysit_checks, "check_identity_key classify_checks"),
    (
        babysit_classify,
        "DEFAULT_FEEDBACK_CONFIG NON_APPROVAL_RE SEVERITY_BADGE_RE SEVERITY_PLAIN_RE "
        "FeedbackConfig actor_kind has_blocking_severity has_blocking_text is_bot "
        "is_dependency_author is_self_login normalize_login_set normalize_self_logins",
    ),
    (babysit_feedback, "latest_reviews_by_author"),
    (
        babysit_gh,
        "GraphQLUnavailableError candidate_reads collect_lane_runs "
        "collect_main_review_counts collect_main_review_pending collect_main_reviews "
        "compare_shows_behind fetch_base_compare fetch_issue_comments "
        "fetch_paginated_api fetch_pull_request_commits "
        "fetch_pull_request_review_comments fetch_pull_request_reviews "
        "fetch_review_threads gh_capture gh_http_status gh_json gh_json_graphql "
        "lane_binding_checker main_review_critical main_review_stop "
        "normalized_rest_author parse_repo_number pull_request_commits_once "
        "resolve_author resolve_authors view_pr_fields",
    ),
    (
        babysit_review_trigger,
        "ReviewTriggerConfig fetch_review_evidence has_current_head_review",
    ),
    (babysit_state, "resolve_state_dir state_lock write_state"),
    (
        babysit_util,
        "MIN_HEAD_SHA_PREFIX_LENGTH DeadlineReached configure_stdio deadline_after "
        "dig is_json_array is_json_object json_array json_object parse_allowed_owners "
        "parse_csv_set read_deadline run_command split_owner",
    ),
    (diff_risk, "LaneEvidence"),
)

_SLICES = (
    _constants,
    _primitives,
    _reruns,
    _rules,
    _autopilot,
    _settle,
    _stacks,
    _evaluate,
    _async,
    _queue,
    _pending,
    _evidence_edits,
    _evidence,
    _unattended,
    _escalation_text,
    _escalations,
    _infra_lines,
    _infra,
    _writes,
    _enqueue,
    _cli,
)

for _mod, _names in _REEXPORT_MAP:
    for _name in _names.split():
        globals()[_name] = getattr(_mod, _name)

for _slice in _SLICES:
    for _name in _slice.__all__:
        globals()[_name] = getattr(_slice, _name)


def _new_parser() -> argparse.ArgumentParser:
    return argparse.ArgumentParser(description=__doc__, allow_abbrev=False)


if __name__ == "__main__":
    sys.modules.setdefault("babysit_merge", sys.modules[__name__])
    raise SystemExit(_cli.main())
