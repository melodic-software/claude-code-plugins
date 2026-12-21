#!/usr/bin/env python3
"""Diff risk scorer for the unattended merge path.

`score(RiskInput) -> RiskResult` is a pure function: no I/O, no GitHub calls.
The caller reads the PR, the base-SHA config and the review-lane evidence, and
hands them in; this module only judges them. No work class is read. A LOW
score merges unattended, and so does a MED one whose every reason is a size,
reported review-finding or cost-finding reason (`holds`); every other reason
holds. So every doubtful input rates a holding reason: missing or
unrecognized data is a miss, never a pass, and it never raises: input it
cannot read at all rates HIGH as `high-path:**`. Inputs are plain built-in
types (str, int, bool, None, list, tuple) built from parsed JSON; subclasses
that override their own behavior are out of scope. A count outside
0..10**9 is malformed. Each reason code appears once.

The lane table is fixed here. The HIGH path floor is `FLOOR_CLASSES`, the paths
every consumer shares, plus the repository's `merge.diff-check.floor-paths`
rows (`floor_for`, `RiskInput.floor_rows`), which can add to it and never drop
or loosen a built-in row. The floor is narrow (owner decision Q-FLOOR (B)): the
code main runs to mint and scope lane tokens and judge triggers, code owners
and submodules, and it holds whatever the floor switch says. Its
`enforcement` entries (`Floor.review`) rate HIGH as `review-path:<glob>`
instead, which a clean security review bound to the head clears
(`security_review_clean`, owner decision Q26 option B), and so do the
`gate` entries in `RiskInput.author_reviewed` (owner direction 2026-10-27).
No other path rates HIGH for being trusted alone, and the two review lanes,
which are the gate, judge it, except the cost and trusted-actor holds below.
The configured
`merge.diff-check.denied-paths` are joined to the floor. Every glob matches
case-insensitively, because a lane host on a case-insensitive filesystem
treats `Codeowners` as `CODEOWNERS`.
With the floor switch on (`high_floor`), a
plugins/<plugin>/.claude-plugin/plugin.json or the top-level
.claude-plugin/marketplace.json is compared base against head instead, and a
change that installs or runs something new rates HIGH as
`manifest-review-required`: in plugin.json a differing `_EXECUTABLE_KEYS` value
or `experimental.monitors`, in marketplace.json a plugin entry added, removed
or renamed, a changed entry `source`, or a changed marketplace `name`. A
manifest removed, renamed or copied, or whose side cannot be read or parsed,
or repeats a key, holds; an added plugin.json is compared with `{}`. With
the switch off, that reason goes to `RiskResult.skipped` instead of holding.

A change that adds or widens an entry in the trusted-actor list
(`TRUSTED_ACTORS_PATH`) rates HIGH as `trust-gate:trusted-actors` in every
lane, whatever the floor switch and `floor_exempt` say, and waits for the
owner. Base and head text are compared: only removing entries passes; an
added or changed entry, any other key changed, a side that cannot be read or
parsed or repeats a key, and an added, removed, renamed or copied file hold.

A review finding holds only as a CRITICAL security finding
(`security-finding`): the security lane's `blocking_findings`. Every other open
finding, a code-review finding or an IMPORTANT or SUGGESTION security one, is
reported as a MED `findings:<lane>` reason that does not hold (owner decisions
Q25, Q33 and Q693). A real new charge holds through `cost-review-required`
and a trusted-actor widening through `trust-gate:trusted-actors`.

Cost is not a stop; only a real new charge is (docs/contracts/loop-lane/
README.md, "When work stops for the owner"). A change that could start one
(billed infrastructure or billed runner minutes) rates HIGH as
`cost-review-required` in every lane, floor or not and whatever `floor_exempt`
says: any `COST_PATHS` file (Pulumi, Terraform, Bicep, ARM templates) or file
under a `RiskInput.pulumi_dirs` directory, and every file when `pulumi_dirs` is
None (the base tree was not listed); a file renamed or copied into a workflow
or `pr-pipeline.yaml` path from outside one; a workflow or pipeline file with
no patch; and a `.github/workflows/` file whose patch, unless
`RiskInput.public` is True, adds a `runs-on:`, `windows`, `macos` or `cron`
line (a schedule runs billed minutes), a raised timeout (below) or an artifact
`retention-days` above every one it removes, or above
`DEFAULT_ARTIFACT_RETENTION_DAYS` when it removes none (storage past the free
quota); or that gains a runner value (head text against base text, and added
inline `runs-on:` lines) that is not `_FREE_RUNNER` on a public repository,
or any on another, counting the matrix values and input defaults and options
a `runs-on` expression names, and the `with:` values a call to a reusable
workflow adds for an input that names a runner or that the called workflow's
`runs-on` reads, by its head text or, for a local workflow the change leaves,
its base text (`RiskInput.called_texts`), and every value a call to a local
workflow with neither passes. Only `RiskInput.cost_decision`, an owner
decision the caller verified (`babysit_merge_policy.cost_decision`, which
requires a verbatim owner quote, and an owner-decisions row link when
`owner_decisions_record` is configured), clears
it.

Off a public repository, a raised timeout is a `timeout-minutes` or
`leg-timeout-minutes`: on a workflow whose head text (`contents`) names a model leg or could not be
read, one the patch adds above every one it removes once equal values cancel
or an added expression; and on one that names a model leg or a local `uses:
./` workflow or action, head text against base text at each key path (list
indices dropped), one raised, set to an expression, added above the highest
number already at its path (a `timeout-minutes` path with none above
`DEFAULT_TIMEOUT_MINUTES`; a `leg-timeout-minutes` set where none was is a
cap, not a raise), or removed from a job or step the head keeps.

A workflow patch that gains a `_SECRET_REF` (or a bare `secrets` inside a
`${{ }}` expression or an `if:` value, outside a string) rates HIGH as `secret-exposure-review`, and one that
gains a `_MODEL_ACTIONS` step or a `_MODEL_PACKAGE` run, in a workflow or a
composite action's `action.yml`, rates HIGH as `agent-surface-review`, each
counted against the lines it removes, an expression split across lines read
whole, so a move or repin is not new (a patch's secrets references are read
hunk by hunk, context lines included, so an expression left open at a hunk's
end is not read on into a later hunk); so does a composite action file with
no patch, unless it is deleted, re-moded, or renamed from another composite
action, with no line added. The secrets
reference is also read from the head text against the base text, so a
workflow with no patch is not skipped. A workflow whose token gains a write
scope rates HIGH as `permission-widening-review`: its base and head text are
parsed and each job's write scopes compared (a job under a new id pairs with
one base job gone from the head whose body, its display `name` and
`permissions` aside, is the same, so a rename gains only a scope the old id
lacked; a job left with no
`permissions:` of its own or at the top level runs on the repository default
and counts as a gain; an added file compares against none; unread text, a
repeated key or an alias holds), with net-added `write` lines as a raw-text
backstop. Where PyYAML is not installed the text alone decides: a `write`
grant the head adds, a `permissions:` key it drops, or an added file with
jobs and no `permissions:` key. One that gains a `PRIVILEGED_TRIGGERS` trigger (`pull_request_target`, `workflow_run`, or one
on text an outsider writes: issues, comments, reviews, discussions, `repository_dispatch`)
rates HIGH as `privileged-trigger-review`, read the same two ways. They widen
what a credential, an agent or a write token can reach, so all four are a
person's (`PERSON_CODES`) and no cost decision clears them.

Cost means only what can bill. Model usage under a subscription or prepaid
credit does not, so a model or turn flag reports nothing; nor do hosted
minutes or artifact storage on a public repository, so a schedule, a raised
timeout or a raised `retention-days` there reports nothing. A
`pr-pipeline.yaml` change with any added or removed line off
`_SAFE_PIPELINE_LINE`, unless it only edits trailing comments, is the MED
`cost-finding`, reported and never held.

A file the files API sends no patch for rates MED as `no-patch:<path>`, which
does not hold, when it is an image, font or PDF (`MEDIA_SUFFIXES`), when its
blob ids show no unread content, or when `ChangedFile.diff_read` is True: the
caller counted its changed lines as text in `git diff <base>...<head>`, the
diff both review lanes read with `--text`, so a review read the change. Any
other rates HIGH as `unreviewed-patch:<path>`, for a person. A path listed
twice holds when either entry does.

Paths are normalized before matching (`\\` to `/`, empty and `.` segments
dropped). A path is safe only when every `/`-separated segment is non-empty,
uses only `[A-Za-z0-9._-]` and does not end in `.` (Windows strips it); every
tracked path in this repository passes. Any other path rates HIGH as
`high-path:**`, because it could alias any path: `..`, `:` (an NTFS stream),
`~1` (an 8.3 short name), whitespace, control or non-ASCII characters. So does
a rename or copy with no previous path, a modification, change, rename or copy with no
previous mode, and a file whose git mode is missing,
unknown, a symlink or submodule, or changes type. A configured glob outside the
same set (plus `*` and whole `**` segments), read exactly as written, makes the
configured HIGH set unreadable, and then only the floor is matched.
Malformed values have no code of their own in the contract, so each maps to the
nearest existing code: per-file data and the listing to `files-incomplete`, an
unreadable line limit to `lines-over`, and an unreadable configured HIGH set or
file mode to `high-path:**`.
"""

from __future__ import annotations

import enum
import json
import math
import re
from collections import Counter
from collections.abc import Callable, Iterable, Mapping
from dataclasses import dataclass
from dataclasses import field as _field
from functools import lru_cache
from typing import Any

import babysit_merge_settings as merge_settings


class Risk(enum.IntEnum):
    """Ordered, so the score is the max() of the reasons' severities."""

    LOW = 0
    MED = 1
    HIGH = 2


@dataclass(frozen=True)
class ChangedFile:
    path: str
    previous_path: str | None
    status: str
    additions: int
    deletions: int
    has_patch: bool
    mode: str
    previous_mode: str | None = None
    patch: str | None = None
    contents: tuple[str | None, str | None] | None = None
    contents_error: str | None = None
    blob: str | None = None
    previous_blob: str | None = None
    diff_read: bool = False


@dataclass(frozen=True)
class LaneEvidence:
    lane: str
    bound: bool
    unbound_reason: str | None
    open_findings: int | None
    whole_review_clears: bool = False
    blocking_findings: int | None = None


FloorRows = tuple[tuple[str, str, bool], ...]


@dataclass(frozen=True)
class RiskInput:
    files: tuple[ChangedFile, ...]
    files_complete: bool
    max_changed_lines: int | None
    high_paths: tuple[str, ...]
    lanes: tuple[LaneEvidence, ...]
    high_floor: bool = True
    path_holds: bool = True
    max_changed_files: int | None = 8
    lines_optional: bool = False
    public: bool | None = None
    cost_decision: str | None = None
    pulumi_dirs: tuple[str, ...] | None = ()
    floor_exempt: frozenset[str] = frozenset()
    author_reviewed: frozenset[str] = frozenset()
    files_capped: bool = False
    base_sha: str | None = None
    floor_rows: FloorRows = ()
    called_texts: tuple[tuple[str, str | None], ...] = ()


@dataclass(frozen=True)
class Reason:
    code: str
    severity: Risk
    detail: str


@dataclass(frozen=True)
class RiskResult:
    score: Risk
    reasons: tuple[Reason, ...]
    skipped: tuple[Reason, ...] = ()


FLOOR_CLASSES: tuple[tuple[str, str], ...] = (
    ("**/CODEOWNERS", "trust"),
    ("docs/conventions/pr-pipeline.yaml", "trust"),
    ("**/.gitmodules", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/diff_risk.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_check_inputs.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_checks.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_classify.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_dependabot.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_feedback.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_gh.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_gh_budget.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_gh_lanes.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_gh_main_reviews.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_gh_pr_meta.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_gh_pr_view.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_gh_pulls.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_gh_rate_guard.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_gh_rate_stops.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_gh_reviews.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_gh_seam.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_gh_transport.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_lane_binding.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_async.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_autopilot.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_cli.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_cli_exec.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_cli_parser.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_constants.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_enqueue.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_escalation_text.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_escalations.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_evaluate.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_evaluate_checks.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_evidence.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_evidence_edits.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_holds_cli.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_infra.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_infra_lines.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_pending.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_adoption.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_assess.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_assess_steps.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_carry.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_config.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_config_read.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_controls.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_cost.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_demotion.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_dependabot.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_dependabot_files.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_diff.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_eligibility.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_files.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_gh.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_green_main.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_history.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_issue_status.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_lane.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_lift.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_lifters.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_models.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_notices.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_queue.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_room.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_shared.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_standards.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_types.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_vouch.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_yaml.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_primitives.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_queue.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_reruns.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_rules.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_settings.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_settle.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_stacks.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_unattended.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_merge_writes.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_postmerge.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_postmerge_check.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_postmerge_cli.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_postmerge_cli_modes.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_postmerge_constants.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_postmerge_context.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_postmerge_ctx_checks.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_postmerge_ctx_core.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_postmerge_ctx_quarantine.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_postmerge_ctx_runs.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_postmerge_gate.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_postmerge_gh.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_postmerge_issues.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_postmerge_judge.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_postmerge_models.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_postmerge_pins.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_postmerge_queue.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_postmerge_remediate.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_postmerge_runs.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_postmerge_shared.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_postmerge_suites.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_repo_config.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_review_evidence.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_review_trigger.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_risk_gate.py", "trust"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_run_cache.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_state.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_tracker_binding.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_util.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence_capped_close.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence_capped_plan.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence_capped_text.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence_cli.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence_constants.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence_exemption.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence_incremental.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence_index.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence_judge.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence_lane.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence_legacy_build.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence_listing.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence_models.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence_pacer.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence_pass_check.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence_reader.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence_reader_core.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence_records.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence_siblings.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence_spec_read.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence_spec_trust.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence_split_child.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence_supersede.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence_trust_admission.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence_trust_rules.py", "enforcement"),
    ("plugins/source-control/skills/babysit-prs/scripts/babysit_whole_review.py", "enforcement"),
    ("**/.claude/**", "gate"),
    ("docs/conventions/source-control.yaml", "gate"),
    ("**/.claude-lane/**", "gate"),
    ("**/.mcp.json", "gate"),
    ("**/CLAUDE.md", "gate"),
    ("**/CLAUDE.local.md", "gate"),
    ("**/AGENTS.md", "gate"),
    ("REVIEW.md", "gate"),
)  # fmt: skip
PERSON_CLASSES = frozenset({"trust", "gate"})

