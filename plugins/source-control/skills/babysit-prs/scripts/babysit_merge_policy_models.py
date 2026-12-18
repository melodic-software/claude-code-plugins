"""Pipeline config and issue-status models and constants for merge policy."""

from __future__ import annotations

import importlib
import sys
from dataclasses import dataclass
from types import ModuleType

import babysit_merge_settings as merge_settings
from diff_risk import Floor, FloorRows


def _p() -> ModuleType:
    return sys.modules.get("babysit_merge_policy") or importlib.import_module(
        "babysit_merge_policy"
    )


RISK_ESCALATION_MINUTES = 60


QUARANTINE_DAYS = 7


MAX_QUARANTINE_DAYS = 30


CONFIRM_WAIT_MINUTES = 55


MAX_CONFIRM_WAIT_MINUTES = 60


MAX_VERIFY_FAILS = 3


VERIFY_CAP_ATTEMPTS = 1


LATEST_PASS = "latest-pass"


SAME_CHANGE_CARRIES = "same-change-carries"


EARLIER_FAIL_SUPERSEDE_MODES = (LATEST_PASS, SAME_CHANGE_CARRIES)


QUEUE_EJECTION_INFRA_CAUSES = (
    "rate-limit",
    "read-floor",
    "verify-unreadable",
    "kill-switch",
    "lost-runner",
    "main-red",
)


@dataclass(frozen=True)
class PipelineConfig:
    """The merge config at one commit, `base_sha`. `rung` is "off" on any
    doubt; `error` names a pipeline-file parse error, which leaves every other
    key unread. The gate combines the base's with the default branch head's
    (`stricter_config`)."""

    @property
    def floor(self) -> Floor:
        return _p().floor_for(self.floor_paths)

    base_sha: str
    rung: str
    authority: str | None
    agent_identity: str | None
    max_changed_lines: int | None
    denied_paths: tuple[str, ...]
    loop_merge: str | None
    error: str | None = None
    notes: tuple[str, ...] = ()
    report_only: bool = False
    require_verifier_verdict: bool = False
    dependabot_mode: str = "off"
    dependabot_majors: str = "hold"
    high_path_floor: bool = False
    floor_paths: FloorRows = ()
    path_holds: bool = False
    pin_hold: bool = False
    vouch_provenance_hold: bool = False
    max_changed_files: int | None = None
    max_in_flight: int = 1
    max_queue_ejections: int = 2
    queue_ejection_infra_causes: tuple[str, ...] = QUEUE_EJECTION_INFRA_CAUSES
    risk_escalation_minutes: int = RISK_ESCALATION_MINUTES
    max_verify_fails: int = MAX_VERIFY_FAILS
    verify_cap_attempts: int = VERIFY_CAP_ATTEMPTS
    earlier_fail_supersede: str = LATEST_PASS
    check_inputs: tuple[str, ...] = ()
    head_check_inputs: tuple[str, ...] = ()
    adoption_idle_hours: int | None = None
    spec_from_body_apps: tuple[int, ...] = ()
    self_merging_apps: tuple[int, ...] = ()
    quarantine_days: int = QUARANTINE_DAYS
    confirm_wait_minutes: int = CONFIRM_WAIT_MINUTES
    lane_prs: str | None = None
    issue_holds: tuple[str, ...] = ()
    issue_status: IssueStatusConfig | None = None
    baseline_file: str | None = None
    synced_copy_apps: tuple[int, ...] = ()
    synced_copy_branch: str | None = None


HOLD_STATES = (
    "needs-human",
    "needs-owner-decision",
    "needs-reporter-info",
    "needs-spec",
)
SEAM_HOLD_LABELS = ("needs-owner-decision", "needs-reporter-info", "needs-spec")


READY_STATE = "agent-ready"
DEFAULT_HUMAN_GATED_LABEL = "needs-human"


