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

import babysit_dependabot
import babysit_merge_settings
import babysit_repo_config
import babysit_run_cache
import babysit_tracker_binding
import babysit_whole_review
from babysit_merge_holds_cli import MERGE_HOLDS as MERGE_HOLDS
from babysit_merge_holds_cli import merge_holds_eval as merge_holds_eval
from babysit_merge_policy_adoption import ACTIVITY_EVENTS as ACTIVITY_EVENTS
from babysit_merge_policy_adoption import FRESH_REFUSALS as FRESH_REFUSALS
from babysit_merge_policy_adoption import REQUEUE_ADOPTION as REQUEUE_ADOPTION
from babysit_merge_policy_adoption import _head_committed as _head_committed
from babysit_merge_policy_adoption import _head_last_seen as _head_last_seen
from babysit_merge_policy_adoption import _untrusted_hold as _untrusted_hold
from babysit_merge_policy_adoption import adoption_refusal as adoption_refusal
from babysit_merge_policy_adoption import ejected_enqueue as ejected_enqueue
from babysit_merge_policy_adoption import lane_queued_at_head as lane_queued_at_head
from babysit_merge_policy_adoption import lane_toggled_at_head as lane_toggled_at_head
from babysit_merge_policy_adoption import requeued_by_person as requeued_by_person
from babysit_merge_policy_adoption import trusted_activity as trusted_activity
from babysit_merge_policy_assess import (
    assess as assess,
)
from babysit_merge_policy_carry import _BASE_TIPS as _BASE_TIPS
from babysit_merge_policy_carry import MAIN_TIP_ENV as MAIN_TIP_ENV
from babysit_merge_policy_carry import _cap_diffs as _cap_diffs
from babysit_merge_policy_carry import _compare as _compare
from babysit_merge_policy_carry import _whole_commits as _whole_commits
from babysit_merge_policy_carry import approval_carry as approval_carry
from babysit_merge_policy_carry import auto_dismissed as auto_dismissed
from babysit_merge_policy_carry import base_parents as base_parents
from babysit_merge_policy_carry import base_tip as base_tip
from babysit_merge_policy_carry import base_tips_remembered as base_tips_remembered
from babysit_merge_policy_carry import carry_base_tip as carry_base_tip
from babysit_merge_policy_carry import listed_tip as listed_tip
from babysit_merge_policy_carry import passed_main_tip as passed_main_tip
from babysit_merge_policy_carry import remembered_base_tip as remembered_base_tip
from babysit_merge_policy_carry import ungated_since as ungated_since
from babysit_merge_policy_config import AUTHORITY_CONFLICT as AUTHORITY_CONFLICT
from babysit_merge_policy_config import AUTHORITY_DIFFERS as AUTHORITY_DIFFERS
from babysit_merge_policy_config import BASE_KEPT_FIELDS as BASE_KEPT_FIELDS
from babysit_merge_policy_config import CONFIG_AT_SECTION as CONFIG_AT_SECTION
from babysit_merge_policy_config import (
    DEFAULT_BRANCH_CONFIG_SECTION as DEFAULT_BRANCH_CONFIG_SECTION,
)
from babysit_merge_policy_config import SHARED_HEAD_CONFIGS as SHARED_HEAD_CONFIGS
from babysit_merge_policy_config import EffectiveRung as EffectiveRung
from babysit_merge_policy_config import _cached_config as _cached_config
from babysit_merge_policy_config import _cached_issue_status as _cached_issue_status
from babysit_merge_policy_config import _cap as _cap
from babysit_merge_policy_config import _default_branch_config as _default_branch_config
from babysit_merge_policy_config import _union as _union
from babysit_merge_policy_config import _vouch_bot_hold as _vouch_bot_hold
from babysit_merge_policy_config import config_at as config_at
from babysit_merge_policy_config import effective_rung as effective_rung
from babysit_merge_policy_config import lane_identity as lane_identity
from babysit_merge_policy_config import pin_holds as pin_holds
from babysit_merge_policy_config import rung_code as rung_code
from babysit_merge_policy_config import stricter_config as stricter_config
from babysit_merge_policy_config import vouch_provenance_holds as vouch_provenance_holds
from babysit_merge_policy_config import with_default_branch as with_default_branch
from babysit_merge_policy_config_read import (
    _CONFIG_CONCERN_KEYS as _CONFIG_CONCERN_KEYS,
)
from babysit_merge_policy_config_read import CONFIG_FIELDS as CONFIG_FIELDS
from babysit_merge_policy_config_read import ConfigField as ConfigField
from babysit_merge_policy_config_read import _file_at as _file_at
from babysit_merge_policy_config_read import _resolve_loop_merge as _resolve_loop_merge
from babysit_merge_policy_config_read import _team_loop_merge as _team_loop_merge
from babysit_merge_policy_config_read import identity_keys as identity_keys
from babysit_merge_policy_config_read import read_config_at as read_config_at
from babysit_merge_policy_controls import (
    LANE_KILL_SWITCH_PROCEED as LANE_KILL_SWITCH_PROCEED,
)
from babysit_merge_policy_controls import Identity as Identity
from babysit_merge_policy_controls import KillSwitch as KillSwitch
from babysit_merge_policy_controls import RungCap as RungCap
from babysit_merge_policy_controls import _variable as _variable
from babysit_merge_policy_controls import _variables_readable as _variables_readable
from babysit_merge_policy_controls import credential_refusal as credential_refusal
from babysit_merge_policy_controls import kill_switch as kill_switch
from babysit_merge_policy_controls import read_acting_login as read_acting_login
from babysit_merge_policy_controls import read_kill_switch as read_kill_switch
from babysit_merge_policy_controls import read_rung_cap as read_rung_cap
from babysit_merge_policy_controls import resolve_identity as resolve_identity
from babysit_merge_policy_controls import rung_cap as rung_cap
from babysit_merge_policy_cost import LANE_CLASS as LANE_CLASS
from babysit_merge_policy_cost import _base_refusal as _base_refusal
from babysit_merge_policy_cost import _carries as _carries
from babysit_merge_policy_cost import _denied_path_refusal as _denied_path_refusal
from babysit_merge_policy_cost import _foreign_refusal as _foreign_refusal
from babysit_merge_policy_cost import _is_fork as _is_fork
from babysit_merge_policy_cost import cost_decision as cost_decision
from babysit_merge_policy_cost import path_lifters as path_lifters
from babysit_merge_policy_demotion import DEMOTION_BATCH as DEMOTION_BATCH
from babysit_merge_policy_demotion import DEMOTION_FIELDS as DEMOTION_FIELDS
from babysit_merge_policy_demotion import DEMOTION_RECORD as DEMOTION_RECORD
from babysit_merge_policy_demotion import ISSUES_BY_AUTHOR as ISSUES_BY_AUTHOR
from babysit_merge_policy_demotion import Demotion as Demotion
from babysit_merge_policy_demotion import _candidate_issues as _candidate_issues
from babysit_merge_policy_demotion import _demotion_records as _demotion_records
from babysit_merge_policy_demotion import _edits_refusal as _edits_refusal
from babysit_merge_policy_demotion import _record_hold as _record_hold
from babysit_merge_policy_demotion import liftable_record as liftable_record
from babysit_merge_policy_demotion import parse_record_marker as parse_record_marker
from babysit_merge_policy_demotion import read_demotion as read_demotion
from babysit_merge_policy_demotion import record_marker as record_marker
from babysit_merge_policy_demotion import red_main_record as red_main_record
from babysit_merge_policy_dependabot import _ci_status as _ci_status
from babysit_merge_policy_dependabot import _commit_files as _commit_files
from babysit_merge_policy_dependabot import _registry_json as _registry_json
from babysit_merge_policy_dependabot import (
    dependabot_eligibility as dependabot_eligibility,
)
from babysit_merge_policy_dependabot_files import ACTIONS_APP_ID as ACTIONS_APP_ID
from babysit_merge_policy_dependabot_files import (
    COMMIT_FILES_LIMIT as COMMIT_FILES_LIMIT,
)
from babysit_merge_policy_dependabot_files import DEPENDABOT_CONFIG as DEPENDABOT_CONFIG
from babysit_merge_policy_dependabot_files import FIX_TREE as FIX_TREE
from babysit_merge_policy_dependabot_files import GATE_ALIAS as GATE_ALIAS
from babysit_merge_policy_dependabot_files import GATE_CHECK as GATE_CHECK
from babysit_merge_policy_dependabot_files import GATE_NAMES as GATE_NAMES
from babysit_merge_policy_dependabot_files import _cdn_paths as _cdn_paths
from babysit_merge_policy_dependabot_files import (
    _dependabot_config as _dependabot_config,
)
from babysit_merge_policy_dependabot_files import (
    _dependabot_content as _dependabot_content,
)
from babysit_merge_policy_dependabot_files import (
    _dependabot_main_sha as _dependabot_main_sha,
)
from babysit_merge_policy_dependabot_files import (
    _dependabot_policies as _dependabot_policies,
)
from babysit_merge_policy_dependabot_files import (
    _dependabot_policy as _dependabot_policy,
)
from babysit_merge_policy_dependabot_files import (
    _dependabot_pushes as _dependabot_pushes,
)
from babysit_merge_policy_dependabot_files import (
    _fix_commit_refusal as _fix_commit_refusal,
)
from babysit_merge_policy_dependabot_files import _raw_at as _raw_at
from babysit_merge_policy_dependabot_files import _review_only as _review_only
from babysit_merge_policy_dependabot_files import gate_entries as gate_entries
from babysit_merge_policy_dependabot_files import (
    is_dependabot_pull_request as is_dependabot_pull_request,
)
from babysit_merge_policy_diff import COMPARE_FILES as COMPARE_FILES
from babysit_merge_policy_diff import base_merge_carry as base_merge_carry
from babysit_merge_policy_diff import base_merges_only as base_merges_only
from babysit_merge_policy_diff import diff_covers as diff_covers
from babysit_merge_policy_diff import diff_files as diff_files
from babysit_merge_policy_diff import exact_base_carry as exact_base_carry
from babysit_merge_policy_diff import merged_parents as merged_parents
from babysit_merge_policy_diff import needs_diff as needs_diff
from babysit_merge_policy_diff import same_net_change as same_net_change
from babysit_merge_policy_eligibility import ELIGIBILITY as ELIGIBILITY
from babysit_merge_policy_eligibility import REFS_ISSUE as REFS_ISSUE
from babysit_merge_policy_eligibility import REFS_NOT_AN_ISSUE as REFS_NOT_AN_ISSUE
from babysit_merge_policy_eligibility import REFS_NOT_PLAIN as REFS_NOT_PLAIN
from babysit_merge_policy_eligibility import REFS_SEVERAL as REFS_SEVERAL
from babysit_merge_policy_eligibility import Eligibility as Eligibility
from babysit_merge_policy_eligibility import _closing_issue as _closing_issue
from babysit_merge_policy_eligibility import _linked_issue as _linked_issue
from babysit_merge_policy_eligibility import eligibility as eligibility
from babysit_merge_policy_eligibility import no_issue_here as no_issue_here
from babysit_merge_policy_eligibility import refs_issue as refs_issue
from babysit_merge_policy_files import _TEXT_AT as _TEXT_AT
from babysit_merge_policy_files import EMPTY_TREE as EMPTY_TREE
from babysit_merge_policy_files import FILES_API_CAP as FILES_API_CAP
from babysit_merge_policy_files import MODEL_APP_OWN as MODEL_APP_OWN
from babysit_merge_policy_files import WEB_FLOW_ID as WEB_FLOW_ID
from babysit_merge_policy_files import _changed_files as _changed_files
from babysit_merge_policy_files import _diff_read as _diff_read
from babysit_merge_policy_files import _own_commit as _own_commit
from babysit_merge_policy_files import _text_at as _text_at
from babysit_merge_policy_files import _tree_entries as _tree_entries
from babysit_merge_policy_files import _tree_modes as _tree_modes
from babysit_merge_policy_files import author_reviewed_paths as author_reviewed_paths
from babysit_merge_policy_files import called_texts as called_texts
from babysit_merge_policy_files import changed_files as changed_files
from babysit_merge_policy_files import files_capped as files_capped
from babysit_merge_policy_files import foreign_paths as foreign_paths
from babysit_merge_policy_files import own_paths as own_paths
from babysit_merge_policy_files import with_contents as with_contents
from babysit_merge_policy_gh import DEFAULT_BRANCH_ENV as DEFAULT_BRANCH_ENV
from babysit_merge_policy_gh import DEFAULT_BRANCH_SECTION as DEFAULT_BRANCH_SECTION
from babysit_merge_policy_gh import MAX_IN_FLIGHT_SECTION as MAX_IN_FLIGHT_SECTION
from babysit_merge_policy_gh import SHARED_DEFAULT_BRANCHES as SHARED_DEFAULT_BRANCHES
from babysit_merge_policy_gh import Permission as Permission
from babysit_merge_policy_gh import _default_branch as _default_branch
from babysit_merge_policy_gh import _default_branch_head as _default_branch_head
from babysit_merge_policy_gh import _get as _get
from babysit_merge_policy_gh import _get_pages as _get_pages
from babysit_merge_policy_gh import _gh_api as _gh_api
from babysit_merge_policy_gh import _graphql as _graphql
from babysit_merge_policy_gh import _has_next_page as _has_next_page
from babysit_merge_policy_gh import _login_key as _login_key
from babysit_merge_policy_gh import _paginated as _paginated
from babysit_merge_policy_gh import _pull_request_shaped as _pull_request_shaped
from babysit_merge_policy_gh import _rest_actor as _rest_actor
from babysit_merge_policy_gh import _run_max_in_flight as _run_max_in_flight
from babysit_merge_policy_gh import _split_repo as _split_repo
from babysit_merge_policy_gh import _stamp as _stamp
from babysit_merge_policy_gh import _time as _time
from babysit_merge_policy_gh import cached_pull_request as cached_pull_request
from babysit_merge_policy_gh import flatten_paginated_items as flatten_paginated_items
from babysit_merge_policy_gh import gh_api_with_headers as gh_api_with_headers
from babysit_merge_policy_gh import gh_capture as gh_capture
from babysit_merge_policy_gh import gh_http_status as gh_http_status
from babysit_merge_policy_gh import gh_timeout_seconds as gh_timeout_seconds
from babysit_merge_policy_gh import is_human as is_human
from babysit_merge_policy_gh import is_owner_repo_pair as is_owner_repo_pair
from babysit_merge_policy_gh import names_nothing as names_nothing
from babysit_merge_policy_gh import permission_reader as permission_reader
from babysit_merge_policy_gh import pull_request as pull_request
from babysit_merge_policy_gh import (
    pull_request_commits_once as pull_request_commits_once,
)
from babysit_merge_policy_gh import (
    record_pull_request_total as record_pull_request_total,
)
from babysit_merge_policy_gh import run_command as run_command
from babysit_merge_policy_gh import single_attempt as single_attempt
from babysit_merge_policy_green_main import _RECOVERY_KEY as _RECOVERY_KEY
from babysit_merge_policy_green_main import GREEN_CELL_PAGES as GREEN_CELL_PAGES
from babysit_merge_policy_green_main import GREEN_EVENTS as GREEN_EVENTS
from babysit_merge_policy_green_main import GREEN_GRID as GREEN_GRID
from babysit_merge_policy_green_main import GREEN_PAGES as GREEN_PAGES
from babysit_merge_policy_green_main import GREEN_RUNS as GREEN_RUNS
from babysit_merge_policy_green_main import LISTED_MARGIN as LISTED_MARGIN
from babysit_merge_policy_green_main import RECOVERABLE_HOLDS as RECOVERABLE_HOLDS
from babysit_merge_policy_green_main import RECOVERIES_ENV as RECOVERIES_ENV
from babysit_merge_policy_green_main import RECOVERIES_VERSION as RECOVERIES_VERSION
from babysit_merge_policy_green_main import RECOVERIES_WRITE_ENV as RECOVERIES_WRITE_ENV
from babysit_merge_policy_green_main import _carried_recoveries as _carried_recoveries
from babysit_merge_policy_green_main import _GreenMain as _GreenMain
from babysit_merge_policy_green_main import _read_back_holds as _read_back_holds
from babysit_merge_policy_green_main import _recovered_at as _recovered_at
from babysit_merge_policy_green_main import _recovery_key as _recovery_key
from babysit_merge_policy_green_main import _save_recoveries as _save_recoveries
from babysit_merge_policy_green_main import _writes_recoveries as _writes_recoveries
from babysit_merge_policy_history import _BLOCK_SCALAR as _BLOCK_SCALAR
from babysit_merge_policy_history import _FOREIGN as _FOREIGN
from babysit_merge_policy_history import _STARTS_NODE as _STARTS_NODE
from babysit_merge_policy_history import CHECK_CODE_EXCLUDES as CHECK_CODE_EXCLUDES
from babysit_merge_policy_history import CHECK_CODE_PATHS as CHECK_CODE_PATHS
from babysit_merge_policy_history import CHECK_CODE_ROOT as CHECK_CODE_ROOT
from babysit_merge_policy_history import CHECK_CODE_YAML as CHECK_CODE_YAML
from babysit_merge_policy_history import CONFIG_CHECKOUT_ENV as CONFIG_CHECKOUT_ENV
from babysit_merge_policy_history import CONFIG_HISTORY_LIMIT as CONFIG_HISTORY_LIMIT
from babysit_merge_policy_history import CONFIG_HISTORY_PAGES as CONFIG_HISTORY_PAGES
from babysit_merge_policy_history import HISTORY_GIT_ENV as HISTORY_GIT_ENV
from babysit_merge_policy_history import (
    STANDARDS_CHECKOUT_ENV as STANDARDS_CHECKOUT_ENV,
)
from babysit_merge_policy_history import _api_history as _api_history
from babysit_merge_policy_history import _clones_holding as _clones_holding
from babysit_merge_policy_history import _config_checkout as _config_checkout
from babysit_merge_policy_history import _full_history_root as _full_history_root
from babysit_merge_policy_history import _git as _git
from babysit_merge_policy_history import _git_file_at as _git_file_at
from babysit_merge_policy_history import _git_show as _git_show
from babysit_merge_policy_history import _history_checkouts as _history_checkouts
from babysit_merge_policy_history import _local_history as _local_history
from babysit_merge_policy_history import _opens_quote as _opens_quote
from babysit_merge_policy_history import _yaml_meaning as _yaml_meaning
from babysit_merge_policy_history import check_code_unchanged as check_code_unchanged
from babysit_merge_policy_history import checkout_file_at as checkout_file_at
from babysit_merge_policy_history import checkout_lacks as checkout_lacks
from babysit_merge_policy_history import enabled_since as enabled_since
from babysit_merge_policy_history import merged_since_floor as merged_since_floor
from babysit_merge_policy_history import pulumi_dirs_at as pulumi_dirs_at
from babysit_merge_policy_issue_status import FIELD_API_VERSION as FIELD_API_VERSION
from babysit_merge_policy_issue_status import FIELD_EVENT_WINDOW as FIELD_EVENT_WINDOW
from babysit_merge_policy_issue_status import FIELD_VALUE_PAGE as FIELD_VALUE_PAGE
from babysit_merge_policy_issue_status import ISSUE_STATUS_QUERY as ISSUE_STATUS_QUERY
from babysit_merge_policy_issue_status import UNTRUSTED as UNTRUSTED
from babysit_merge_policy_issue_status import IssueStatusReader as IssueStatusReader
from babysit_merge_policy_issue_status import _label_names as _label_names
from babysit_merge_policy_issue_status import _label_provenance as _label_provenance
from babysit_merge_policy_issue_status import _timeline as _timeline
from babysit_merge_policy_issue_status import _untrusted as _untrusted
from babysit_merge_policy_issue_status import (
    _untrusted_removed_by_non_human as _untrusted_removed_by_non_human,
)
from babysit_merge_policy_issue_status import hold_role_names as hold_role_names
from babysit_merge_policy_issue_status import issue_hold_labels as issue_hold_labels
from babysit_merge_policy_issue_status import issue_hold_refusal as issue_hold_refusal
from babysit_merge_policy_issue_status import issue_status as issue_status
from babysit_merge_policy_issue_status import issue_status_clear as issue_status_clear
from babysit_merge_policy_issue_status import issue_status_reader as issue_status_reader
from babysit_merge_policy_issue_status import (
    issue_status_set_since as issue_status_set_since,
)
from babysit_merge_policy_issue_status import issue_status_write as issue_status_write
from babysit_merge_policy_issue_status import seam_unset_holds as seam_unset_holds
from babysit_merge_policy_issue_status import status_bot_setters as status_bot_setters
from babysit_merge_policy_issue_status import status_label_names as status_label_names
from babysit_merge_policy_issue_status import trust_refusal as trust_refusal
from babysit_merge_policy_issue_status import with_hold_roles as with_hold_roles
from babysit_merge_policy_lane import _discussion as _discussion
from babysit_merge_policy_lane import _people_discussion as _people_discussion
from babysit_merge_policy_lane import _quiet_since as _quiet_since
from babysit_merge_policy_lane import lane_eligibility as lane_eligibility
from babysit_merge_policy_lane import recheck_lane_issue as recheck_lane_issue
from babysit_merge_policy_lift import ACK_PATH as ACK_PATH
from babysit_merge_policy_lift import ACK_ROW as ACK_ROW
from babysit_merge_policy_lift import CANARY_RUNS as CANARY_RUNS
from babysit_merge_policy_lift import LIFT_BLOCK as LIFT_BLOCK
from babysit_merge_policy_lift import LIFT_BLOCK_LIMIT as LIFT_BLOCK_LIMIT
from babysit_merge_policy_lift import LIFT_EVIDENCE as LIFT_EVIDENCE
from babysit_merge_policy_lift import LIFT_HASH as LIFT_HASH
from babysit_merge_policy_lift import PIN_LINE as PIN_LINE
from babysit_merge_policy_lift import RECORD_CULPRIT as RECORD_CULPRIT
from babysit_merge_policy_lift import RECORD_PULL as RECORD_PULL
from babysit_merge_policy_lift import Lift as Lift
from babysit_merge_policy_lift import _acknowledged as _acknowledged
from babysit_merge_policy_lift import _acknowledged_since as _acknowledged_since
from babysit_merge_policy_lift import _canary_green_at as _canary_green_at
from babysit_merge_policy_lift import _content_present as _content_present
from babysit_merge_policy_lift import _filer_bodies as _filer_bodies
from babysit_merge_policy_lift import _lift as _lift
from babysit_merge_policy_lift import _lifted_at as _lifted_at
from babysit_merge_policy_lift import _line_counts as _line_counts
from babysit_merge_policy_lift import lift_block as lift_block
from babysit_merge_policy_lift import lift_evidence as lift_evidence
from babysit_merge_policy_lift import line_hash as line_hash
from babysit_merge_policy_lift import read_lift_block as read_lift_block
from babysit_merge_policy_lifters import carried_lifters as carried_lifters
from babysit_merge_policy_lifters import lifts_of as lifts_of
from babysit_merge_policy_models import ACTIONS_BOT as ACTIONS_BOT
from babysit_merge_policy_models import CONFIRM_WAIT_MINUTES as CONFIRM_WAIT_MINUTES
from babysit_merge_policy_models import (
    DEFAULT_HUMAN_GATED_LABEL as DEFAULT_HUMAN_GATED_LABEL,
)
from babysit_merge_policy_models import DEPENDABOT_MAJORS as DEPENDABOT_MAJORS
from babysit_merge_policy_models import DEPENDABOT_MODES as DEPENDABOT_MODES
from babysit_merge_policy_models import (
    EARLIER_FAIL_SUPERSEDE_MODES as EARLIER_FAIL_SUPERSEDE_MODES,
)
from babysit_merge_policy_models import HOLD_STATES as HOLD_STATES
from babysit_merge_policy_models import ISSUE_HOLDS_KEY as ISSUE_HOLDS_KEY
from babysit_merge_policy_models import ISSUE_STATUS_KEY as ISSUE_STATUS_KEY
from babysit_merge_policy_models import LANE_PRS_MODES as LANE_PRS_MODES
from babysit_merge_policy_models import LANES_APP_LOGIN as LANES_APP_LOGIN
from babysit_merge_policy_models import LATEST_PASS as LATEST_PASS
from babysit_merge_policy_models import LOCAL_BABYSIT as LOCAL_BABYSIT
from babysit_merge_policy_models import MAJOR_HELD as MAJOR_HELD
from babysit_merge_policy_models import (
    MAX_CONFIRM_WAIT_MINUTES as MAX_CONFIRM_WAIT_MINUTES,
)
from babysit_merge_policy_models import MAX_QUARANTINE_DAYS as MAX_QUARANTINE_DAYS
from babysit_merge_policy_models import (
    MAX_QUEUE_EJECTIONS_LIMIT as MAX_QUEUE_EJECTIONS_LIMIT,
)
from babysit_merge_policy_models import MAX_VERIFY_FAILS as MAX_VERIFY_FAILS
from babysit_merge_policy_models import PR_MERGE as PR_MERGE
from babysit_merge_policy_models import QUARANTINE_DAYS as QUARANTINE_DAYS
from babysit_merge_policy_models import (
    QUEUE_EJECTION_INFRA_CAUSES as QUEUE_EJECTION_INFRA_CAUSES,
)
from babysit_merge_policy_models import READY_STATE as READY_STATE
from babysit_merge_policy_models import (
    RISK_ESCALATION_MINUTES as RISK_ESCALATION_MINUTES,
)
from babysit_merge_policy_models import SAME_CHANGE_CARRIES as SAME_CHANGE_CARRIES
from babysit_merge_policy_models import SEAM_HOLD_LABELS as SEAM_HOLD_LABELS
from babysit_merge_policy_models import STATUS_LANES_APP as STATUS_LANES_APP
from babysit_merge_policy_models import VERIFY_CAP_ATTEMPTS as VERIFY_CAP_ATTEMPTS
from babysit_merge_policy_models import IssueStatusConfig as IssueStatusConfig
from babysit_merge_policy_models import PipelineConfig as PipelineConfig
from babysit_merge_policy_models import enabled_authority as enabled_authority
from babysit_merge_policy_notices import ACTIONS_TOKEN_ENV as ACTIONS_TOKEN_ENV
from babysit_merge_policy_notices import ACTIVITY_PAGES as ACTIVITY_PAGES
from babysit_merge_policy_notices import BASE_BRANCH as BASE_BRANCH
from babysit_merge_policy_notices import COMMENT_EDITED as COMMENT_EDITED
from babysit_merge_policy_notices import DECISION_ROW as DECISION_ROW
from babysit_merge_policy_notices import HTML_COMMENT as HTML_COMMENT
from babysit_merge_policy_notices import REVIEW_LANES as REVIEW_LANES
from babysit_merge_policy_notices import _lane_change_in as _lane_change_in
from babysit_merge_policy_notices import _noticed_head as _noticed_head
from babysit_merge_policy_notices import branch_activity as branch_activity
from babysit_merge_policy_notices import cost_notices as cost_notices
from babysit_merge_policy_notices import decided_head as decided_head
from babysit_merge_policy_notices import decision_gaps as decision_gaps
from babysit_merge_policy_notices import lane_change as lane_change
from babysit_merge_policy_notices import names_pull as names_pull
from babysit_merge_policy_notices import unran_head as unran_head
from babysit_merge_policy_queue import ENTRY_HOLD_QUERY as ENTRY_HOLD_QUERY
from babysit_merge_policy_queue import MERGE_QUEUE as MERGE_QUEUE
from babysit_merge_policy_queue import RECENT_MERGES_QUERY as RECENT_MERGES_QUERY
from babysit_merge_policy_queue import AutoMerge as AutoMerge
from babysit_merge_policy_queue import InFlight as InFlight
from babysit_merge_policy_queue import _discussion_login as _discussion_login
from babysit_merge_policy_queue import _human_blockers as _human_blockers
from babysit_merge_policy_queue import _member_discussion as _member_discussion
from babysit_merge_policy_queue import _merged_page as _merged_page
from babysit_merge_policy_queue import _merged_since as _merged_since
from babysit_merge_policy_queue import _opt_in_hold as _opt_in_hold
from babysit_merge_policy_queue import actor_key as actor_key
from babysit_merge_policy_queue import derive_auto_merge as derive_auto_merge
from babysit_merge_policy_queue import entry_hold as entry_hold
from babysit_merge_policy_queue import in_flight as in_flight
from babysit_merge_policy_room import FLIGHT_COUNTED as FLIGHT_COUNTED
from babysit_merge_policy_room import LaneRoom as LaneRoom
from babysit_merge_policy_room import _kept_unverified as _kept_unverified
from babysit_merge_policy_room import _moved as _moved
from babysit_merge_policy_room import _read_demotion_as as _read_demotion_as
from babysit_merge_policy_room import _recompute_shared as _recompute_shared
from babysit_merge_policy_room import lane_room as lane_room
from babysit_merge_policy_room import settle_shared as settle_shared
from babysit_merge_policy_shared import PROMOTABLE_CELLS as PROMOTABLE_CELLS
from babysit_merge_policy_shared import PROMOTION_OPTIONS as PROMOTION_OPTIONS
from babysit_merge_policy_shared import PROMOTION_RESOLVER as PROMOTION_RESOLVER
from babysit_merge_policy_shared import (
    PROMOTION_SETTINGS_ONLY_OPTIONS as PROMOTION_SETTINGS_ONLY_OPTIONS,
)
from babysit_merge_policy_shared import RUNG_CELLS as RUNG_CELLS
from babysit_merge_policy_shared import (
    SHARED_BINDING_REFUSALS as SHARED_BINDING_REFUSALS,
)
from babysit_merge_policy_shared import SHARED_MAX_AGE as SHARED_MAX_AGE
from babysit_merge_policy_shared import (
    SHARED_UNVERIFIED_MAX_AGE as SHARED_UNVERIFIED_MAX_AGE,
)
from babysit_merge_policy_shared import SINCE_CLOCK_MARGIN as SINCE_CLOCK_MARGIN
from babysit_merge_policy_shared import PostMergeGate as PostMergeGate
from babysit_merge_policy_shared import Promotion as Promotion
from babysit_merge_policy_shared import SharedPostMerge as SharedPostMerge
from babysit_merge_policy_shared import _demotion_changed as _demotion_changed
from babysit_merge_policy_shared import _lane_writable as _lane_writable
from babysit_merge_policy_shared import _options_refusal as _options_refusal
from babysit_merge_policy_shared import _shared_age_refusal as _shared_age_refusal
from babysit_merge_policy_shared import _window_start as _window_start
from babysit_merge_policy_shared import newest_config_commit as newest_config_commit
from babysit_merge_policy_shared import not_open_refusal as not_open_refusal
from babysit_merge_policy_shared import read_promotion as read_promotion
from babysit_merge_policy_shared import shared_refusal as shared_refusal
from babysit_merge_policy_shared import worktree_roots as worktree_roots
from babysit_merge_policy_standards import _READS_STANDARDS as _READS_STANDARDS
from babysit_merge_policy_standards import _STANDARDS_SHA as _STANDARDS_SHA
from babysit_merge_policy_standards import _STANDARDS_TEXT as _STANDARDS_TEXT
from babysit_merge_policy_standards import _TRUSTED_IDS as _TRUSTED_IDS
from babysit_merge_policy_standards import AUTHOR_NOT_OWNER as AUTHOR_NOT_OWNER
from babysit_merge_policy_standards import _standards_keys as _standards_keys
from babysit_merge_policy_standards import _standards_repo as _standards_repo
from babysit_merge_policy_standards import names_standards as names_standards
from babysit_merge_policy_standards import opts_in_to_standards as opts_in_to_standards
from babysit_merge_policy_standards import reads_standards as reads_standards
from babysit_merge_policy_standards import standards_file as standards_file
from babysit_merge_policy_standards import (
    standards_list_changed_at as standards_list_changed_at,
)
from babysit_merge_policy_standards import standards_sha as standards_sha
from babysit_merge_policy_standards import synced_file as synced_file
from babysit_merge_policy_standards import team_yaml_at as team_yaml_at
from babysit_merge_policy_standards import trusted_actors as trusted_actors
from babysit_merge_policy_standards import trusted_listing as trusted_listing
from babysit_merge_policy_types import _RECORD_LINE as _RECORD_LINE
from babysit_merge_policy_types import _SEPARATOR as _SEPARATOR
from babysit_merge_policy_types import _YAML_BOOLEANS as _YAML_BOOLEANS
from babysit_merge_policy_types import AUTHORITY_UNCONFIGURED as AUTHORITY_UNCONFIGURED
from babysit_merge_policy_types import AUTOMATION_LOGINS as AUTOMATION_LOGINS
from babysit_merge_policy_types import BLOCKER_ASSOCIATIONS as BLOCKER_ASSOCIATIONS
from babysit_merge_policy_types import CONFIG_PATH as CONFIG_PATH
from babysit_merge_policy_types import (
    DEFAULT_BRANCH_UNREADABLE as DEFAULT_BRANCH_UNREADABLE,
)
from babysit_merge_policy_types import DEMOTION_FILER as DEMOTION_FILER
from babysit_merge_policy_types import DEMOTION_KIND as DEMOTION_KIND
from babysit_merge_policy_types import DEMOTION_MARKER as DEMOTION_MARKER
from babysit_merge_policy_types import FAILURE_KIND as FAILURE_KIND
from babysit_merge_policy_types import FLOOR_PATHS_KEY as FLOOR_PATHS_KEY
from babysit_merge_policy_types import HOLD_SWITCHES as HOLD_SWITCHES
from babysit_merge_policy_types import IDENTITY_RE as IDENTITY_RE
from babysit_merge_policy_types import ISSUES_PAGE_LIMIT as ISSUES_PAGE_LIMIT
from babysit_merge_policy_types import LEASE_MARKER as LEASE_MARKER
from babysit_merge_policy_types import LOOP_MERGE_KEY as LOOP_MERGE_KEY
from babysit_merge_policy_types import LOOP_MERGE_RUNG as LOOP_MERGE_RUNG
from babysit_merge_policy_types import (
    MAX_ADOPTION_IDLE_HOURS as MAX_ADOPTION_IDLE_HOURS,
)
from babysit_merge_policy_types import MAX_IN_FLIGHT_CEILING as MAX_IN_FLIGHT_CEILING
from babysit_merge_policy_types import MERGED_PAGE_LIMIT as MERGED_PAGE_LIMIT
from babysit_merge_policy_types import MERGED_PAGE_SIZE as MERGED_PAGE_SIZE
from babysit_merge_policy_types import NOT_ASSESSED as NOT_ASSESSED
from babysit_merge_policy_types import OPT_IN_LABEL as OPT_IN_LABEL
from babysit_merge_policy_types import ORG_SWITCH as ORG_SWITCH
from babysit_merge_policy_types import PARSER as PARSER
from babysit_merge_policy_types import RECORD_SIGNALS as RECORD_SIGNALS
from babysit_merge_policy_types import REPO_SWITCH as REPO_SWITCH
from babysit_merge_policy_types import RUNG_CAP_VARIABLE as RUNG_CAP_VARIABLE
from babysit_merge_policy_types import RUNG_NAMES as RUNG_NAMES
from babysit_merge_policy_types import RUNG_RANK as RUNG_RANK
from babysit_merge_policy_types import SHA_RE as SHA_RE
from babysit_merge_policy_types import SHARED_BOTS as SHARED_BOTS
from babysit_merge_policy_types import STANDARDS_REPO_KEY as STANDARDS_REPO_KEY
from babysit_merge_policy_types import STANDARDS_SOURCE_KEY as STANDARDS_SOURCE_KEY
from babysit_merge_policy_types import STANDARDS_SOURCES as STANDARDS_SOURCES
from babysit_merge_policy_types import (
    STANDARDS_TRUSTED_ACTORS as STANDARDS_TRUSTED_ACTORS,
)
from babysit_merge_policy_types import TRUSTED_ACTORS_PATH as TRUSTED_ACTORS_PATH
from babysit_merge_policy_types import (
    UNTRUSTED_PROVENANCE_LABEL as UNTRUSTED_PROVENANCE_LABEL,
)
from babysit_merge_policy_types import USER_LOGIN_RE as USER_LOGIN_RE
from babysit_merge_policy_types import WRITE_PERMISSIONS as WRITE_PERMISSIONS
from babysit_merge_policy_types import PolicyReadError as PolicyReadError
from babysit_merge_policy_types import StopReadError as StopReadError
from babysit_merge_policy_types import UnattendedPolicy as UnattendedPolicy
from babysit_merge_policy_types import _SymlinkAt as _SymlinkAt
from babysit_merge_policy_types import _SymlinkAtError as _SymlinkAtError
from babysit_merge_policy_types import hold_switch as hold_switch
from babysit_merge_policy_types import merge_hold_labels as merge_hold_labels
from babysit_merge_policy_types import resolve as resolve
from babysit_merge_policy_vouch import ADMISSION_ROLE as ADMISSION_ROLE
from babysit_merge_policy_vouch import (
    DEFAULT_ADMISSION_LABEL as DEFAULT_ADMISSION_LABEL,
)
from babysit_merge_policy_vouch import _author_vouch_refusal as _author_vouch_refusal
from babysit_merge_policy_vouch import _claimed_before as _claimed_before
from babysit_merge_policy_vouch import _label_vouch_refusal as _label_vouch_refusal
from babysit_merge_policy_vouch import _lane_authored as _lane_authored
from babysit_merge_policy_vouch import _opt_in_refusal as _opt_in_refusal
from babysit_merge_policy_vouch import _vouch_refusal as _vouch_refusal
from babysit_merge_policy_vouch import admission_label as admission_label
from babysit_merge_policy_vouch import baseline_only as baseline_only
from babysit_merge_policy_vouch import recheck_opt_in as recheck_opt_in
from babysit_merge_policy_vouch import synced_copy as synced_copy
from babysit_merge_policy_yaml import _CONCERN_ANSWERS as _CONCERN_ANSWERS
from babysit_merge_policy_yaml import _FLOOR_ROWS as _FLOOR_ROWS
from babysit_merge_policy_yaml import _ISSUE_STATUS as _ISSUE_STATUS
from babysit_merge_policy_yaml import _PARSE_AS_READER as _PARSE_AS_READER
from babysit_merge_policy_yaml import _SHELL_NAMES as _SHELL_NAMES
from babysit_merge_policy_yaml import _accept_bash as _accept_bash
from babysit_merge_policy_yaml import _concern_values as _concern_values
from babysit_merge_policy_yaml import _is_wsl_relay as _is_wsl_relay
from babysit_merge_policy_yaml import _issue_status_config as _issue_status_config
from babysit_merge_policy_yaml import _issue_status_rows as _issue_status_rows
from babysit_merge_policy_yaml import _merge_names as _merge_names
from babysit_merge_policy_yaml import _path_candidates as _path_candidates
from babysit_merge_policy_yaml import _read_concern_values as _read_concern_values
from babysit_merge_policy_yaml import _reader_lines as _reader_lines
from babysit_merge_policy_yaml import _records_below as _records_below
from babysit_merge_policy_yaml import _shared_bash as _shared_bash
from babysit_merge_policy_yaml import floor_paths_in as floor_paths_in
from babysit_merge_policy_yaml import resolve_bash as resolve_bash
from babysit_merge_policy_yaml import yaml_records as yaml_records
from diff_risk import ChangedFile as ChangedFile
from diff_risk import floor_for as floor_for

dependabot = babysit_dependabot
merge_settings = babysit_merge_settings
repo_config = babysit_repo_config
run_cache = babysit_run_cache
tracker_binding = babysit_tracker_binding
whole_review = babysit_whole_review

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


lift_query = _lift_query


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
    "plugins/source-control/lib/merge-holds.mjs",
    "plugins/source-control/lib/hold-path-classes.json",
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
    ".github/standards-sync-review-exempt.json",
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