_NOT_JOB_TOKEN = r"(?!\s*\.\s*github_token\b)(?!\s*\[\s*['\"]github_token['\"]\s*\])"  # noqa: S105 -- regex pattern, not a secret
_EXPRESSION_SECRET = r"\$\{\{(?:[^}]|\}(?!\}))*?(?<![\w.'\"-])secrets(?![\w-])"  # noqa: S105 -- regex pattern, not a secret
_NON_JOB_SECRET = re.compile(
    r"\bsecrets\s*(?:\.\s*(?!github_token\b)(?:[A-Za-z0-9_]+|\*)"
    r"|\[(?!\s*['\"]github_token['\"]\s*\])[^\]]*\])"
    r"|\bsecrets\b(?=\s*\))|\bsecrets['\"]?\s*:\s*['\"]?inherit\b"
    rf"|{_EXPRESSION_SECRET}{_NOT_JOB_TOKEN}",
    re.IGNORECASE,
)
_MINTED_CREDENTIAL = re.compile(
    r"\buses\s*:\s*['\"]?[^\s'\"]*request-lane-token|\bid-token['\"]?\s*:\s*['\"]?write\b"
    r"|\bwrite-all\b",
    re.IGNORECASE,
)
_DISPATCH_SCOPE = re.compile(
    r"(?<![\w-])['\"]?actions['\"]?\s*:\s*['\"]?write\b", re.IGNORECASE
)
_NAMED_GATE_WORKFLOW = re.compile(r"pr-review-[a-z0-9-]+|pr-require-checks")


def gated_workflow(stem: str, text: str) -> bool:
    """Whether a top-level workflow is a `gate` floor path (owner decision Q11
    (A)): a review workflow (`pr-review-*`), ci-status (`pr-require-checks`),
    or one whose comment-stripped text reaches a credential beyond its job's
    GITHUB_TOKEN (a secret other than GITHUB_TOKEN, a lane token, an OIDC
    token) or grants `actions: write`, which dispatches those."""
    if _NAMED_GATE_WORKFLOW.fullmatch(stem):
        return True
    code = "\n".join(_code_lines(text.split("\n")))
    return bool(
        _NON_JOB_SECRET.search(code)
        or _MINTED_CREDENTIAL.search(code)
        or _DISPATCH_SCOPE.search(code)
    )


AUTHOR_REVIEW_CLASSES = frozenset({"gate"})
FLOOR_ROW_CLASSES = frozenset({"trust", "gate", "enforcement"})
_NO_AUTHOR_LIFT = frozenset(
    {
        "**/.claude/**",
        "**/.claude-lane/**",
        "docs/conventions/source-control.yaml",
        "**/.mcp.json",
        "**/CLAUDE.md",
        "**/CLAUDE.local.md",
        "**/AGENTS.md",
        "REVIEW.md",
    }
)


class FloorRowError(ValueError):
    """A `merge.diff-check.floor-paths` entry the floor cannot use."""


def floor_rows(records: Mapping[str, str]) -> FloorRows:
    """The rows in the flattened `floor-paths` records, keyed `<index>.<field>`.
    Each row is a mapping of `glob`, `class` and, on a `gate` row, `author-lift`.
    Raises `FloorRowError` on anything else, the plain-string form the key once
    took included: `author-lift` defaults to true, so a misspelled field read
    as absent would grant the lift."""
    rows: dict[int, dict[str, str]] = {}
    for key, value in records.items():
        index, dot, field = key.partition(".")
        if not dot or not index.isdecimal():
            raise FloorRowError(f"floor-paths entry {key!r} is not a mapping row")
        rows.setdefault(int(index), {})[field] = value
    if sorted(rows) != list(range(len(rows))):
        raise FloorRowError("floor-paths has an empty row")
    parsed = []
    for index in range(len(rows)):
        row = rows[index]
        unknown = set(row) - {"glob", "class", "author-lift"}
        if unknown:
            raise FloorRowError(f"floor-paths row {index}: unknown {sorted(unknown)}")
        glob, kind = row.get("glob"), row.get("class")
        if not glob:
            raise FloorRowError(f"floor-paths row {index}: no glob")
        if kind not in FLOOR_ROW_CLASSES:
            raise FloorRowError(f"floor-paths row {index}: class {kind!r}")
        lift = row.get("author-lift")
        if lift is not None and kind not in AUTHOR_REVIEW_CLASSES:
            raise FloorRowError(f"floor-paths row {index}: author-lift on a {kind} row")
        if lift not in (None, "true", "false"):
            raise FloorRowError(f"floor-paths row {index}: author-lift {lift!r}")
        parsed.append((glob, kind, lift != "false"))
    return tuple(parsed)


@dataclass(frozen=True)
class Floor:
    """The effective floor: each glob with its class, and who clears what."""

    classes: tuple[tuple[str, str], ...]
    high: tuple[str, ...]
    review: tuple[str, ...]
    author_review: tuple[str, ...]
    all: tuple[str, ...]


def _unique(items: Iterable[Any]) -> tuple[Any, ...]:
    return tuple(dict.fromkeys(items))


@lru_cache(maxsize=32)
def floor_for(rows: FloorRows = ()) -> Floor:
    """`FLOOR_CLASSES` joined to the repository's rows. The strictest row of a
    glob wins, so a row can add to the floor and never loosen it: a glob any
    row calls `trust` or refuses the lift never takes it."""
    joined = (*((g, c, True) for g, c in FLOOR_CLASSES), *rows)
    classes = _unique((g, c) for g, c, _ in joined)
    no_lift = {
        *_NO_AUTHOR_LIFT,
        *(g for g, c, lift in joined if c == "trust" or not lift),
    }
    return Floor(
        classes=classes,
        high=_unique(g for g, c in classes if c in PERSON_CLASSES),
        review=_unique(g for g, c in classes if c == "enforcement"),
        author_review=_unique(
            g
            for g, c in classes
            if c in AUTHOR_REVIEW_CLASSES
            and g not in no_lift
            and not g.startswith(".github/workflows/")
        ),
        all=_unique(g for g, _ in classes),
    )


REVIEW_PATH_PREFIX = "review-path:"

_EXECUTABLE_KEYS = ("hooks", "mcpServers", "lspServers", "monitors")

LANES: dict[str, tuple[str, Risk]] = {
    "claude-review": ("findings:claude-review", Risk.MED),
    "claude-security-review": ("security-finding", Risk.HIGH),
}
_HOLDING_LANE = "claude-security-review"
RERUN_NOT_ALLOWED = "rerun-not-allowed"
RERUN_NOT_ALLOWED_FIX = (
    "the merge gate's whole-review request clears this with a new run at the same"
    " head, retried on a later sweep when a limit skips it, and at the per-PR cap of"
    " two requests or once this head's request has run, a new head clears it: `gh pr update-branch <n>` when the branch is behind"
    " its base, else a new commit, never a hand re-run of the lane run"
)
REPORTED_SECURITY_CODE = "findings:claude-security-review"

TRUST_GATE_PREFIX = "trust-gate:"
TRUST_GATE_CODE = f"{TRUST_GATE_PREFIX}trusted-actors"
TRUSTED_ACTORS_PATH = ".github/standards/trusted-actors/trusted-actors.json"

STATUSES = frozenset(
    {"added", "removed", "modified", "renamed", "copied", "changed", "unchanged"}
)

UNSAFE_PATH_CODE = "high-path:**"

_SAFE_SEGMENT = re.compile(r"[A-Za-z0-9._-]+")
_SAFE_GLOB_SEGMENT = re.compile(r"[A-Za-z0-9._*-]+")

_ABSENT_MODE = "000000"
_TWO_SIDED = frozenset({"modified", "changed", "renamed", "copied"})
_MODE_TYPES = {
    "100644": "regular",
    "100755": "regular",
    "120000": "symlink",
    "160000": "submodule",
}


MAX_COUNT = 10**9


def _is_count(value: Any) -> bool:
    return (
        isinstance(value, int)
        and not isinstance(value, bool)
        and 0 <= value <= MAX_COUNT
    )


def _show(value: Any) -> str:
    """repr() for a detail string; a value repr() rejects (an int past Python's
    digit limit, say) is named by type, never formatted."""
    if (
        isinstance(value, int)
        and not isinstance(value, bool)
        and not -MAX_COUNT <= value <= MAX_COUNT
    ):
        return "<int out of range>"
    try:
        return repr(value)
    except Exception:
        return f"<unprintable {type(value).__name__}>"


def _sequence(value: Any) -> tuple[Any, ...] | None:
    return tuple(value) if isinstance(value, (tuple, list)) else None


def normalize_path(path: Any) -> tuple[str, bool]:
    """Return (normalized path, safe). Unsafe means it could hide a floor path."""
    if not isinstance(path, str):
        return "", False
    safe = all(
        _SAFE_SEGMENT.fullmatch(segment) and not segment.endswith(".")
        for segment in path.split("/")
    )
    segments = [s for s in path.replace("\\", "/").split("/") if s not in ("", ".")]
    return "/".join(segments), safe


def _safe_glob(pattern: str) -> bool:
    if pattern.endswith("/"):
        pattern = pattern[:-1]
    return pattern != "**" and all(
        _SAFE_GLOB_SEGMENT.fullmatch(segment)
        and not segment.endswith(".")
        and ("**" not in segment or segment == "**")
        for segment in pattern.split("/")
    )


def _segment_match(pattern: str, name: str) -> bool:
    p = n = 0
    star, mark = -1, 0
    while n < len(name):
        if p < len(pattern) and pattern[p] == "*":
            star, mark, p = p, n, p + 1
        elif p < len(pattern) and pattern[p] == name[n]:
            p, n = p + 1, n + 1
        elif star >= 0:
            mark += 1
            p, n = star + 1, mark
        else:
            return False
    return all(char == "*" for char in pattern[p:])


def glob_match(pattern: str, path: str) -> bool:
    """Match a path glob: `**` spans any number of segments, `*` stays within
    one. A pattern also covers everything under it, so `plugins/foo` and
    `plugins/foo/` both match `plugins/foo/x.md`, and `X/**` matches `X` itself.
    Matching is case-folded, by an iterative table over (glob segment, path
    segment), so its cost is O(glob segments x path segments) for any glob."""
    folded = pattern.casefold()
    if folded.endswith("/"):
        folded += "**"
    globs: list[str] = []
    for segment in folded.split("/"):
        if segment != "**":
            segment = re.sub(r"\*+", "*", segment)
        if not (segment == "**" and globs and globs[-1] == "**"):
            globs.append(segment)
    names = path.casefold().split("/")
    below = [True] * (len(names) + 1)
    for glob in reversed(globs):
        row = [False] * (len(names) + 1)
        if glob == "**":
            row[len(names)] = below[len(names)]
            for j in range(len(names) - 1, -1, -1):
                row[j] = below[j] or row[j + 1]
        else:
            for j in range(len(names)):
                row[j] = below[j + 1] and _segment_match(glob, names[j])
        below = row
    return below[0]


@dataclass(frozen=True)
class _File:
    """A changed file after validation: normalized paths plus its problems."""

    path: str
    paths: tuple[str, ...]
    unsafe: tuple[str, ...]
    status: Any
    lines: int
    has_patch: bool | None
    problems: tuple[str, ...]