@dataclass(frozen=True)
class IssueStatusConfig:
    """`models.issue-status` (`ISSUE_STATUS_KEY`): the field id, each option
    id with its state, each state's labels, and the collapse order. `error` names a malformed block, which
    `issue_status` refuses to read. `hold_states` and `ready_state` are the
    block's `hold-states` and `ready-state`, else `HOLD_STATES` and
    `READY_STATE`. `bot_setters` is the block's `bot-setters` (id, login)
    pairs, None when it has none. `unset_holds` are the hold labels that
    hold only while the Work status is unset, as the tracker seam's
    `hold_labels` do (`with_hold_roles`)."""

    field_id: int
    options: tuple[tuple[str, str], ...]
    labels: tuple[tuple[str, tuple[str, ...]], ...]
    order: tuple[str, ...]
    error: str | None = None
    hold_states: tuple[str, ...] = HOLD_STATES
    ready_state: str = READY_STATE
    bot_setters: tuple[tuple[int, str], ...] | None = None
    unset_holds: tuple[str, ...] = ()

    @property
    def unset_only_labels(self) -> tuple[str, ...]:
        """The labels that hold only while the Work status is unset: the
        mapped ones and `unset_holds`."""
        return (*(n for _, group in self.labels for n in group), *self.unset_holds)


ISSUE_STATUS_KEY = "models.issue-status"


# magic-id: allow GitHub platform github-actions[bot] user ID (https://docs.github.com/en/rest/users/users)
ACTIONS_BOT = (41898282, "github-actions[bot]")


STATUS_LANES_APP = "melodic-automation-lanes[bot]"


# The one App whose field values count for every state, read only from the
# operator's settings: https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/hook-config-delivery/README.md
LANES_APP_LOGIN = merge_settings.load().issue_status_app_login


LANE_PRS_MODES = ("native", "gate")


ISSUE_HOLDS_KEY = "activities.resolve-issue.applies-when.labels-absent"


MAX_QUEUE_EJECTIONS_LIMIT = 20


LOCAL_BABYSIT = "local-babysit"


PR_MERGE = "pr-merge"


DEPENDABOT_MODES = ("off", "report", "enforce")


DEPENDABOT_MAJORS = ("hold", "review")


MAJOR_HELD = "dependabot-major-held"


def enabled_authority(config: PipelineConfig) -> str | None:
    """The unattended authority the config enables, or None: local-babysit
    as named, or pr-merge (also the meaning of an absent authority) once an
    agent identity is set, since an unset identity leaves that path inert."""
    authority = config.authority or _p().PR_MERGE
    if authority == _p().LOCAL_BABYSIT or (
        authority == _p().PR_MERGE and config.agent_identity
    ):
        return authority
    return None


__all__ = (
    "RISK_ESCALATION_MINUTES",
    "QUARANTINE_DAYS",
    "MAX_QUARANTINE_DAYS",
    "CONFIRM_WAIT_MINUTES",
    "MAX_CONFIRM_WAIT_MINUTES",
    "MAX_VERIFY_FAILS",
    "VERIFY_CAP_ATTEMPTS",
    "LATEST_PASS",
    "SAME_CHANGE_CARRIES",
    "EARLIER_FAIL_SUPERSEDE_MODES",
    "QUEUE_EJECTION_INFRA_CAUSES",
    "PipelineConfig",
    "HOLD_STATES",
    "SEAM_HOLD_LABELS",
    "DEFAULT_HUMAN_GATED_LABEL",
    "READY_STATE",
    "IssueStatusConfig",
    "ISSUE_STATUS_KEY",
    "ACTIONS_BOT",
    "STATUS_LANES_APP",
    "LANES_APP_LOGIN",
    "LANE_PRS_MODES",
    "ISSUE_HOLDS_KEY",
    "MAX_QUEUE_EJECTIONS_LIMIT",
    "LOCAL_BABYSIT",
    "PR_MERGE",
    "DEPENDABOT_MODES",
    "DEPENDABOT_MAJORS",
    "MAJOR_HELD",
    "enabled_authority",
)
