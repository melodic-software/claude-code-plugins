#!/usr/bin/env python3
"""Policy for the unattended merge path of the babysit merge gate.

The readers here answer whether `babysit_merge.py --unattended` may merge in one
repository: the pipeline config at the base SHA, the effective rung, the kill
switch, the human-set rung cap, the demotion record, the agent identity, a pull
request's eligibility, and whether an earlier unattended merge is still in
flight. Every reader fails closed: an unreadable or unexpected answer is off,
refuse or not clear, never permissive.

`assess()` composes the readers for one pull request in the wiring order and
is what `babysit_merge.py --unattended` builds its decision on; it takes the
post-merge check as a callable, because that module depends on this one.
`resolve()` reads only the config, for the plain `--merge` refusal of the
agent identity.

`self_logins`, wherever a reader takes it, names only lane or bot self
identities. Every login in it is non-human, as the Design's "Human" definition
says, so a caller that passed the operator's own login would make the operator
non-human for opt-in, trust-hold removals and demotion clears.
"""

from __future__ import annotations

from datetime import timedelta

# BEGIN merge-hold-labels MERGE_HOLD_LABELS: https://github.com/melodic-software/claude-code-plugins/blob/main/lib/merge-hold-labels.json
MERGE_HOLD_LABELS = (
    "do-not-merge",
    "pr-verify-failed",
    "security: outside-actor",
)
# END merge-hold-labels MERGE_HOLD_LABELS: https://github.com/melodic-software/claude-code-plugins/blob/main/scripts/sync-hold-floor.py


GREEN_SPAN = timedelta(days=7)


GREEN_SPANS = 53


LIFT_PULL = (
    "number merged mergedAt baseRefName stack{baseRefName} headRefOid mergeCommit{oid} "
    "repository{nameWithOwner} comments(first:100){pageInfo{hasNextPage} "
    "nodes{author{__typename login} body createdAt lastEditedAt}}"
)


def _lift_query(with_pull: bool) -> str:
    """The pull requests that reference a record (its first 100
    cross-references) and its first 100 comments, and with `with_pull` the
    pull request `$p` too."""
    references = (
        "issue(number:$n){timelineItems(itemTypes:[CROSS_REFERENCED_EVENT],first:100){"
        "pageInfo{hasNextPage} nodes{... on CrossReferencedEvent{referencedAt "
        "actor{__typename login} source{"
        "__typename ... on PullRequest{" + LIFT_PULL + "}}}}} "
        "comments(first:100){pageInfo{hasNextPage} "
        "nodes{author{__typename login} body lastEditedAt}}}"
    )
    pull = " pullRequest(number:$p){" + LIFT_PULL + "}" if with_pull else ""
    return (
        "query PolicyRecordLift($o:String!,$r:String!,$n:Int!"
        + (",$p:Int!" if with_pull else "")
        + "){repository(owner:$o,name:$r){"
        + references
        + pull
        + "}}"
    )


# BEGIN carry-refuses CARRY_REFUSES: https://github.com/melodic-software/claude-code-plugins/blob/main/lib/carry-refuses.json
CARRY_REFUSES: tuple[str, ...] = (
    ".github/workflows/**",
    ".github/actions/**",
    ".github/scripts/**",
    ".github/standards/**",
    "docs/conventions/pr-pipeline/**",
    "scripts/**",
    "lib/**",
    "plugins/source-control/skills/babysit-prs/scripts/**",
    "plugins/performance/scripts/**",
    "plugins/harness-ops/skills/inventory/scripts/**",
    "plugins/ai-briefing/skills/generate/scripts/**",
    "plugins/harness-config/skills/audit-permission-state/scripts/**",
    "plugins/knowledge/skills/course-digest/scripts/**",
    "plugins/knowledge/skills/video-digest/scripts/**",
    "plugins/skill-quality/scripts/**",
    "plugins/source-control/scripts/**",
    "plugins/testing/skills/check-visual-parity/scripts/**",
    "plugins/testing/skills/run-e2e/scripts/**",
    "plugins/testing/scripts/**",
    ".github/recurring-schedule.json",
    "docs/upstream/**",
    "plugins/evals/skills/validate/scripts/**",
    "plugins/evals/skills/plugin-eval/scripts/**",
    "plugins/testing/evals/browser-probe/**",
    "plugins/work-items/scripts/**",
    "plugins/work-items/tools/work-item-tracker/**",
    "plugins/harness-ops/skills/changelog/scripts/**",
    "plugins/instruction-placement/scripts/**",
    "plugins/app-control/scripts/**",
    "plugins/formal-verification/scripts/**",
    "plugins/formal-verification/lib/**",
    "plugins/formal-verification/defaults.json",
    "plugins/formal-verification/schemas/**",
    "plugins/code-metrics/scripts/**",
    "plugins/code-metrics/skills/audit/scripts/**",
    "plugins/work-items/skills/triage/scripts/**",
    "plugins/work-items/skills/triage/schemas/**",
    "plugins/guardrails/git-hooks/reference-verify.sh",
    "plugins/bash-format/git-hooks/lint-full.sh",
    "plugins/code-tidying/git-hooks/comment-lint-ci.sh",
)
# END carry-refuses CARRY_REFUSES: https://github.com/melodic-software/claude-code-plugins/blob/main/scripts/sync-hold-floor.py