def _check_file(changed: Any) -> _File:
    raw_path = getattr(changed, "path", None)
    previous = getattr(changed, "previous_path", None)
    raws = [raw_path] if previous is None else [raw_path, previous]
    paths, unsafe = [], []
    for raw in raws:
        normalized, safe = normalize_path(raw)
        paths.append(normalized)
        if not safe:
            unsafe.append(_show(raw))
    raw_status = getattr(changed, "status", None)
    status = raw_status if isinstance(raw_status, str) else None
    if status in ("renamed", "copied") and previous is None:
        unsafe.append(f"{_show(raw_path)} {status} with no previous path")
    unsafe.extend(_mode_problems(changed, raw_path, status))
    problems = []
    if status not in STATUSES:
        problems.append(f"status {_show(raw_status)}")
    lines = 0
    for field in ("additions", "deletions"):
        value = getattr(changed, field, None)
        if _is_count(value):
            lines += value
        else:
            problems.append(f"{field} {_show(value)}")
    has_patch = getattr(changed, "has_patch", None)
    if not isinstance(has_patch, bool):
        problems.append(f"has_patch {_show(has_patch)}")
        has_patch = None
    if not isinstance(raw_path, str):
        problems.append(f"path {_show(raw_path)}")
    return _File(
        path=paths[0],
        paths=tuple(paths),
        unsafe=tuple(unsafe),
        status=status,
        lines=lines,
        has_patch=has_patch,
        problems=tuple(problems),
    )


def _mode_problems(changed: Any, raw_path: Any, status: str | None) -> list[str]:
    mode = getattr(changed, "mode", None)
    previous = getattr(changed, "previous_mode", None)
    kind = _MODE_TYPES.get(mode) if isinstance(mode, str) else None
    found = []
    if kind != "regular":
        found.append(f"{_show(raw_path)} mode {_show(mode)} ({kind or 'unknown'})")
    if previous == _ABSENT_MODE:
        if status != "added":
            found.append(f"{_show(raw_path)} {status} with an absent previous mode")
    elif previous is None:
        if status in _TWO_SIDED:
            found.append(f"{_show(raw_path)} {status} with no previous mode")
    else:
        before = _MODE_TYPES.get(previous) if isinstance(previous, str) else None
        if before is None:
            found.append(f"{_show(raw_path)} malformed previous mode {_show(previous)}")
        elif before != kind:
            found.append(
                f"{_show(raw_path)} mode {_show(previous)} -> {_show(mode)}"
                " changes type"
            )
    return found


def _readable_globs(value: Any, unsafe: list[str]) -> tuple[str, ...]:
    globs = _sequence(value)
    if globs is None or not all(isinstance(p, str) and _safe_glob(p) for p in globs):
        unsafe.append(f"configured HIGH set unreadable: {_show(value)}")
        return ()
    return globs


_MANIFEST_CODE = "manifest-review-required"


def is_manifest_path(path: str) -> bool:
    """plugins/<plugin>/.claude-plugin/plugin.json or the top-level
    .claude-plugin/marketplace.json, matched case-sensitively."""
    parts = path.split("/")
    return parts == [".claude-plugin", "marketplace.json"] or (
        len(parts) == 4
        and parts[0] == "plugins"
        and parts[2:] == [".claude-plugin", "plugin.json"]
    )


def _no_duplicates(pairs: list[tuple[str, Any]]) -> dict[str, Any]:
    keys = [k for k, _ in pairs]
    if len(set(keys)) != len(keys):
        raise ValueError("duplicate key")
    return dict(pairs)


def _manifest(text: Any) -> dict[str, Any] | None:
    if not isinstance(text, str):
        return None
    try:
        data = json.loads(text, object_pairs_hook=_no_duplicates)
    except (ValueError, RecursionError):
        return None
    return data if isinstance(data, dict) else None


def _pair(contents: Any) -> tuple[Any, Any] | None:
    return contents if isinstance(contents, tuple) and len(contents) == 2 else None


def _read_pair(raw: Any) -> tuple[Any, Any] | None:
    if getattr(raw, "contents_error", None) is not None:
        return None
    return _pair(getattr(raw, "contents", None))


def _canonical(data: Any, key: str) -> str | None:
    if not isinstance(data, dict) or key not in data:
        return None
    return json.dumps(data[key], sort_keys=True)


def _plugin_changes(base: dict[str, Any], head: dict[str, Any]) -> list[str]:
    found = [k for k in _EXECUTABLE_KEYS if _canonical(base, k) != _canonical(head, k)]
    before, after = base.get("experimental"), head.get("experimental")
    if _canonical(before, "monitors") != _canonical(after, "monitors"):
        found.append("experimental.monitors")
    return found


def _entries(data: dict[str, Any]) -> dict[str, Any] | None:
    plugins = data.get("plugins", [])
    if not isinstance(plugins, list):
        return None
    named = {
        e["name"]: e
        for e in plugins
        if isinstance(e, dict) and isinstance(e.get("name"), str)
    }
    return named if len(named) == len(plugins) else None


def _marketplace_changes(base: dict[str, Any], head: dict[str, Any]) -> list[str]:
    found = ["name"] if _canonical(base, "name") != _canonical(head, "name") else []
    old, new = _entries(base), _entries(head)
    if old is None or new is None:
        return [*found, "plugins is not a list of uniquely named entries"]
    for name in sorted(set(old) | set(new)):
        if name not in new:
            found.append(f"plugins[{name}] removed")
        elif name not in old:
            found.append(f"plugins[{name}] added")
        elif _canonical(old[name], "source") != _canonical(new[name], "source"):
            found.append(f"plugins[{name}].source")
    return found


def _manifest_changes(f: _File, raw: Any) -> list[str]:
    if f.status not in ("modified", "added") or f.paths != (f.path,):
        return [f"{f.status} manifest"]
    contents = _read_pair(raw)
    if contents is None:
        return ["contents unreadable"]
    before = "{}" if f.status == "added" else contents[0]
    base, head = _manifest(before), _manifest(contents[1])
    if base is None or head is None:
        return ["unreadable, malformed or a repeated key"]
    if f.path.endswith("marketplace.json"):
        return _marketplace_changes(base, head)
    return _plugin_changes(base, head)


def _high_path_reasons(
    inp: RiskInput, files: list[_File], raw_files: list[Any]
) -> list[Reason]:
    unsafe = [raw for f in files for raw in f.unsafe]
    configured = _readable_globs(inp.high_paths, unsafe)
    reasons = []
    if unsafe:
        reasons.append(Reason(UNSAFE_PATH_CODE, Risk.HIGH, "; ".join(unsafe)))
    paths = [
        path for f in files for path in f.paths if path and path not in inp.floor_exempt
    ]
    floor = floor_for(inp.floor_rows)
    reviewed = _author_reviewed(inp.author_reviewed, paths, configured, floor)
    for pattern in dict.fromkeys((*floor.high, *configured)):
        hits = [
            path
            for path in paths
            if glob_match(pattern, path)
            and not (path in reviewed and pattern in floor.author_review)
        ]
        if hits:
            reasons.append(Reason(f"high-path:{pattern}", Risk.HIGH, ", ".join(hits)))
    if not security_review_clean(inp.lanes):
        for pattern in (*floor.review, *floor.author_review):
            candidates = paths if pattern in floor.review else reviewed
            hits = [path for path in candidates if glob_match(pattern, path)]
            if hits:
                detail = f"{', '.join(hits)}; a clean claude-security-review bound to this head clears it"
                reasons.append(
                    Reason(f"{REVIEW_PATH_PREFIX}{pattern}", Risk.HIGH, detail)
                )
    review = [
        f"{f.path}: {', '.join(changes)}"
        for f, raw in zip(files, raw_files, strict=False)
        if is_manifest_path(f.path)
        and f.path not in inp.floor_exempt
        and (changes := _manifest_changes(f, raw))
    ]
    if review:
        reasons.append(Reason(_MANIFEST_CODE, Risk.HIGH, "; ".join(review)))
    return reasons


def _author_reviewed(
    raw: Any, paths: list[str], configured: Iterable[str], floor: Floor
) -> list[str]:
    if not (isinstance(raw, frozenset) and all(isinstance(p, str) for p in raw)):
        return []
    held = [*(g for g in floor.high if g not in floor.author_review), *configured]
    return [
        path
        for path in dict.fromkeys(paths)
        if path in raw
        and any(glob_match(g, path) for g in floor.author_review)
        and not any(glob_match(g, path) for g in held)
    ]


def is_trusted_actors_path(path: str) -> bool:
    return glob_match(TRUSTED_ACTORS_PATH, path)


def _actors_widened(f: _File, raw: Any) -> str | None:
    if f.status != "modified" or len(f.paths) != 1:
        return f"{f.status} trusted-actor list"
    contents = _read_pair(raw)
    if contents is None:
        return "contents unreadable"
    base, head = _manifest(contents[0]), _manifest(contents[1])
    if base is None or head is None:
        return "unreadable, malformed or a repeated key"
    old, new = base.get("actors"), head.get("actors")
    if not isinstance(old, list) or not isinstance(new, list):
        return "actors is not a list"
    if {k: v for k, v in base.items() if k != "actors"} != {
        k: v for k, v in head.items() if k != "actors"
    }:
        return "a key other than actors changed"
    gained = Counter(json.dumps(e, sort_keys=True) for e in new)
    gained.subtract(json.dumps(e, sort_keys=True) for e in old)
    added = sorted(e for e, n in gained.items() if n > 0)
    return f"entries added or changed: {', '.join(added)}" if added else None


def _trust_gate_reasons(files: list[_File], raw_files: list[Any]) -> list[Reason]:
    found = []
    for f, raw in zip(files, raw_files, strict=False):
        if any(is_trusted_actors_path(p) for p in f.paths if p):
            why = _actors_widened(f, raw)
            if why:
                found.append(f"{f.path}: {why}")
    if not found:
        return []
    detail = "; ".join(found) + "; the owner merges it"
    return [Reason(TRUST_GATE_CODE, Risk.HIGH, detail)]


COST_CODE = "cost-review-required"
COST_FINDING_CODE = "cost-finding"
SECRET_EXPOSURE_CODE = "secret-exposure-review"  # noqa: S105 -- risk code label, not a secret
AGENT_SURFACE_CODE = "agent-surface-review"
COST_PATHS: tuple[str, ...] = (
    "**/Pulumi.yaml",
    "**/Pulumi.yml",
    "**/Pulumi.json",
    "**/Pulumi.*.yaml",
    "**/Pulumi.*.yml",
    "**/Pulumi.*.json",
    "**/*.tf",
    "**/*.tf.json",
    "**/*.tfvars",
    "**/*.tfvars.json",
    "**/*.bicep",
    "**/*.bicepparam",
    "**/azuredeploy.json",
    "**/azuredeploy.*.json",
    "**/*.azuredeploy.json",
    "**/*.azuredeploy.*.json",
)
_WORKFLOWS = (".github/workflows/*.yml", ".github/workflows/*.yaml")
_PIPELINE_CONFIG = "**/pr-pipeline.yaml"
_COST_PRIVATE_LINE = re.compile(
    r"\bruns-on['\"]?\s*:|\bmacos\b|\bwindows\b|\bcron\s*:|[\"']cron[\"']\s*:",
    re.IGNORECASE,
)
_FREE_RUNNER = re.compile(
    r"(?:ubuntu|windows|macos)-(?:latest|[0-9]+(?:\.[0-9]+)?)(?:-arm)?|windows-11-arm"
    + "".join(
        f"|{merge_settings.glob_regex((g,), '[a-z0-9-]*')}"
        for g in merge_settings.load().free_runner_labels
    ),
    re.IGNORECASE,
)
_RUNS_ON = re.compile(r"^(\s*)(?:-\s*)?['\"]?runs-on['\"]?\s*:\s*(.*)$")
_FLOW_RUNS_ON = re.compile(
    r"[{,][ \t]*['\"]?runs-on['\"]?\s*:\s*"
    r"(\{[^{}]*\}|\[[^\[\]]*\]|(?:\$\{\{[^{}]*\}\}|[^,{}\[\]])*)"
)


def _decision_record_hint() -> str:
    record = merge_settings.load().owner_decisions_record
    if not record:
        return ""
    _, repo, path = record.split("/", 2)
    return f"{repo}/blob/<commit or main>/{path}#L<line>"


def _scalar(value: str) -> str:
    return value.split(" #", 1)[0].strip().strip("'\"")


def _labels(value: str) -> list[str]:
    value = _scalar(value)
    if value.startswith("[") and value.endswith("]"):
        return [_scalar(v) for v in value[1:-1].split(",") if v.strip()]
    return [value] if value else []


def _flow_runners(text: str) -> list[str]:
    """Each runs-on value inside a flow mapping whose key does not start its
    line."""
    code = "\n".join(_code_lines(text.split("\n")))
    return [
        _scalar(value) or "runs-on value not read"
        for value in _FLOW_RUNS_ON.findall(code)
    ]


def _block_runners(block: list[tuple[str, bool]]) -> list[tuple[bool, str]]:
    """Each runner value in an indented `runs-on` block. A `group:` or `labels:`
    value runs on over a wrapped flow list or over the plain lines after its
    key."""
    values: list[tuple[bool, str]] = []
    items = [item for item, _ in block]
    i = 0
    while i < len(block):
        item, usual = block[i]
        i += 1
        entry = _ENTRY.match(item)
        if item.startswith("- "):
            values.append((usual, _scalar(item[2:])))
        elif entry and entry[2] in ("group", "labels"):
            value, i = _join_flow(entry[3] or "", items, i)
            while (
                not value.startswith("[")
                and i < len(items)
                and not (items[i].startswith("- ") or _ENTRY.match(items[i]))
            ):
                value += " " + items[i]
                i += 1
            value = ("group:" if entry[2] == "group" else "") + _scalar(value)
            values.append((usual and item.startswith(f"{entry[2]}:"), value))
    if items and not any(i.startswith("- ") or _ENTRY.match(i) for i in items):
        values.append((False, _scalar(" ".join(items))))
    return values


