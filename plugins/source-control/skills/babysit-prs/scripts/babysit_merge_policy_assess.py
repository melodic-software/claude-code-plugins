"""End-to-end unattended merge policy assessment orchestrator."""

from __future__ import annotations

import contextlib
from typing import Any

import babysit_merge_policy_adoption as _adoption
import babysit_merge_policy_config as _config
import babysit_merge_policy_controls as _controls
import babysit_merge_policy_dependabot as _dependabot
import babysit_merge_policy_eligibility as _eligibility
import babysit_merge_policy_gh as _gh
import babysit_merge_policy_issue_status as _issue_status
import babysit_merge_policy_lane as _lane
import babysit_merge_policy_queue as _queue
import babysit_merge_policy_shared as _shared
import babysit_merge_policy_standards as _standards
import babysit_merge_policy_types as _types
from babysit_merge_policy_assess_steps import (
    _AssessOptions,
    _AssessState,
    _check_default_branch_config,
    _check_identity_and_switch,
    _check_post_merge,
    _init_assess_state,
)
from babysit_merge_policy_shared import Promotion
from babysit_merge_policy_types import UnattendedPolicy
from babysit_util import json_object


def _read_lane_eligibility(state: _AssessState) -> Any:
    opts = state.opts
    trusted: tuple[tuple[int, ...], tuple[int, ...]] = ((), ())
    if state.config.adoption_idle_hours is not None:
        with contextlib.suppress(_types.PolicyReadError, _types.StopReadError):
            head = _config._default_branch_config(state.repo, state.default).base_sha
            skip = {_gh._login_key(state.inputs["identity"]), "dependabot"}
            trusted = _standards.trusted_actors(state.repo, head, exclude=skip)
    state.inputs["trusted_humans"] = trusted[1]
    state.inputs["issue_holds"] = _issue_status.issue_hold_labels(
        state.config, opts.hold_roles, opts.seam_hold_labels
    )
    state.inputs["issue_status"] = _issue_status.issue_status_reader(
        state.repo,
        _issue_status.with_hold_roles(
            state.config.issue_status,
            opts.hold_roles,
            opts.hold_states,
            _issue_status.seam_unset_holds(
                state.config, opts.hold_roles, opts.seam_hold_labels
            ),
        ),
        state.default,
    )
    pr_head = str(json_object(state.pr.get("head")).get("sha") or "")
    return _lane.lane_eligibility(
        state.repo,
        state.number,
        pr=state.pr,
        denied_paths=state.config.denied_paths,
        adoption_idle_hours=state.config.adoption_idle_hours,
        adoption_owner_ids=trusted[0],
        spec_from_body_ids=(*trusted[1], *state.config.spec_from_body_apps),
        human_gated=opts.human_gated,
        hold_labels=opts.hold_labels,
        queued_at_head=lambda: _adoption.lane_queued_at_head(
            state.repo, state.number, state.base_ref, state.inputs["identity"], pr_head
        ),
        adoption_human_ids=trusted[1],
        ejected_enqueue=lambda: _adoption.ejected_enqueue(state.repo, state.number),
        toggled_at_head=lambda: _adoption.lane_toggled_at_head(
            state.repo,
            state.number,
            state.inputs["identity"],
            pr_head,
            str(state.pr.get("node_id") or ""),
        ),
        issue_holds=state.inputs["issue_holds"],
        issue_status=state.inputs["issue_status"],
        **state.readers,
    )


def _read_promotion_and_eligibility(
    state: _AssessState, rung: Any
) -> tuple[Promotion, Any, bool]:
    if state.dependabot_pr:
        promo = _shared.Promotion(None, "not-read-in-pr-merge-lane")
        eligible = (
            _dependabot.dependabot_eligibility(
                state.repo,
                state.number,
                pr=state.pr,
                agent_identity=state.identity,
                hold_majors=state.config.dependabot_majors == "hold",
                branch=state.default,
            )
            if state.config.dependabot_mode != "off"
            else _eligibility.Eligibility(False, "dependabot-merge-off")
        )
        state.details["dependabot"] = {
            "mode": state.config.dependabot_mode,
            "majors": state.config.dependabot_majors,
            **(eligible.dependabot.report() if eligible.dependabot else {}),
        }
        return promo, eligible, True
    if state.lane:
        promo = _shared.Promotion(None, "not-read-in-pr-merge-lane")
        return promo, _read_lane_eligibility(state), True
    promo = (
        state.opts.promotion(state.demotion.newest_created)
        if state.opts.promotion is not None
        else _shared.Promotion(None, "promotion-unread")
    )
    eligible = _eligibility.eligibility(state.repo, state.number, **state.readers)
    return promo, eligible, promo.promoted(rung.rung)


