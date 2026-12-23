#!/usr/bin/env python3
"""Guarded merge-readiness check and gated merge for babysit PRs.

This is a narrow, self-validating privileged helper. It exists so the babysit
workflow can be granted exactly one capability -- "merge a PR that is provably,
100% ready" -- instead of broad merge or GraphQL CLI allow rules.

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
import json
import sys
from datetime import UTC, datetime

import babysit_check_inputs as check_inputs
import babysit_dependabot as dependabot
import babysit_gh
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
import babysit_merge_settle as _settle
import babysit_merge_stacks as _stacks
import babysit_merge_unattended as _unattended
import babysit_merge_writes as _writes
import babysit_postmerge as postmerge
import babysit_repo_config as repo_policy
import babysit_review_evidence as review_evidence
import babysit_run_cache as run_cache
import babysit_state
import babysit_util
import babysit_verify_evidence as verify_evidence
import babysit_whole_review as whole_review
import diff_risk

SHARE_BASE_READS = False
SHARED_RULES: dict[str, dict[str, object]] = {}

_EXTERNAL_MODULES = (
    UTC,
    check_inputs,
    datetime,
    dependabot,
    diff_risk,
    json,
    merge_policy,
    postmerge,
    repo_policy,
    review_evidence,
    run_cache,
    verify_evidence,
    whole_review,
)

_REEXPORT_MAP = (
    (
        babysit_gh,
        "GraphQLUnavailableError collect_lane_runs collect_main_review_counts "
        "collect_main_review_pending collect_main_reviews fetch_issue_comments "
        "fetch_paginated_api fetch_pull_request_commits "
        "fetch_pull_request_review_comments fetch_pull_request_reviews "
        "fetch_review_threads gh_capture gh_http_status gh_json gh_json_graphql "
        "lane_binding_checker resolve_author resolve_authors",
    ),
    (babysit_state, "write_state"),
    (babysit_util, "run_command"),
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