def _runners(text: str) -> dict[str, list[str]]:
    """Each runs-on value in workflow text, by how it is written: `plain` for a
    line-start key with an inline label or list, a folded value, or an indented
    block of list items or `group:`/`labels:` entries; `layout` for any other
    block; `quoted` for a quoted line-start key; `flow` for a key inside a flow
    mapping."""
    found: dict[str, list[str]] = {
        "plain": [],
        "layout": [],
        "quoted": [],
        "flow": _flow_runners(text),
    }
    lines = text.split("\n")
    for i, line in enumerate(lines):
        m = _RUNS_ON.match(line)
        if not m:
            continue
        quoted = bool(re.search("['\"]", line[: m.start(2)]))
        plain, layout = ("quoted", "quoted") if quoted else ("plain", "layout")
        usual = not m[2].startswith("#")
        inline = _scalar(m[2]) if usual else ""
        folded = _BLOCK_SCALAR.fullmatch(inline)
        if inline and not folded:
            value, _ = _join_flow(m[2].split(" #", 1)[0], lines, i + 1)
            found[plain].append(_scalar(value))
            continue
        indent = len(m[1])
        in_list = line.lstrip().startswith("-")
        block: list[tuple[str, bool]] = []
        for inner in lines[i + 1 :]:
            item = inner.strip()
            if not item:
                continue
            depth = len(inner) - len(inner.lstrip())
            usual = usual and depth > indent
            if item.startswith("#"):
                continue
            if depth < indent or (
                depth == indent and (in_list or not item.startswith("- "))
            ):
                break
            block.append((item, usual))
        if folded:
            found[plain].append(" ".join([inline, *(item for item, _ in block)]))
            continue
        for known, value in _block_runners(block):
            found[plain if known else layout].append(value)
    return found


_ENTRY = re.compile(r"""(['"]?)([^\s'":#{}\[\],]+)\1\s*:(?:\s+(.*))?$""")
_FLOW_KEY = re.compile(r"""(['"]?)([^\s'":#{}\[\],]+)\1\s*:\s*""")
_BLOCK_SCALAR = re.compile(r"[|>][0-9+-]*")
_FLOW_START = re.compile(r"""(?:-\s+)*(?:(['"]?)[^\s'":#{}\[\],]+\1\s*:\s+)?[\[{]""")


def _join_flow(content: str, lines: list[str], i: int) -> tuple[str, int]:
    if not _FLOW_START.match(content.lstrip()):
        return content, i
    depth = sum(map(content.count, "[{")) - sum(map(content.count, "]}"))
    while depth > 0 and i < len(lines):
        more = lines[i].split(" #", 1)[0].strip()
        depth += sum(map(more.count, "[{")) - sum(map(more.count, "]}"))
        content += " " + more
        i += 1
    return content, i


def _yaml_entries(
    text: str, scalars: bool = False
) -> list[tuple[tuple[str, ...], str]]:
    """Each key's path and value. With `scalars`, a block scalar's value is
    its text, folded to one line, and not its `|` or `>` marker."""
    entries: list[tuple[tuple[str, ...], str]] = []
    stack: list[tuple[int, str]] = []
    items: Counter[tuple[str, ...]] = Counter()
    scalar_at = -1
    lines = text.split("\n")
    i = 0
    while i < len(lines):
        content = lines[i].split(" #", 1)[0].rstrip()
        i += 1
        stripped = content.lstrip()
        indent = len(content) - len(stripped)
        if not stripped or stripped.startswith("#"):
            continue
        if scalar_at >= 0 and indent > scalar_at:
            continue
        scalar_at = -1
        content, i = _join_flow(content, lines, i)
        stripped = content.lstrip()
        dash = stripped == "-" or stripped.startswith("- ")
        while stack and (
            stack[-1][0] > indent
            or (stack[-1][0] == indent and (not dash or stack[-1][1].startswith("[")))
        ):
            stack.pop()
        while stripped == "-" or stripped.startswith("- "):
            parent = tuple(s for _, s in stack)
            stack.append((indent, f"[{items[parent]}]"))
            items[parent] += 1
            rest = stripped[1:].lstrip()
            indent += len(stripped) - len(rest)
            stripped = rest
        if not stripped:
            continue
        path = tuple(s for _, s in stack)
        m = _ENTRY.match(stripped)
        if not m and stripped.startswith("{"):
            entries += _flow_pairs(path, stripped)
            continue
        if not m:
            entries.append((path, _scalar(stripped)))
            continue
        key, value = m[2], _scalar(m[3] or "")
        entries.append(((*path, key), value))
        if not value or _BLOCK_SCALAR.fullmatch(value):
            stack.append((indent, key))
            if value:
                scalar_at = indent
                entries[-1] = (
                    (*path, key),
                    _block_text(lines, i, indent) if scalars else value,
                )
        elif value.startswith("{"):
            entries += _flow_pairs((*path, key), value)
    return entries


def _block_text(lines: list[str], start: int, indent: int) -> str:
    """A block scalar's text from line `start` on, folded to one line: each
    line indented more than `indent`, up to the first that is not."""
    text: list[str] = []
    for line in lines[start:]:
        stripped = line.strip()
        if stripped and len(line) - len(line.lstrip()) <= indent:
            break
        if stripped:
            text.append(stripped)
    return " ".join(text)


def _flow_value(value: str) -> str:
    value = value.strip()
    if len(value) > 1 and value[0] == value[-1] == '"':
        try:
            return str(json.loads(value))
        except ValueError:
            return _scalar(value)
    if len(value) > 1 and value[0] == value[-1] == "'":
        return value[1:-1].replace("''", "'")
    return _scalar(value)


def _scan_quoted(text: str, i: int) -> int:
    quote = text[i]
    n = len(text)
    i += 1
    while i < n:
        if quote == "'" and text[i] == "'":
            if i + 1 < n and text[i + 1] == "'":
                i += 2
                continue
            return i + 1
        if quote == '"' and text[i] == "\\":
            i += 2
            continue
        if quote == '"' and text[i] == '"':
            return i + 1
        i += 1
    return n


def _scan_expr(text: str, i: int) -> tuple[int, bool]:
    close = text.find("}}", i + 3)
    if close == -1:
        return i + 3, True
    if "\n" in text[i:close]:
        return i + 3, False
    return close + 2, False


def _step_bracket(
    text: str, i: int, brackets: int, braces: int
) -> tuple[int, int, int] | None:
    c = text[i]
    if c in "'\"" and text[i - 1] in "[, \t\r\n":
        return _scan_quoted(text, i), brackets, braces
    if c == "[":
        return i + 1, brackets + 1, braces
    if c == "]":
        return i + 1, brackets - 1, braces
    if c == "{":
        return i + 1, brackets, braces + 1
    if c == "}":
        if braces == 0:
            return None
        return i + 1, brackets, braces - 1
    return i + 1, brackets, braces


def _scan_flow_value(text: str, i: int, no_expr_close: bool) -> tuple[int, bool]:
    n = len(text)
    if i < n and text[i] in "'\"":
        return _scan_quoted(text, i), no_expr_close
    brackets = 0
    braces = 0
    while i < n:
        if not no_expr_close and text.startswith("${{", i):
            i, no_expr_close = _scan_expr(text, i)
            continue
        if brackets > 0:
            stepped = _step_bracket(text, i, brackets, braces)
            if stepped is None:
                break
            i, brackets, braces = stepped
            continue
        c = text[i]
        if c == "[":
            brackets = 1
        elif c in ",{}":
            break
        i += 1
    return i, no_expr_close


def _flow_pairs(path: tuple[str, ...], text: str) -> list[tuple[tuple[str, ...], str]]:
    out: list[tuple[tuple[str, ...], str]] = []
    stack: list[tuple[str, ...]] = []
    n = len(text)
    i = 0
    no_expr_close = False
    while i < n:
        ch = text[i]
        if ch in " \t\r\n,":
            i += 1
            continue
        if ch == "{":
            stack.append(stack[-1] if stack else path)
            i += 1
            continue
        if ch == "}":
            if stack:
                stack.pop()
            i += 1
            continue
        m = _FLOW_KEY.match(text, i)
        if not m:
            while i < n and text[i] not in ",{}":
                i += 1
            continue
        key = m[2]
        i = m.end()
        base = stack[-1] if stack else path
        if i < n and text[i] == "{":
            child = (*base, key)
            out.append((child, ""))
            stack.append(child)
            i += 1
            continue
        start = i
        i, no_expr_close = _scan_flow_value(text, i, no_expr_close)
        out.append(((*base, key), _flow_value(text[start:i])))
    return out


_RUNNER_REF = re.compile(
    r"""\$\{\{\s*(?:fromJSON\(\s*)?(matrix|inputs)(?:\.([\w-]+)|\[\s*(''|'|\\"|")([\w-]+)\3\s*\])\s*\)?\s*\}\}""",
    re.IGNORECASE,
)


def _referenced_runners(text: str, runners: list[str]) -> list[str]:
    """The labels a `runs-on` value of `${{ matrix.<key> }}` or
    `${{ inputs.<name> }}` in `runners` can take from the text itself: each
    scalar value of that matrix key (include entries too), and that input's
    default and options."""
    refs = {
        (m[1].casefold(), (m[2] or m[4]).casefold())
        for value in runners
        if (m := _RUNNER_REF.fullmatch(value))
    }
    if not refs:
        return []
    values: list[str] = []
    for path, value in _yaml_entries(text, scalars=True):
        names = [p.casefold() for p in path]
        if not value or not names or value.startswith("{"):
            continue
        item = names[-1].startswith("[")
        for kind, name in refs:
            if kind not in names[:-1]:
                continue
            if kind == "matrix" and names[-1] == name:
                values += _labels(value)
            elif kind == "matrix" and item and names[-2:-1] == [name]:
                values.append(value)
            elif kind == "inputs" and names[-2:] in (
                [name, "default"],
                [name, "options"],
            ):
                values += _labels(value)
            elif kind == "inputs" and item and names[-3:-1] == [name, "options"]:
                values.append(value)
    return values


def _free(value: str) -> bool:
    labels = _labels(value)
    if "self-hosted" in (label.casefold() for label in labels):
        return True
    return bool(labels) and all(_FREE_RUNNER.fullmatch(label) for label in labels)


def _new_runners(raw: Any, added: list[str], public: bool) -> list[str]:
    """Runners the head has more of than the base, and those on added lines.
    Values written in different ways are compared apart, so text in a script
    never cancels a job's runner that is written another way."""
    base, head = _pair(getattr(raw, "contents", None)) or (None, None)
    found: list[str] = []
    if isinstance(head, str):
        before = base if isinstance(base, str) else ""
        was = _runners(before)
        for way, now in _runners(head).items():
            found += Counter(now + _referenced_runners(head, now)) - Counter(
                was[way] + _referenced_runners(before, was[way])
            )
    for line in added:
        m = _RUNS_ON.match(line)
        for value in [_scalar(m[2])] if m else _flow_runners(line):
            if value:
                found.append(value)
            elif not isinstance(head, str):
                found.append("runs-on block in unread text")
    return sorted({v for v in found if not (public and _free(v))})


_RUNNER_INPUT = re.compile(r"runner|runs[-_]on", re.IGNORECASE)
_NOT_RUNNER = re.compile(
    r"true|false|yes|no|on|off|null|~|-?[0-9]+(?:\.[0-9]+)?", re.IGNORECASE
)
_RUNNER_INPUT_LINE = re.compile(r"""\s*['"]?([\w-]+)['"]?\s*:\s*(\S.*)""")


def _call_inputs(text: str) -> list[tuple[str, str, str]]:
    """Each `with:` value of a job that calls a reusable workflow, as its
    `uses:` target, input name and value."""
    entries = [
        (tuple(p.casefold() for p in path), path, v)
        for path, v in _yaml_entries(text, scalars=True)
    ]
    uses = {
        path[1]: value
        for path, _, value in entries
        if len(path) == 3 and path[0] == "jobs" and path[2] == "uses"
    }
    return [
        (uses[path[1]], raw[3], value)
        for path, raw, value in entries
        if len(path) >= 4
        and path[0] == "jobs"
        and path[2] == "with"
        and path[1] in uses
        and value
    ]


_INPUT_REF = re.compile(
    r"""\binputs(?:\.([\w-]+)|\[\s*(''|'|\\"|")([\w-]+)\2\s*\])""",
    re.IGNORECASE,
)


def _runs_on_inputs(text: str) -> set[str]:
    """The inputs a workflow's `runs-on` values read, in a list or a longer
    expression too."""
    return {
        (m[1] or m[3]).casefold()
        for values in _runners(text).values()
        for value in values
        for m in _INPUT_REF.finditer(value)
    }