import babysit_dependabot as dependabot  # noqa: E402, F401
import babysit_merge_policy_adoption as _adoption  # noqa: E402
import babysit_merge_policy_assess as _assess  # noqa: E402
import babysit_merge_policy_carry as _carry  # noqa: E402
import babysit_merge_policy_config as _config  # noqa: E402
import babysit_merge_policy_config_read as _config_read  # noqa: E402
import babysit_merge_policy_controls as _controls  # noqa: E402
import babysit_merge_policy_cost as _cost  # noqa: E402
import babysit_merge_policy_demotion as _demotion  # noqa: E402
import babysit_merge_policy_dependabot as _dependabot  # noqa: E402
import babysit_merge_policy_dependabot_files as _dependabot_files  # noqa: E402
import babysit_merge_policy_diff as _diff  # noqa: E402
import babysit_merge_policy_eligibility as _eligibility  # noqa: E402
import babysit_merge_policy_files as _files  # noqa: E402
import babysit_merge_policy_gh as _gh  # noqa: E402
import babysit_merge_policy_green_main as _green_main  # noqa: E402
import babysit_merge_policy_history as _history  # noqa: E402
import babysit_merge_policy_issue_status as _issue_status  # noqa: E402
import babysit_merge_policy_lane as _lane  # noqa: E402
import babysit_merge_policy_lift as _lift_mod  # noqa: E402
import babysit_merge_policy_lifters as _lifters  # noqa: E402
import babysit_merge_policy_models as _models  # noqa: E402
import babysit_merge_policy_notices as _notices  # noqa: E402
import babysit_merge_policy_queue as _queue  # noqa: E402
import babysit_merge_policy_room as _room  # noqa: E402
import babysit_merge_policy_shared as _shared  # noqa: E402
import babysit_merge_policy_standards as _standards  # noqa: E402
import babysit_merge_policy_types as _types  # noqa: E402
import babysit_merge_policy_vouch as _vouch  # noqa: E402
import babysit_merge_policy_yaml as _yaml  # noqa: E402
import babysit_merge_settings as merge_settings  # noqa: E402, F401
import babysit_repo_config as repo_config  # noqa: E402, F401
import babysit_run_cache as run_cache  # noqa: E402, F401
import babysit_tracker_binding as tracker_binding  # noqa: E402, F401
import babysit_whole_review as whole_review  # noqa: E402, F401
from diff_risk import ChangedFile, floor_for  # noqa: E402, F401

_SLICES = (
    _types,
    _models,
    _yaml,
    _gh,
    _config_read,
    _config,
    _controls,
    _demotion,
    _green_main,
    _lift_mod,
    _issue_status,
    _vouch,
    _eligibility,
    _notices,
    _diff,
    _carry,
    _lifters,
    _cost,
    _standards,
    _adoption,
    _lane,
    _dependabot_files,
    _dependabot,
    _queue,
    _history,
    _files,
    _shared,
    _assess,
    _room,
)

for _slice in _SLICES:
    for _name in _slice.__all__:
        globals()[_name] = getattr(_slice, _name)