def assess(repo: str, number: int, **kwargs: Any) -> UnattendedPolicy:
    """The policy readers for one pull request, in the wiring order."""
    opts = _AssessOptions(**kwargs)
    state = _init_assess_state(repo, number, opts)
    for step in (
        _check_identity_and_switch,
        _check_default_branch_config,
        _check_post_merge,
    ):
        halted = step(state)
        if halted is not None:
            return halted
    cap = _controls.rung_cap(
        repo, authority=opts.authority, lane_value=opts.lane_rung_cap
    )
    rung = _config.effective_rung(
        config_rung=state.config.rung,
        loop_merge=state.config.loop_merge,
        cap=cap.value,
        demoted=state.demotion.active,
    )
    state.details.update(
        rung=rung.rung,
        rungInputs=dict(rung.inputs),
        rungCap={"value": cap.value, "reason": cap.reason},
    )
    if rung.rung == "off" and not state.dependabot_pr:
        state.inputs["rung"] = rung.rung
        return _types.UnattendedPolicy(
            f"rung-off:{rung.limited_by}",
            state.identity,
            state.details,
            enabled=True,
            promoted=state.lane,
            inputs=state.inputs,
        )
    flight_cap, cap_source = _gh._run_max_in_flight(
        repo,
        state.default,
        state.head if isinstance(state.head, str) else None,
        state.config,
    )
    flight = _queue.in_flight(
        repo,
        **state.readers,
        verified=state.gate.verified,
        branch=state.base_ref,
        merged_since=state.floor,
        lane_merges_only=state.lane,
        max_in_flight=flight_cap,
    )
    state.details.update(
        inFlight={
            "clear": flight.clear,
            "reason": flight.reason,
            "cap": flight_cap,
            "capSource": cap_source,
        },
    )
    state.inputs.update(rung=rung.rung, flight=flight, flight_cap=flight_cap)
    if (
        rung.rung != "off"
        and not flight.clear
        and not state.dependabot_pr
        and flight.queued is not None
        and number not in flight.queued
    ):
        return _types.UnattendedPolicy(
            f"in-flight:{flight.reason}",
            state.identity,
            state.details,
            enabled=True,
            promoted=True if state.lane else None,
            inputs=state.inputs,
        )
    promo, eligible, promoted = _read_promotion_and_eligibility(state, rung)
    state.details.update(
        promotion={
            "cells": dict(promo.cells) if promo.cells is not None else None,
            "reason": promo.reason,
        },
        eligibility={
            "eligible": eligible.eligible,
            "reason": eligible.reason,
            "workClass": eligible.work_class,
            "adoption": eligible.adoption,
        },
    )
    state.inputs["eligibility"] = eligible
    own = (
        (
            state.lane
            and not state.dependabot_pr
            and state.config.rung != "off"
            and not state.config.require_verifier_verdict,
            "verifier-verdict-not-required",
        ),
        (not eligible.eligible, f"ineligible:{eligible.reason}"),
        (not promoted, f"promotion-unqualified:{rung.rung}"),
    )
    state.inputs["own_refusal"] = next((text for refused, text in own if refused), None)
    refusals = (
        (rung.rung == "off", f"rung-off:{rung.limited_by}"),
        (not flight.clear, f"in-flight:{flight.reason}"),
        (
            promo.cells is None and not state.lane,
            f"promotion-unqualified:{promo.reason}",
        ),
        *own,
    )
    reason = next((text for refused, text in refusals if refused), None)
    return _types.UnattendedPolicy(
        reason,
        state.identity,
        state.details,
        enabled=True,
        promoted=promoted,
        inputs=state.inputs,
    )


__all__ = ("assess",)