_LOCAL_WORKFLOW = re.compile(r"\./(\.github/workflows/[^/]+\.ya?ml)")


def _local_workflow(uses: str) -> str | None:
    m = _LOCAL_WORKFLOW.fullmatch(uses.split("@", 1)[0])
    return m[1] if m else None


def called_workflows(files: Iterable[ChangedFile]) -> tuple[str, ...]:
    """The local reusable workflows a changed workflow's base or head text
    calls that the change leaves alone: the paths whose base text
    `RiskInput.called_texts` carries."""
    files = tuple(files)
    changed = {p for f in files for p in (f.path, f.previous_path) if p}
    called = {
        path
        for f in files
        if is_workflow_path(f.path)
        for text in _pair(f.contents) or ()
        if isinstance(text, str)
        for uses, _, _ in _call_inputs(text)
        if (path := _local_workflow(uses))
    }
    return tuple(sorted(called - changed))


def _runner_input_values(
    text: str, texts: dict[str, str]
) -> list[tuple[str, str, str]]:
    """Each runner a call to a reusable workflow passes in `text`: the value of
    an input that names a runner, or that the called workflow's `runs-on` reads
    by its text in `texts`, every input of a local workflow `texts` lacks, and
    the labels the expression values name, read in one pass of `text` under an
    empty call and key. A call is named without its ref, so a repin changes
    nothing."""
    read: dict[str, set[str] | None] = {}
    found: list[tuple[str, str, str]] = []
    for uses, key, value in _call_inputs(text):
        called = uses.split("@", 1)[0].removeprefix("./")
        if called not in read:
            local = uses.startswith("./") and called not in texts
            read[called] = None if local else _runs_on_inputs(texts.get(called, ""))
        reads = read[called]
        if _NOT_RUNNER.fullmatch(value) or not (
            reads is None or _RUNNER_INPUT.search(key) or key.casefold() in reads
        ):
            continue
        found.append((called, key, value))
    values = [value for _, _, value in found]
    found += [("", "", label) for label in _referenced_runners(text, values)]
    return found


def _new_runner_inputs(
    raw: Any, added: list[str], texts: dict[str, str], public: bool
) -> list[str]:
    """Runners calls to reusable workflows pass in the head and not the base;
    in unread text, added lines whose key names a runner."""
    base, head = _pair(getattr(raw, "contents", None)) or (None, None)
    if not isinstance(head, str):
        values = [
            _scalar(m[2])
            for line in added
            if (m := _RUNNER_INPUT_LINE.fullmatch(line))
            and _RUNNER_INPUT.search(m[1])
            and not _RUNS_ON.match(line)
        ]
        return [
            v for v in values if not (_NOT_RUNNER.fullmatch(v) or (public and _free(v)))
        ]
    before = Counter(_runner_input_values(base if isinstance(base, str) else "", texts))
    found: list[str] = []
    for _, key, label in Counter(_runner_input_values(head, texts)) - before:
        if not (public and _free(label)):
            found.append(f"{key}: {label}")
    return found


_SAFE_PIPELINE_LINE = re.compile(
    r"\s*(?:#.*)?|\s*(?:description|title)\s*:(?:\s.*)?", re.IGNORECASE
)
_SECRET_REF = re.compile(
    r"\bsecrets\s*(?:\.\s*(?:[A-Za-z0-9_]+|\*)|\[[^\]]*\])|\bsecrets\b(?=\s*\))"
    r"|\bsecrets['\"]?\s*:\s*['\"]?inherit\b"
    rf"|{_EXPRESSION_SECRET}(?:[^}}]|\}}(?!\}}))*\}}\}}",
    re.IGNORECASE,
)
_STRING_LITERAL = re.compile(r"'(?:[^']|'')*'")
_BARE_SECRETS = re.compile(r"(?<![\w.-])secrets(?![\w-])(?!\s*[.\[])", re.IGNORECASE)
_IF_VALUE = re.compile(
    r"(?:^\s*(?:-\s+)?|[{,]\s*)['\"]?if['\"]?\s*:\s*(.*)", re.IGNORECASE
)
_IF_BLOCK = re.compile(
    r"(\s*(?:-\s+)?['\"]?if['\"]?\s*:)\s*[|>][-+0-9]*\s*(?:#.*)?", re.IGNORECASE
)
# A model leg: a run-claude-cli or claude-code-* action or image, a `model_leg_actions` name, or
# the Claude Code npm package on a run line: https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/hook-config-delivery/README.md
MODEL_NAMES = (
    "".join(f"{re.escape(name)}|" for name in merge_settings.load().model_leg_actions)
    + r"run-claude-cli|claude-code[\w-]*"
)
_MODEL_ACTION_NAME = re.compile(
    rf"{MODEL_NAMES}|@anthropic-ai/claude-code", re.IGNORECASE
)
_MODEL_NAME = re.compile(MODEL_NAMES, re.IGNORECASE)
_USES_VALUES = tuple(
    re.compile(rf"\buses{quote}\s*:\s*['\"]?([^@\s'\"]+)", re.IGNORECASE)
    for quote in ("", "['\"]")
)
_USES_WORD = re.compile(r"\buses\b", re.IGNORECASE)


def _model_actions(uses: re.Pattern[str]) -> Callable[[str], list[str]]:
    """Each `uses` value that names a model. A value without one can still end
    in a nested `uses` key whose own value runs on past it, so the search goes
    on from the last such key in the value: `{name: uses:a,uses: <model>}`."""

    def find(line: str) -> list[str]:
        found: list[str] = []
        pos = 0
        while m := uses.search(line, pos):
            if _MODEL_NAME.search(m[1]):
                found.append(m[1])
                pos = m.end()
                continue
            nested = list(_USES_WORD.finditer(line, m.start(1), m.end(1)))
            pos = nested[-1].start() if nested else m.end()
        return found

    return find


_MODEL_ACTIONS = tuple(_model_actions(uses) for uses in _USES_VALUES)
_MODEL_PACKAGE = re.compile(r"@anthropic-ai/claude-code\b", re.IGNORECASE)
_LOCAL_USES = re.compile(r"\buses['\"]?\s*:\s*['\"]?([.$]/[^\s'\"#]+)", re.IGNORECASE)
_ACTIONS = (".github/actions/**/action.yml", ".github/actions/**/action.yaml")
_TIMEOUT_VALUE = re.compile(
    r"(?:^\s*(?:-\s+)?|[{,]\s*)['\"]?(?:leg-)?timeout-minutes['\"]?\s*:\s*"
    r"((?:\$\{\{.*?\}\}|[^,{}\[\]#])*)",
    re.IGNORECASE,
)
_TIMEOUT_KEYS = frozenset({"timeout-minutes", "leg-timeout-minutes"})
_NUMBER = re.compile(r"[0-9]+")
# GitHub cancels a job after 360 minutes unless timeout-minutes says otherwise:
# https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax
DEFAULT_TIMEOUT_MINUTES = 360
_RETENTIONS = tuple(
    re.compile(rf"{start}retention-days{end}\s*:\s*['\"]?([0-9]+)")
    for start, end in (
        (r"^\s*(?:-\s*)?", ""),
        (r"^\s*(?:-\s*)?['\"]", "['\"]"),
        (r"[{,][ \t]*['\"]?", "['\"]?"),
    )
)
# GitHub keeps artifacts and logs 90 days unless retention-days says otherwise:
# https://docs.github.com/en/organizations/managing-organization-settings/configuring-the-retention-period-for-github-actions-artifacts-and-logs-in-your-organization
DEFAULT_ARTIFACT_RETENTION_DAYS = 90


def is_workflow_path(path: str) -> bool:
    return any(glob_match(g, path) for g in _WORKFLOWS)


def _patch_lines(patch: Any) -> tuple[list[str], list[str]] | None:
    if not isinstance(patch, str):
        return None
    added, removed = [], []
    for line in patch.split("\n"):
        if line.startswith("+") and not line.startswith("+++"):
            added.append(line[1:])
        elif line.startswith("-") and not line.startswith("---"):
            removed.append(line[1:])
    return added, removed


def _patch_hunks(patch: str) -> list[tuple[list[str], list[str]]]:
    hunks: list[tuple[list[str], list[str]]] = [([], [])]
    for line in patch.split("\n"):
        head, base = hunks[-1]
        if line.startswith("@@"):
            hunks.append(([], []))
        elif line.startswith("+") and not line.startswith("+++"):
            head.append(line[1:])
        elif line.startswith("-") and not line.startswith("---"):
            base.append(line[1:])
        elif line.startswith(" ") or not line:
            head.append(line[1:])
            base.append(line[1:])
    return hunks


def _unsafe_pipeline_lines(patch: str) -> list[str]:

    def unsafe(lines: list[str]) -> list[str]:
        return [
            line.split(" #", 1)[0].rstrip()
            for line in lines
            if not _SAFE_PIPELINE_LINE.fullmatch(line)
        ]

    found: list[str] = []
    removed: list[str] = []
    added: list[str] = []

    def close() -> None:
        lost, gained = unsafe(removed), unsafe(added)
        if lost != gained:
            found.extend(line.strip() for line in lost + gained)
        removed.clear()
        added.clear()

    for line in patch.split("\n"):
        if line.startswith("-") and not line.startswith("---"):
            if added:
                close()
            removed.append(line[1:])
        elif line.startswith("+") and not line.startswith("+++"):
            added.append(line[1:])
        else:
            close()
    close()
    return found


def _expressions(
    text: str, inside: bool = False, quoted: bool = False
) -> tuple[list[str], bool, bool]:
    """(bodies, inside, quoted): the body of each `${{ }}` expression in
    `text`, read as GitHub reads one, so a `}}` inside a single-quoted
    literal does not close it, and whether an expression and a literal in it
    are still open at the end. An open expression's body runs to the end;
    `inside` and `quoted` carry that state in from a line before. Every `${{`
    starts a fresh body with no literal open, even inside another one, so a
    quote opened in a YAML comment cannot carry over a real expression; the
    body it cuts short is kept, its literal still open."""
    bodies: list[str] = []
    start = i = 0
    while i < len(text):
        if not inside or text.startswith("${{", i):
            j = text.find("${{", i)
            if j < 0:
                break
            if inside:
                bodies.append(text[start:j])
            inside, quoted = True, False
            start = i = j + 3
        elif quoted:
            quoted = text[i] != "'"
            i += 1
        elif text[i] == "'":
            quoted = True
            i += 1
        elif text.startswith("}}", i):
            bodies.append(text[start:i])
            inside = False
            i += 2
        else:
            i += 1
    if inside:
        bodies.append(text[start:])
    return bodies, inside, quoted


def _logical_lines(lines: list[str]) -> list[str]:
    joined: list[str] = []
    held: list[str] = []
    inside = quoted = False
    for line in lines:
        held.append(line)
        _, inside, quoted = _expressions(line, inside, quoted)
        if not inside:
            joined.append(" ".join(held))
            held = []
    if held:
        joined.append(" ".join(held))
    return joined


def _secret_refs(line: str) -> list[str]:
    """Each `${{` body's bare `secrets`, and a body whose literal is still
    open where its read ends (the line ends, or a `${{` cuts it short), which
    this read cannot follow, so it holds under its own text: only the same
    body removed elsewhere offsets it. An `if:` value with no `${{` is read
    as one body, its YAML quotes removed and a trailing comment cut."""
    found = _SECRET_REF.findall(line)
    for body in _expressions(line)[0]:
        blanked = _STRING_LITERAL.sub("''", body)
        if "'" in blanked.replace("''", ""):
            found.append(f"unclosed literal in ${{{{{body}")
        found += _BARE_SECRETS.findall(blanked)
    for value in _IF_VALUE.findall(line):
        if "${{" in value:
            continue
        value = value.strip()
        if m := re.match(r'"((?:[^"\\]|\\.)*)"', value):
            value = m[1]
        elif m := re.match(r"'((?:[^']|'')*)'", value):
            value = m[1].replace("''", "'")
        blanked = _STRING_LITERAL.sub("''", value).split(" #", 1)[0]
        found += _BARE_SECRETS.findall(blanked)
    return found


def _if_blocks(lines: list[str]) -> list[str]:
    joined: list[str] = []
    indent: int | None = None
    for line in lines:
        if indent is not None and (
            not line.strip() or len(line) - len(line.lstrip()) > indent
        ):
            joined[-1] += " " + line.strip()
            continue
        indent = None
        if m := _IF_BLOCK.fullmatch(line):
            indent = len(line) - len(line.lstrip())
            line = m[1] + " "
        joined.append(line)
    return joined


def _net_added(
    find: Callable[[str], list[str]], added: list[str], removed: list[str]
) -> list[str]:

    return sorted(_matches(find, added) - _matches(find, removed))


def _matches(find: Callable[[str], list[str]], lines: list[str]) -> Counter[str]:
    return Counter(
        re.sub(r"\s+", "", m).casefold()
        for line in _logical_lines(lines)
        for m in find(line)
    )


def _patch_secret_gains(patch: str) -> list[str]:
    gained: Counter[str] = Counter()
    lost: Counter[str] = Counter()
    for head, base in _patch_hunks(patch):
        gained += _matches(_secret_refs, _if_blocks(head))
        lost += _matches(_secret_refs, _if_blocks(base))
    return sorted(gained - lost)


def _new_model_legs(added: list[str], removed: list[str]) -> list[str]:
    """Model steps the patch adds, counted over every line and again without
    comment lines, so a step taken out of a comment counts as added. Plain and
    quoted keys are counted apart, so JSON text never cancels a step under a plain key."""
    code = [
        [line for line in lines if not line.lstrip().startswith("#")]
        for lines in (added, removed)
    ]
    kinds = (("leg", _MODEL_ACTIONS), ("package run", (_MODEL_PACKAGE.findall,)))
    return [
        f"new model {what} {n}"
        for what, finders in kinds
        for n in sorted(
            {
                n
                for find in finders
                for sides in ((added, removed), code)
                for n in _net_added(find, *sides)
            }
        )
    ]


def _timeout_values(lines: list[str]) -> list[str]:
    return [
        v for line in lines for m in _TIMEOUT_VALUE.findall(line) if (v := _scalar(m))
    ]


def _raises(
    new: list[str], old: list[str], where: str = "", ceiling: float | None = None
) -> list[str]:
    gained = Counter(new) - Counter(old)
    lost = Counter(old) - Counter(new)
    top = max((int(v) for v in lost if _NUMBER.fullmatch(v)), default=ceiling)
    at = f" at {where}" if where else ""
    return [
        f"timeout{at} raised to {v}"
        if _NUMBER.fullmatch(v)
        else f"timeout{at} set to {v}"
        for v in sorted(gained)
        if not _NUMBER.fullmatch(v) or top is None or int(v) > top
    ]


def _unindexed(path: tuple[str, ...]) -> tuple[str, ...]:
    return tuple("[]" if s.startswith("[") else s for s in path)


def _is_timeout(path: tuple[str, ...], value: str) -> bool:
    return bool(path and value and path[-1].casefold() in _TIMEOUT_KEYS)


def _timeouts(
    entries: list[tuple[tuple[str, ...], str]],
) -> dict[tuple[str, ...], list[str]]:
    found: dict[tuple[str, ...], list[str]] = {}
    for path, value in entries:
        if _is_timeout(path, value):
            found.setdefault(_unindexed(path), []).append(value)
    return found


_ITEM_KEYS = frozenset({"id", "name", "uses", "run"})


def _items(
    entries: list[tuple[tuple[str, ...], str]],
) -> dict[tuple[str, ...], tuple[tuple[tuple[str, str], ...], set[tuple[str, ...]]]]:
    ids: dict[tuple[str, ...], dict[str, str]] = {}
    keys: dict[tuple[str, ...], set[tuple[str, ...]]] = {}
    for path, value in entries:
        at = [i for i, s in enumerate(path) if s.startswith("[")]
        if not at:
            continue
        item = path[: at[-1] + 1]
        ids.setdefault(item, {})
        key = path[-1]
        if len(path) == len(item) + 1 and key in _ITEM_KEYS:
            ids[item][key] = value.split("@", 1)[0] if key == "uses" else value
        if _is_timeout(path, value):
            keys.setdefault(item, set()).add(_unindexed(path[len(item) :]))
    return {p: (tuple(sorted(d.items())), keys.get(p, set())) for p, d in ids.items()}


def _item_drops(base: list, head: list) -> Counter[tuple[str, ...]]:
    lists: dict[tuple[str, ...], tuple[list, list]] = {}
    for side, entries in ((0, base), (1, head)):
        for item, found in _items(entries).items():
            lists.setdefault(_unindexed(item[:-1]), ([], []))[side].append(found)
    drops: Counter[tuple[str, ...]] = Counter()
    for where, (olds, news) in lists.items():
        deleted = max(0, len(olds) - len(news))
        surplus = Counter(i for i, _ in olds) - Counter(i for i, _ in news)
        for key in set().union(*(k for _, k in olds)):
            spare = sum(
                min(n, sum(i == ident and key not in k for i, k in olds))
                for ident, n in surplus.items()
            )
            lost = (
                sum(key in k for _, k in olds)
                - sum(key in k for _, k in news)
                - max(0, deleted - spare)
            )
            if lost > 0:
                drops[(*where, "[]", *key)] += lost
    return drops


def _path_timeouts(base: str, head: str) -> list[str]:
    """Timeouts the head text raises over the base text at the same key path:
    with none lost there, a number above the highest the base had. Where the
    base had no `timeout-minutes`, a job ran to GitHub's default; where it had
    no `leg-timeout-minutes`, a number set is a cap; one removed from
    a job or step the head still has lets GitHub's default, or the action's
    own, apply."""
    base_entries, head_entries = _yaml_entries(base), _yaml_entries(head)
    old, new = _timeouts(base_entries), _timeouts(head_entries)
    keys = {p for p, _ in head_entries}
    parents = {p[:i] for p in keys for i in range(len(p))}
    dropped = _item_drops(base_entries, head_entries) + Counter(
        p
        for p, v in base_entries
        if _is_timeout(p, v)
        and p not in keys
        and p[:-1] in parents
        and not any(s.startswith("[") for s in p)
    )
    found = []
    for path in sorted(set(old) | set(new)):
        before, after = old.get(path, []), new.get(path, [])
        job_limit = path[-1].casefold() == "timeout-minutes"
        default = str(DEFAULT_TIMEOUT_MINUTES) if job_limit else "its default"
        if not before and job_limit:
            before = [default]
        missing = min(dropped[path], len(before) - len(after))
        if missing > 0:
            after = after + [default] * missing
        numbers = [int(v) for v in before if _NUMBER.fullmatch(v)]
        ceiling = max(numbers) if numbers else None if before else math.inf
        found += _raises(after, before, ".".join(path[:-1]), ceiling)
    return found


def _billed_timeouts(raw: Any, added: list[str], removed: list[str]) -> list[str]:
    base, head = _pair(getattr(raw, "contents", None)) or (None, None)
    if not isinstance(head, str):
        return _raises(_timeout_values(added), _timeout_values(removed))
    found: list[str] = []
    if _MODEL_ACTION_NAME.search(head):
        values = _timeout_values(added)
        if isinstance(base, str) and base:
            values = [v for v in values if not _NUMBER.fullmatch(v)]
        found += _raises(values, _timeout_values(removed))
    elif not _LOCAL_USES.search(head):
        return found
    return found + _path_timeouts(base if isinstance(base, str) else "", head)


def _composite_model_legs(f: _File, raw: Any) -> list[str]:
    action = [any(glob_match(g, p) for g in _ACTIONS) for p in f.paths]
    if not any(action):
        return []
    lines = _patch_lines(getattr(raw, "patch", None))
    if lines is not None:
        return _new_model_legs(*lines)
    additions = getattr(raw, "additions", None)
    unchanged = type(additions) is int and additions == 0
    if f.status == "removed" or (
        f.status in ("renamed", "modified") and unchanged and all(action)
    ):
        return []
    return ["no patch to read"]


def _raised_retention(added: list[str], removed: list[str]) -> list[str]:
    """Artifact `retention-days` values the patch adds above every one it
    removes, or above GitHub's default when it removes none: more storage
    held against the free quota. A removed value under a quoted key or in a
    flow mapping never excuses an added one under a plain key."""
    raised: list[str] = []
    old: list[tuple[int, str]] = []
    sides = [
        [code for line in lines for code in _code_lines([line])]
        for lines in (added, removed)
    ]
    for pattern in _RETENTIONS:
        new, gone = (
            [_magnitude(n) for code in lines for n in pattern.findall(code)]
            for lines in sides
        )
        old += gone
        top = max(old, default=_magnitude(str(DEFAULT_ARTIFACT_RETENTION_DAYS)))
        raised += [
            f"retention raised to {digits if size <= _DIGITS_SHOWN_IN_A_REASON else f'a {size}-digit value'}"
            for size, digits in new
            if (size, digits) > top
        ]
    return raised


_DIGITS_SHOWN_IN_A_REASON = 40


def _magnitude(text: str) -> tuple[int, str]:
    """A whole number's digits, ordered by length and then by digit, so any
    length compares exactly; Python refuses to read one of more than 4,300
    digits as an integer:
    https://docs.python.org/3/library/stdtypes.html#int-max-str-digits"""
    digits = text.lstrip("0") or "0"
    return len(digits), digits


PERMISSION_WIDENING_CODE = "permission-widening-review"
PRIVILEGED_TRIGGER_CODE = "privileged-trigger-review"
PRIVILEGED_TRIGGERS = frozenset(
    {
        "pull_request_target",
        "workflow_run",
        "issue_comment",
        "issues",
        "pull_request_review",
        "pull_request_review_comment",
        "discussion",
        "discussion_comment",
        "repository_dispatch",
    }
)
_DEFAULT_TOKEN = "repository-default"  # noqa: S105 -- permission mode label, not a secret
_WRITE_TEXT = re.compile(
    r"\b(?:id-token|[a-z-]+)\s*:\s*['\"]?write\b|\bwrite-all\b", re.IGNORECASE
)
_TRIGGER_NAMES = "|".join(sorted(PRIVILEGED_TRIGGERS, key=len, reverse=True))
_TRIGGER_KEY = re.compile(
    r"^\s*['\"]?("
    + "|".join(sorted(PRIVILEGED_TRIGGERS - {"issues"}, key=len, reverse=True))
    + r")['\"]?\s*(?::|,|$)"
)
_TRIGGER_ITEM = re.compile(r"^\s*-\s*['\"]?(" + _TRIGGER_NAMES + r")['\"]?\s*$")
_ON_LINE = re.compile(r"^\s*['\"]?on['\"]?\s*:(.*)$")
_TRIGGER_NAME = re.compile(r"(?<![.\w-])(" + _TRIGGER_NAMES + r")(?![.\w-])")


def _trigger_tokens(line: str) -> list[str]:
    key = _TRIGGER_KEY.match(line) or _TRIGGER_ITEM.match(line)
    if key:
        return [key[1]]
    on = _ON_LINE.match(line)
    return _TRIGGER_NAME.findall(on[1]) if on else []


_ON_BLOCK = re.compile(r"^(\s*)['\"]?on['\"]?\s*:\s*$")
_BLOCK_KEY = re.compile(r"^(\s*)['\"]?([\w-]+)['\"]?\s*:")


def _on_block_keys(lines: list[str]) -> list[str]:
    """The keys directly under a block `on:`, so a mapping-form trigger is
    read even when its name (`issues`) is also a permissions scope."""
    keys: list[str] = []
    on: int | None = None
    child: int | None = None
    for line in lines:
        if not line.strip():
            continue
        indent = len(line) - len(line.lstrip())
        if on is not None and indent <= on:
            on = child = None
        if on is None:
            block = _ON_BLOCK.match(line)
            if block:
                on = len(block[1])
            continue
        child = indent if child is None else child
        key = _BLOCK_KEY.match(line)
        if key and indent == child:
            keys.append(key[2])
    return keys


def _opens_block_scalar(line: str) -> bool:
    body = line.rstrip()
    pos = len(body)
    while pos and ("0" <= body[pos - 1] <= "9" or body[pos - 1] in "+-"):
        pos -= 1
    if not pos or body[pos - 1] not in "|>":
        return False
    pos -= 1
    while True:
        end = pos
        while pos and body[pos - 1].isspace():
            pos -= 1
        if pos == end:
            return False
        if not pos or body[pos - 1] in ":-":
            return True
        start = pos
        while start and not body[start - 1].isspace():
            start -= 1
        if not start or body[start] not in "&!":
            return False
        pos = start


def _node_properties_start(text: str, end: int) -> int:
    """Where the tag and anchor a YAML node may end `text[:end]` with start."""
    cut = pos = end
    for _ in range(2):
        pos = _rstripped_end(text, pos)
        start = pos
        while start and not text[start - 1].isspace():
            start -= 1
        if not start or text[start] not in "&!":
            break
        cut = pos = start
    return cut


def _rstripped_end(text: str, end: int) -> int:
    """The length of `text[:end].rstrip()`, read without copying the text."""
    while end and text[end - 1].isspace():
        end -= 1
    return end


def _uncommented(line: str, quote: str) -> tuple[str, str]:
    """`line` up to a YAML comment, a `#` after whitespace outside quotes,
    and the quote of a quoted scalar still open at its end; `quote` carries
    one in from the line before. A quote opens a scalar only where one can
    start: the line's start, after `: `, `- ` or `? `, after the `:` of a
    quoted or bracketed key (a flow mapping's `{"K":"v"}`), or after `[`,
    `{` or `,`. A quote inside a plain scalar is text to YAML, but the line
    is read as if it opened one, to the line's end at most, so a ` #` after
    it never hides the rest."""
    carry = bool(quote)
    i = word = 0
    word_carry = (-1, False)
    while i < len(line):
        c = line[i]
        if quote == '"' and c == "\\":
            i += 1
        elif c == quote:
            if quote == "'" and line.startswith("''", i):
                i += 1
            else:
                quote = ""
        elif quote:
            pass
        elif c == "#" and i and line[i - 1] in " \t":
            return line[: i - 1], ""
        elif c in "'\"":
            if word and (word == i or line[word] in "&!"):
                if word_carry[0] != word:
                    start = _node_properties_start(line, word)
                    word_carry = (word, _quote_can_open(line, start))
                carry = word_carry[1]
            else:
                carry = _quote_can_open(line, i)
            quote = c
        if line[i : i + 1].isspace():
            word = i + 1
        i += 1
    return line, quote if carry else ""


def _quote_can_open(line: str, head: int) -> bool:
    """Whether a quote after `line[:head]` opens a quoted scalar."""
    before = _rstripped_end(line, head)
    last = line[before - 1] if before else ""
    key = _rstripped_end(line, before - 1) if last == ":" else 0
    return (
        not before
        or last in "[{,"
        or (last in ":-?" and before < head)
        or (key > 0 and line[key - 1] in "'\"]}")
    )


def _scalar_parent(line: str) -> int:
    end = len(line)
    pos = dash = end - len(line.lstrip())
    while line[pos : pos + 1] == "-" and line[pos + 1 : pos + 2] in ("", " "):
        dash = pos
        pos += 1
        while pos < end and line[pos].isspace():
            pos += 1
    return dash if line[pos : pos + 1] in ("|", ">", "&", "!") else pos


def _code_lines(lines: list[str]) -> list[str]:
    code: list[str] = []
    scalar_at: int | None = None
    quote = ""
    for line in lines:
        stripped = line.lstrip()
        if scalar_at is not None and (
            not stripped or len(line) - len(stripped) > scalar_at
        ):
            code.append(line)
            continue
        scalar_at = None
        if not quote and stripped.startswith("#"):
            continue
        cut, quote = _uncommented(line, quote)
        code.append(cut)
        if not quote and _opens_block_scalar(cut):
            scalar_at = _scalar_parent(cut)
    return code


def _yaml() -> Any:
    try:
        import yaml
    except ImportError:
        return None
    return yaml


_PERMISSIONS_KEY = re.compile(r"^\s*['\"]?permissions['\"]?\s*:")


def _text_privileges(text: str | None) -> tuple[Counter[str], int, set[str]]:
    lines = _code_lines(text.split("\n")) if isinstance(text, str) else []
    grants = Counter(
        re.sub(r"\s+", "", m).casefold()
        for line in lines
        for m in _WRITE_TEXT.findall(line)
    )
    keys = sum(1 for line in lines if _PERMISSIONS_KEY.match(line))
    triggers = {t for line in lines for t in _trigger_tokens(line)}
    triggers |= set(_on_block_keys(lines)) & PRIVILEGED_TRIGGERS
    return grants, keys, triggers


def _text_gains(base: str | None, head: str) -> tuple[list[str], list[str]]:
    """`_workflow_privilege_gains` without PyYAML: a write grant the head
    text adds, a `permissions:` key it drops (a job may fall back to the
    repository default), or a file with jobs and no `permissions:` key at
    all that the base did not already have; and the privileged triggers it
    adds."""
    b_grants, b_keys, b_triggers = _text_privileges(base)
    h_grants, h_keys, h_triggers = _text_privileges(head)
    gained = h_grants.copy()
    gained.subtract(b_grants)
    widened = [f"grants {g}" for g, n in sorted(gained.items()) if n > 0]
    if h_keys < b_keys:
        widened.append("a permissions block removed")
    elif (
        h_keys == 0
        and (base is None or b_keys > 0)
        and re.search(r"^jobs\s*:", head, re.MULTILINE)
    ):
        widened.append(f"jobs on the {_DEFAULT_TOKEN} token")
    return widened, sorted((h_triggers - b_triggers) & PRIVILEGED_TRIGGERS)


_Jobs = dict[str, tuple[set[str], str | None]]


_UNREADABLE_YAML = object()


def _strict_mapping(loader: Any, node: Any) -> dict[Any, Any]:
    seen: dict[Any, Any] = {}
    for key_node, value_node in node.value:
        key = loader.construct_object(key_node, deep=True)
        if str(key).casefold() in (str(k).casefold() for k in seen):
            raise ValueError("repeated key")
        seen[key] = loader.construct_object(value_node, deep=True)
    return seen


def _load_strict_workflow(text: str) -> Any:
    yaml = _yaml()
    if yaml is None:
        return _UNREADABLE_YAML

    class _Strict(yaml.SafeLoader):
        pass

    _Strict.add_constructor(
        yaml.resolver.BaseResolver.DEFAULT_MAPPING_TAG, _strict_mapping
    )
    try:
        for event in yaml.parse(text, Loader=_Strict):
            if isinstance(event, yaml.AliasEvent) or getattr(event, "anchor", None):
                return _UNREADABLE_YAML
        return yaml.load(text, Loader=_Strict)
    except Exception:
        return _UNREADABLE_YAML


def _workflow_triggers(on: Any) -> set[str] | None:
    if on is None:
        return set()
    if isinstance(on, str):
        return {on}
    if isinstance(on, (list, dict)):
        return {str(t) for t in on}
    return None


def _perm_writes(perm: Any) -> set[str] | None:
    if perm is None:
        return None
    if perm == "read-all" or perm == {}:
        return set()
    if perm == "write-all":
        return {"*"}
    if not isinstance(perm, dict):
        return {"?"}
    return {
        str(scope).casefold()
        for scope, level in perm.items()
        if level not in ("read", "none")
    }


def _workflow_privileges(text: str | None) -> tuple[_Jobs, set[str]] | None:
    """(each job's write scopes and body, triggers) of workflow text, None
    when it does not read as one mapping with a `jobs` mapping and a readable
    `on`. A job's body is its parsed mapping as text, its display `name`
    and `permissions` left out; None when the job is not a mapping.
    An absent side (None) and an empty document are the empty workflow. A
    repeated key, an anchor or an alias is unreadable, since GitHub's parser
    could read it otherwise."""
    if text is None:
        return {}, set()
    data = _load_strict_workflow(text)
    if data is _UNREADABLE_YAML:
        return None
    if data is None:
        return {}, set()
    if not isinstance(data, dict) or not isinstance(data.get("jobs"), dict):
        return None
    triggers = _workflow_triggers(data.get("on", data.get(True)))
    if triggers is None:
        return None
    top = _perm_writes(data.get("permissions"))
    jobs: _Jobs = {}
    for name, job in data["jobs"].items():
        own = _perm_writes(job.get("permissions")) if isinstance(job, dict) else {"?"}
        scopes = own if own is not None else top
        body = (
            repr({k: v for k, v in job.items() if k not in ("name", "permissions")})
            if isinstance(job, dict)
            else None
        )
        jobs[str(name)] = (scopes if scopes is not None else {_DEFAULT_TOKEN}, body)
    return jobs, {t.casefold() for t in triggers}


def _job_widenings(base: _Jobs, head: _Jobs) -> list[str]:
    gone = [old for old in base if old not in head]
    widened: list[str] = []
    for name, (scopes, body) in sorted(head.items()):
        held: set[str] = set()
        if name in base:
            held = base[name][0]
        elif same := [g for g in gone if body is not None and base[g][1] == body]:
            gone.remove(same[0])
            held = base[same[0]][0]
        widened += [f"{name}:{scope}" for scope in scopes - held]
    return sorted(widened)


def _workflow_privilege_gains(
    _f: _File, raw: Any, patch: Any
) -> tuple[list[str], list[str]]:
    base_text, head_text = _read_pair(raw) or (None, None)
    if not isinstance(head_text, str) or not (
        base_text is None or isinstance(base_text, str)
    ):
        return ["contents unreadable"], []
    if _yaml() is None:
        widened, triggers = _text_gains(base_text, head_text)
    else:
        base = _workflow_privileges(base_text)
        head = _workflow_privileges(head_text)
        if base is None or head is None:
            return ["unreadable, malformed, a repeated key or an alias"], []
        widened = _job_widenings(base[0], head[0])
        triggers = sorted((head[1] - base[1]) & PRIVILEGED_TRIGGERS)
    lines = _patch_lines(patch)
    if lines is not None:
        added, removed = (_code_lines(side) for side in lines)
        widened += [
            f"added line {m}" for m in _net_added(_WRITE_TEXT.findall, added, removed)
        ]
        gained = Counter(t for line in added for t in _trigger_tokens(line))
        gained.subtract(t for line in removed for t in _trigger_tokens(line))
        triggers += sorted(t for t, n in gained.items() if n > 0 and t not in triggers)
    return widened, triggers


def _text_secret_gains(raw: Any) -> list[str]:
    base, head = _pair(getattr(raw, "contents", None)) or (None, None)
    if not isinstance(head, str):
        return []
    before = _code_lines(base.split("\n")) if isinstance(base, str) else []
    return _net_added(
        _secret_refs, _if_blocks(_code_lines(head.split("\n"))), _if_blocks(before)
    )


@dataclass
class _CostBuckets:
    charges: list[str] = _field(default_factory=list)
    spends: list[str] = _field(default_factory=list)
    secrets: list[str] = _field(default_factory=list)
    agents: list[str] = _field(default_factory=list)
    widenings: list[str] = _field(default_factory=list)
    privileged: list[str] = _field(default_factory=list)
    secret_files: set[str] = _field(default_factory=set)


def _record_workflow_text_gains(
    f: _File, raw: Any, patch: Any, buckets: _CostBuckets
) -> None:
    widened, triggers = _workflow_privilege_gains(f, raw, patch)
    if widened:
        buckets.widenings.append(f"{f.path}: {'; '.join(widened)}")
    if triggers:
        buckets.privileged.append(f"{f.path}: adds {', '.join(triggers)}")
    gained = _text_secret_gains(raw)
    if gained:
        buckets.secrets.append(f"{f.path}: new secrets reference {', '.join(gained)}")
        buckets.secret_files.add(f.path)


def _inspect_workflow_patch(
    f: _File, raw: Any, inp: RiskInput, texts: dict[str, str], buckets: _CostBuckets
) -> list[str]:
    patch = getattr(raw, "patch", None)
    lines = _patch_lines(patch)
    if lines is None or not isinstance(patch, str):
        return []
    added, removed = lines
    public = inp.public is True
    charge: list[str] = []
    if not public:
        charge += [s.strip() for s in added if _COST_PRIVATE_LINE.search(s)]
    secret = _patch_secret_gains(patch)
    if secret and f.path not in buckets.secret_files:
        buckets.secrets.append(f"{f.path}: new secrets reference {', '.join(secret)}")
    agent = _new_model_legs(added, removed)
    if agent:
        buckets.agents.append(f"{f.path}: {'; '.join(agent)}")
    if not public:
        charge += _billed_timeouts(raw, added, removed)
        charge += _raised_retention(added, removed)
    charge += [f"runner {v}" for v in _new_runners(raw, added, public)]
    charge += [
        f"runner input {v}" for v in _new_runner_inputs(raw, added, texts, public)
    ]
    return charge


def _static_cost_charge(f: _File, inp: RiskInput) -> str | None:
    if any(glob_match(g, p) for g in COST_PATHS for p in f.paths):
        return f"{f.path}: infrastructure as code"
    if inp.pulumi_dirs is None:
        return f"{f.path}: the base tree was not listed for Pulumi projects"
    if any(
        p == d or not d or p.casefold().startswith(d.casefold() + "/")
        for d in inp.pulumi_dirs or ()
        for p in f.paths
    ):
        return f"{f.path}: in a Pulumi project"
    return None


def _inspect_cost_file(
    f: _File, raw: Any, inp: RiskInput, texts: dict[str, str], buckets: _CostBuckets
) -> None:
    patch = getattr(raw, "patch", None)
    workflow = any(is_workflow_path(p) for p in f.paths)
    if f.status != "removed" and workflow:
        _record_workflow_text_gains(f, raw, patch, buckets)
    static_charge = _static_cost_charge(f, inp)
    if static_charge is not None:
        buckets.charges.append(static_charge)
        return
    pipeline = any(glob_match(_PIPELINE_CONFIG, p) for p in f.paths)
    if not (workflow or pipeline):
        model_legs = _composite_model_legs(f, raw)
        if model_legs:
            buckets.agents.append(f"{f.path}: {'; '.join(model_legs)}")
        return
    new, old = f.paths[0], f.paths[-1]
    if new != old and not (is_workflow_path(old) or glob_match(_PIPELINE_CONFIG, old)):
        buckets.charges.append(f"{f.path}: renamed or copied from {old}")
        return
    if not isinstance(patch, str) or _patch_lines(patch) is None:
        buckets.charges.append(f"{f.path}: no patch to read")
        return
    if workflow:
        charge = _inspect_workflow_patch(f, raw, inp, texts, buckets)
        if charge:
            buckets.charges.append(f"{f.path}: {'; '.join(charge)}")
    else:
        spend = _unsafe_pipeline_lines(patch)
        if spend:
            buckets.spends.append(f"{f.path}: {'; '.join(spend)}")


def _build_cost_reasons(inp: RiskInput, buckets: _CostBuckets) -> list[Reason]:
    reasons: list[Reason] = []
    if buckets.charges and not inp.cost_decision:
        hint = _decision_record_hint()
        row_clause = (
            f"link its row in the owner-decisions record ({hint}) and " if hint else ""
        )
        detail = "; ".join(buckets.charges) + (
            "; cite the owner's `**Decision recorded.** Cost:` comment on the "
            "closing issue or this pull request in the body to clear it; the "
            f"comment must {row_clause}"
            'quote the owner as `verbatim: "<his words>"`'
        )
        reasons.append(Reason(COST_CODE, Risk.HIGH, detail))
    if buckets.spends:
        detail = (
            "; ".join(buckets.spends) + "; subscription or prepaid spend, reported only"
        )
        reasons.append(Reason(COST_FINDING_CODE, Risk.MED, detail))
    for code, found in (
        (SECRET_EXPOSURE_CODE, buckets.secrets),
        (AGENT_SURFACE_CODE, buckets.agents),
        (PERMISSION_WIDENING_CODE, buckets.widenings),
        (PRIVILEGED_TRIGGER_CODE, buckets.privileged),
    ):
        if found:
            reasons.append(Reason(code, Risk.HIGH, "; ".join(found)))
    return reasons


def _cost_reasons(
    inp: RiskInput, files: list[_File], raw_files: list[Any]
) -> list[Reason]:
    buckets = _CostBuckets()
    texts = {path: text for path, text in inp.called_texts if isinstance(text, str)}
    for f, raw in zip(files, raw_files, strict=False):
        pair = _pair(getattr(raw, "contents", None))
        if pair is not None and isinstance(pair[1], str):
            texts[f.path] = pair[1]
    for f, raw in zip(files, raw_files, strict=False):
        _inspect_cost_file(f, raw, inp, texts, buckets)
    return _build_cost_reasons(inp, buckets)


LONG_LINE_BYTES = 1800


_UNREAD_DETAIL = (
    "no patch, and the git diff did not show its change as text (git calls"
    " a file with a NUL byte binary), so no review read it; a person reads it"
)
_BLOB_ID = re.compile(r"[0-9a-f]{40}")
EMPTY_BLOB = "e69de29bb2d1d6434b8b29ae775ad8c2e48c5391"


def _unread_content(changed: Any) -> str | None:
    """Why a file the files API sent no patch for holds for a person, or None
    when its blob ids show it carries no content a review did not read: an
    empty file added or removed, or a rename or mode change that keeps its
    blob, unless the mode gains execute. A copy, a missing or malformed blob
    id and any other change hold."""
    status = getattr(changed, "status", None)
    blob = getattr(changed, "blob", None)
    if not (isinstance(blob, str) and _BLOB_ID.fullmatch(blob)):
        return _UNREAD_DETAIL
    if status in ("added", "removed"):
        return None if blob == EMPTY_BLOB else _UNREAD_DETAIL
    if status not in ("renamed", "modified", "changed"):
        return _UNREAD_DETAIL
    if getattr(changed, "previous_blob", None) != blob:
        return _UNREAD_DETAIL
    mode = getattr(changed, "mode", None)
    if mode == getattr(changed, "previous_mode", None) or mode == "100644":
        return None
    return "no patch, and its mode gains execute; a person reads it"


def _unread_patch_reasons(files: list[_File], raw_files: list[Any]) -> list[Reason]:
    unread: dict[str, str | None] = {}
    for f, raw in zip(files, raw_files, strict=False):
        if f.has_patch is False:
            media = f.path.casefold().endswith(MEDIA_SUFFIXES)
            read = getattr(raw, "diff_read", None) is True
            unread[f.path] = unread.get(f.path) or (
                None if media or read else _unread_content(raw)
            )
    return [
        Reason(f"no-patch:{path}", Risk.MED, "no patch: line counts unknown")
        if detail is None
        else Reason(f"{UNREVIEWED_PATCH_PREFIX}{path}", Risk.HIGH, detail)
        for path, detail in unread.items()
    ]


def _size_reasons(
    inp: RiskInput, files: list[_File] | None, raw_files: list[Any]
) -> list[Reason]:
    reasons: list[Reason] = []
    incomplete: list[str] = []
    if files is None:
        incomplete.append(f"file listing unreadable: {_show(inp.files)}")
        files = []
    elif not files:
        incomplete.append("file listing is empty")
    if inp.files_complete is not True:
        incomplete.append(f"listing not read to its end ({_show(inp.files_complete)})")
    incomplete.extend(f"{f.path or '?'}: {p}" for f in files for p in f.problems)
    if incomplete:
        reasons.append(Reason("files-incomplete", Risk.MED, "; ".join(incomplete)))
    if inp.files_capped is True:
        detail = "the listing is past the files API's cap, so it never reads whole"
        reasons.append(Reason(FILES_CAPPED_CODE, Risk.HIGH, detail))
    lines = sum(f.lines for f in files)
    limit = inp.max_changed_lines
    if limit is None and inp.lines_optional is True:
        pass
    elif not _is_count(limit):
        reasons.append(
            Reason("lines-over", Risk.MED, f"limit unreadable: {_show(limit)}")
        )
    elif isinstance(limit, int) and lines > limit:
        reasons.append(Reason("lines-over", Risk.MED, f"{lines} > {limit}"))
    cap = inp.max_changed_files
    if cap is not None and not _is_count(cap):
        reasons.append(
            Reason("files-over", Risk.MED, f"limit unreadable: {_show(cap)}")
        )
    elif cap is not None and len(files) > cap:
        reasons.append(Reason("files-over", Risk.MED, f"{len(files)} > {cap}"))
    reasons.extend(_unread_patch_reasons(files, raw_files))
    return reasons


def blocking(lane: Any) -> Any:
    """The lane's open findings that hold the merge: `blocking_findings`, or
    every open finding when that is None."""
    count = getattr(lane, "blocking_findings", None)
    return getattr(lane, "open_findings", None) if count is None else count


def security_review_clean(raw_lanes: Any) -> bool:
    """Whether the security lane's review clears a `Floor.review` path: its
    one evidence entry is bound to the head, with no unbound reason, and
    counts no open finding at all, CRITICAL or below (the evidence does not
    tell IMPORTANT from SUGGESTION, so any open finding holds). Anything
    else, a missing or doubled entry included, holds."""
    lanes = _sequence(raw_lanes) or ()
    entries = [lane for lane in lanes if getattr(lane, "lane", None) == _HOLDING_LANE]
    if len(entries) != 1:
        return False
    lane = entries[0]
    total = getattr(lane, "open_findings", None)
    count = blocking(lane)
    return (
        getattr(lane, "bound", None) is True
        and getattr(lane, "unbound_reason", None) is None
        and _is_count(total)
        and total == 0
        and _is_count(count)
        and count == 0
    )


def _unbound_lane_reasons(
    name: str, lane: Any, finding_code: str, finding_severity: Risk
) -> list[Reason]:
    count = blocking(lane)
    unbound_reason = getattr(lane, "unbound_reason", None)
    bound = getattr(lane, "bound", None) is True
    parts: list[str] = [] if bound else ["not bound"]
    if isinstance(unbound_reason, str) and unbound_reason:
        parts.append(unbound_reason)
        if unbound_reason == RERUN_NOT_ALLOWED:
            parts.append(RERUN_NOT_ALLOWED_FIX)
    elif unbound_reason is not None:
        parts.append(f"unbound_reason {_show(unbound_reason)}")
    if bound and not _is_count(count):
        parts.append(f"open_findings {_show(count)}")
    reasons = [Reason(f"evidence-unbound:{name}", Risk.MED, ": ".join(parts))]
    if name == _HOLDING_LANE and _is_count(count) and count > 0:
        detail = f"{count} open, evidence unbound"
        reasons.append(Reason(finding_code, finding_severity, detail))
    return reasons


def _one_lane_reasons(
    name: str, finding_code: str, finding_severity: Risk, entries: list[Any]
) -> list[Reason]:
    if len(entries) != 1:
        detail = "missing" if not entries else "more than one evidence entry"
        return [Reason(f"evidence-unbound:{name}", Risk.MED, detail)]
    lane = entries[0]
    count = blocking(lane)
    unbound_reason = getattr(lane, "unbound_reason", None)
    bound = getattr(lane, "bound", None) is True
    if not bound or unbound_reason is not None or not _is_count(count):
        return _unbound_lane_reasons(name, lane, finding_code, finding_severity)
    total = getattr(lane, "open_findings", None)
    if name != _HOLDING_LANE:
        seen = total if _is_count(total) else count
        if isinstance(seen, int) and seen > 0:
            return [Reason(finding_code, Risk.MED, f"{seen} open, reported only")]
        return []
    reasons: list[Reason] = []
    if count > 0:
        reasons.append(Reason(finding_code, finding_severity, f"{count} open"))
    if _is_count(total) and total > count:
        detail = f"{total - count} open below CRITICAL, reported only"
        reasons.append(Reason(REPORTED_SECURITY_CODE, Risk.MED, detail))
    return reasons


def _lane_reasons(raw_lanes: Any) -> list[Reason]:
    lanes = _sequence(raw_lanes) or ()
    reasons: list[Reason] = []
    names = [getattr(lane, "lane", None) for lane in lanes]
    unknown = [
        _show(name) for name in names if not (isinstance(name, str) and name in LANES)
    ]
    if unknown:
        reasons.append(Reason("evidence-unbound:unknown", Risk.MED, ", ".join(unknown)))
    for name, (finding_code, finding_severity) in LANES.items():
        entries = [lane for lane in lanes if getattr(lane, "lane", None) == name]
        reasons.extend(_one_lane_reasons(name, finding_code, finding_severity, entries))
    return reasons


def _score(inp: RiskInput) -> RiskResult:
    raw_files = _sequence(inp.files)
    files = None if raw_files is None else [_check_file(f) for f in raw_files]
    checked, raws = files or [], list(raw_files or ())
    paths = _high_path_reasons(inp, checked, raws)
    skipped = [
        r
        for r in paths
        if (inp.path_holds is False and is_path_hold(r))
        or (inp.high_floor is False and r.code == _MANIFEST_CODE)
    ]
    reasons = [
        *_size_reasons(inp, files, raws),
        *_lane_reasons(inp.lanes),
        *(r for r in paths if r not in skipped),
        *_cost_reasons(inp, checked, raws),
        *_trust_gate_reasons(checked, raws),
    ]
    reasons.sort(key=lambda reason: (-reason.severity, reason.code))
    worst = max((reason.severity for reason in reasons), default=Risk.LOW)
    return RiskResult(Risk(worst), tuple(reasons), tuple(skipped))


def is_path_hold(reason: Reason) -> bool:
    """Whether `reason` holds for a changed path alone (`high-path:<glob>`,
    `review-path:<glob>`), which `merge.diff-check.path-holds` turns off. An
    unsafe or aliasing path (`high-path:**`) and the manifest review read
    more than the path, and stay."""
    return reason.code != UNSAFE_PATH_CODE and reason.code.startswith(
        ("high-path:", REVIEW_PATH_PREFIX)
    )


MERGEABLE_MED = frozenset(
    {
        "lines-over",
        "files-over",
        LANES["claude-review"][0],
        REPORTED_SECURITY_CODE,
        COST_FINDING_CODE,
    }
)
_MERGEABLE_MED_PREFIX = "no-patch:"
MEDIA_SUFFIXES = (
    ".png", ".jpg", ".jpeg", ".gif", ".webp", ".ico", ".bmp",
    ".woff", ".woff2", ".ttf", ".otf", ".pdf",
)  # fmt: skip
UNREVIEWED_PATCH_PREFIX = "unreviewed-patch:"


def holding(result: RiskResult) -> list[Reason]:
    """The reasons that refuse an unattended merge: every HIGH one, and each
    MED one outside `MERGEABLE_MED`, such as unbound review evidence or an
    unread file listing."""
    return [
        r
        for r in result.reasons
        if r.severity is not Risk.MED
        or not (r.code in MERGEABLE_MED or r.code.startswith(_MERGEABLE_MED_PREFIX))
    ]


FILES_CAPPED_CODE = "files-capped"
PERSON_CODES = frozenset(
    {
        LANES[_HOLDING_LANE][0],
        COST_CODE,
        SECRET_EXPOSURE_CODE,
        AGENT_SURFACE_CODE,
        PERMISSION_WIDENING_CODE,
        PRIVILEGED_TRIGGER_CODE,
        FILES_CAPPED_CODE,
    }
)
PERSON_PREFIXES = (
    TRUST_GATE_PREFIX,
    UNREVIEWED_PATCH_PREFIX,
)


def person_reasons(reasons: Iterable[Reason]) -> list[Reason]:
    """The reasons in `reasons` only a person clears (`PERSON_CODES`)."""
    return [
        r
        for r in reasons
        if r.code in PERSON_CODES or r.code.startswith(PERSON_PREFIXES)
    ]


def holds(result: RiskResult) -> bool:
    """Whether the score refuses an unattended merge (`holding`)."""
    return bool(holding(result))


def score(inp: RiskInput) -> RiskResult:
    """Never raises: input the scorer cannot read at all is HIGH, any path."""
    try:
        return _score(inp)
    except Exception as exc:
        detail = f"scorer could not read its input: {type(exc).__name__}"
        return RiskResult(Risk.HIGH, (Reason(UNSAFE_PATH_CODE, Risk.HIGH, detail),))
