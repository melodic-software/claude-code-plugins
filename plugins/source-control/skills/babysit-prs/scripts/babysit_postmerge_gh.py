"""GitHub REST/GraphQL transport, merged PR walks, native auto-merge, and tracker labels."""

from __future__ import annotations

import importlib
import json
import sys
from collections.abc import Callable, Mapping
from datetime import datetime
from types import ModuleType
from typing import Any

from babysit_gh import RUN_SEARCH_CAP, flatten_paginated_items, run_search_capped
from babysit_postmerge_constants import (
    DEFAULT_OWNER_DECISION_LABEL,
    DEFAULT_ROLE_LABEL,
    DEFAULT_STANDARDS_SYNC_LABEL,
    HUMAN_GATED_ROLE,
    MERGED_PAGE_LIMIT,
    MERGED_QUERY,
    OWNER_DECISION_ROLE,
    STANDARDS_SYNC_ROLE,
    AutoMerge,
)
from babysit_postmerge_models import (
    PostMergeReadError,
    PostMergeWriteError,
    _actor_key,
    _RunSearchCappedError,
    _time,
)
from babysit_util import is_json_array, is_json_object, json_array, json_object


def _pm() -> ModuleType:
    return sys.modules.get("babysit_postmerge") or importlib.import_module(
        "babysit_postmerge"
    )


def _call(
    args: list[str],
    label: str,
    error: type[RuntimeError],
    env: Mapping[str, str] | None = None,
) -> Any:
    pm = _pm()
    try:
        proc = pm.gh_capture(args, env_overrides=env) if env else pm.gh_capture(args)
    except (RuntimeError, ValueError, OSError) as exc:
        raise error(f"{label}: {exc}") from exc
    if proc.returncode != 0:
        raise error(f"{label}: {(proc.stderr or '').strip() or proc.returncode}")
    try:
        return json.loads(proc.stdout) if proc.stdout.strip() else None
    except ValueError as exc:
        raise error(f"{label}: {exc}") from exc


def _read(args: list[str], label: str, env: Mapping[str, str] | None = None) -> Any:
    return _pm()._call(args, label, PostMergeReadError, env)


def _write(args: list[str], label: str) -> Any:
    return _pm()._call(args, label, PostMergeWriteError)


def _paginated(
    endpoint: str, label: str, items_key: str | None = None
) -> list[dict[str, Any]]:
    """Every item of a paginated listing. An object listing whose
    `total_count` exceeds the items its pages carried answered short (a
    degraded API can), so it raises rather than read as complete. A run
    listing that reached RUN_SEARCH_CAP may be missing runs, so it raises
    too."""
    pm = _pm()
    return pm._listed(
        pm._read(["api", endpoint, "--paginate", "--slurp"], label), label, items_key
    )


def _listed(payload: Any, label: str, items_key: str | None) -> list[dict[str, Any]]:
    try:
        items = flatten_paginated_items(payload, label, items_key=items_key)
    except RuntimeError as exc:
        raise PostMergeReadError(str(exc)) from exc
    if items_key == "workflow_runs":
        capped = run_search_capped(payload, items)
        if capped is not None:
            raise _RunSearchCappedError(
                f"{label}: total_count {capped}, {len(items)} returned, "
                f"at the {RUN_SEARCH_CAP}-run search cap"
            )
    if items_key is not None:
        pages = payload if is_json_array(payload) else [payload]
        total = max(
            (p["total_count"] for p in pages if isinstance(p.get("total_count"), int)),
            default=0,
        )
        if total > len(items):
            raise PostMergeReadError(
                f"{label}: total_count {total}, but {len(items)} returned"
            )
    return items


def _graphql(
    query: str,
    label: str,
    error: type[RuntimeError] = PostMergeReadError,
    **variables: str | None,
) -> dict[str, Any]:
    args = ["api", "graphql", "-f", f"query={query}"]
    for name, value in variables.items():
        if value is not None:
            args += ["-f", f"{name}={value}"]
    payload = _pm()._call(args, label, error)
    if (
        not is_json_object(payload)
        or payload.get("errors")
        or not is_json_object(payload.get("data"))
    ):
        raise error(f"{label}: the response carried no data")
    return payload["data"]


def native_auto_merge(
    pr: dict[str, Any],
    merge: AutoMerge,
    identity: str,
    lane_prs_at: Callable[[str], str | None] | None = None,
) -> bool:
    """Whether the identity's merge landed through GitHub's native auto-merge
    (`enable-auto-merge.mjs` arms it), which posts no pin. The identity opened
    the pull request from a branch of this repository, as that script
    requires, and either:

    - the newest auto-merge enable or disable event is the identity's enable,
      made no later than the merge-queue enqueue; or
    - there is no auto-merge event, every enqueue on the pull request is the
      identity's (`actor` the identity, `enqueuer` null or the identity), and
      `merge.lane-prs` was `native` at the merge commit's first parent
      (`lane_prs_at`). Arming a pull request that is already mergeable in a
      merge-queue repository enqueues it at once, and GitHub records only the
      `AddedToMergeQueueEvent`. Under native the gate neither lists nor
      enqueues the identity's pull requests, so its pin is not missing.

    An arm under the identity token on anyone else's pull request keeps the
    pin read-back. The gate disarms an armed auto-merge before it pins and
    enqueues, and an arm after its enqueue is not what queued the head, so
    either keeps the pin read-back. Any human enqueue, a longer enqueue
    history than the read returns, an unknown merge parent (read as "",
    which `read_config_at` refuses), and a config that
    cannot be read keep it too.

    Residuals: nothing compares a native merge's head with any vetted head.
    `expectedHeadOid` binds only the head at arm time, and a writer's push
    after the arm (address-feedback, apply-patch) leaves auto-merge armed, so
    the later head merges natively. An arm that lands between the gate's
    disarm check and its enqueue also reads as native and skips that merge's
    read-back, and so does an arm in the same second as the enqueue: event
    times have one-second resolution, so the comparison is at or before.
    In the case with no auto-merge event, `check` still reads an unedited
    identity pin back when one stands (`enable-auto-merge.mjs` pins the head
    before it arms): a match verifies and a mismatch is a read-back failure.
    Only a merge with no unedited pin skips the read-back, which pin-before-
    arm leaves to merges armed before it shipped, such as #9554, and to a
    pin edited or deleted after the enqueue. Such a merge still verifies only
    on a green dispatch run and a green canary run."""
    if not merge.by_identity:
        return False
    if (
        _actor_key(pr.get("author")) != identity
        or pr.get("isCrossRepository") is not False
    ):
        return False
    connection = pr.get("autoMerge")
    if not is_json_object(connection) or not is_json_array(connection.get("nodes")):
        raise PostMergeReadError(f"#{merge.number}: no auto-merge events")
    if not connection["nodes"]:
        return _pm()._immediate_enqueue(pr, merge, identity, lane_prs_at)
    event = json_object(connection["nodes"][-1])
    if event.get("__typename") != "AutoMergeEnabledEvent":
        return False
    if _actor_key(event.get("actor")) != identity:
        return False
    if not merge.queued:
        return True
    queued = json_array(json_object(pr.get("timelineItems")).get("nodes"))
    return _time(event.get("createdAt")) <= _time(
        json_object(queued[-1]).get("createdAt")
    )


def _immediate_enqueue(
    pr: dict[str, Any],
    merge: AutoMerge,
    identity: str,
    lane_prs_at: Callable[[str], str | None] | None,
) -> bool:
    """`native_auto_merge`'s case with no auto-merge event: at least one
    enqueue, every one the identity's, the read holds all of them, and
    `merge.lane-prs` was native at the merge commit's first parent."""
    if lane_prs_at is None:
        return False
    timeline = json_object(pr.get("timelineItems"))
    if json_object(timeline.get("pageInfo")).get("hasPreviousPage") is not False:
        return False
    enqueues = json_array(timeline.get("nodes"))
    if not enqueues:
        return False
    for item in enqueues:
        event = json_object(item)
        if _actor_key(event.get("actor")) != identity:
            return False
        if event.get("enqueuer") is not None and (
            _actor_key(event.get("enqueuer")) != identity
        ):
            return False
    parents = json_array(
        json_object(json_object(pr.get("mergeCommit")).get("parents")).get("nodes")
    )
    parent = json_object(parents[0]).get("oid") if parents else None
    return lane_prs_at(parent if isinstance(parent, str) else "") == "native"


_default_branches: dict[tuple[str, str], str] = {}


def _default_branch(owner: str, name: str) -> str:
    pm = _pm()
    branches = pm._default_branches
    if (owner, name) not in branches:
        branch = json_object(
            pm._read(["api", f"repos/{owner}/{name}"], "repository")
        ).get("default_branch")
        if not isinstance(branch, str) or not branch.strip():
            raise PostMergeReadError("repository: no default branch")
        branches[owner, name] = branch
    return branches[owner, name]


def _merged_since(
    owner: str, name: str, branch: str, since: datetime
) -> list[dict[str, Any]]:
    """Pull requests merged into `branch` at or after `since`. A merge updates
    the PR, so reading newest-updated first can stop at the first PR last
    updated before the floor. A PR updated mid-read jumps to page 1 and can
    slip past the walk, so page 1 is read again afterwards and any merge
    there the walk missed is added: pages follow the update time, so a PR
    the walk skipped can only have moved to the front."""
    pm = _pm()
    found = pm._walk_merged(owner, name, branch, since)
    numbers = {pr.get("number") for pr in found}
    for pr in pm._merged_page(owner, name, branch, None)[0]:
        if _time(pr.get("updatedAt")) < since:
            break
        if _time(pr.get("mergedAt")) >= since and pr.get("number") not in numbers:
            found.append(pr)
    return found


def _merged_page(
    owner: str, name: str, branch: str, cursor: str | None
) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    data = _pm()._graphql(
        MERGED_QUERY, "merged pull requests", o=owner, r=name, b=branch, c=cursor
    )
    page = json_object(json_object(data.get("repository")).get("pullRequests"))
    info = page.get("pageInfo")
    if not is_json_array(page.get("nodes")) or not is_json_object(info):
        raise PostMergeReadError("merged pull requests: no page")
    return [json_object(pr) for pr in page["nodes"]], info


def _walk_merged(
    owner: str, name: str, branch: str, since: datetime
) -> list[dict[str, Any]]:
    pm = _pm()
    found: list[dict[str, Any]] = []
    cursor: str | None = None
    for _ in range(MERGED_PAGE_LIMIT):
        nodes, info = pm._merged_page(owner, name, branch, cursor)
        for pr in nodes:
            if _time(pr.get("updatedAt")) < since:
                return found
            if _time(pr.get("mergedAt")) >= since:
                found.append(pr)
        if info.get("hasNextPage") is False:
            return found
        cursor = info.get("endCursor")
        if (
            info.get("hasNextPage") is not True
            or not isinstance(cursor, str)
            or not cursor
        ):
            raise PostMergeReadError("merged pull requests: an unreadable next page")
    raise PostMergeReadError(
        "merged pull requests: the history is longer than the read limit"
    )


def _role_label(
    owner: str,
    name: str,
    *,
    strict: bool = False,
    role: str = HUMAN_GATED_ROLE,
    default: str = DEFAULT_ROLE_LABEL,
) -> str:
    """The tracker binding's label for `role` (human-gated unless named) on
    the default branch, or `default` when no binding file is present (404)
    or none maps it (`babysit_tracker_binding`). Any other failed read is the
    default too, unless `strict`: then it raises `PostMergeReadError`, so a
    gate never acts on a label the tracker may have remapped."""
    pm = _pm()
    try:
        return pm.tracker_binding.role_label(
            lambda path: pm._default_branch_text(owner, name, path),
            pm.policy.yaml_records,
            role,
            default,
        )
    except PostMergeReadError:
        if strict:
            raise
        return default
    except (pm.policy.PolicyReadError, pm.tracker_binding.BindingError) as exc:
        if strict:
            raise PostMergeReadError(f"tracker binding: {exc}") from exc
        return default


def _hold_roles(
    owner: str, name: str, human_gated: str | None = None
) -> tuple[str, ...]:
    """The hold role names on the default branch, as the tracker seam holds
    them: the human-gated and owner-decision role labels the tracker binding
    maps (`_role_label`, strict), each with its role's default name.
    `human_gated` stands in for a human-gated label already read. A failed
    read other than a 404 raises `PostMergeReadError`."""
    pm = _pm()
    if human_gated is None:
        human_gated = pm._role_label(owner, name, strict=True)
    decision = pm._role_label(
        owner,
        name,
        strict=True,
        role=OWNER_DECISION_ROLE,
        default=DEFAULT_OWNER_DECISION_LABEL,
    )
    return pm.policy.hold_role_names(
        (human_gated, DEFAULT_ROLE_LABEL),
        (decision, DEFAULT_OWNER_DECISION_LABEL),
    )


def _merge_hold_labels(owner: str, name: str) -> tuple[str, ...]:
    """`policy.MERGE_HOLD_LABELS` joined to the tracker binding's
    `config.merge_hold_labels` on the default branch (`_role_label`'s read).
    A failed read other than a 404 raises `PostMergeReadError`."""
    pm = _pm()
    try:
        extra = pm.tracker_binding.merge_hold_labels(
            lambda path: pm._default_branch_text(owner, name, path),
            pm.policy.yaml_records,
        )
    except (pm.policy.PolicyReadError, pm.tracker_binding.BindingError) as exc:
        raise PostMergeReadError(f"tracker binding: {exc}") from exc
    return pm.policy.merge_hold_labels(extra)


def _hold_states(owner: str, name: str) -> tuple[str, ...]:
    """The tracker binding's `config.hold_states` on the default branch
    (`_role_label`'s read), or () when it lists none. A failed read other
    than a 404 raises `PostMergeReadError`."""
    return _binding_list(owner, name, _pm().tracker_binding.hold_states)


def _hold_labels(owner: str, name: str) -> tuple[str, ...]:
    """The tracker binding's `config.hold_labels` on the default branch
    (`_role_label`'s read), or () when it lists none. A failed read other
    than a 404 raises `PostMergeReadError`."""
    return _binding_list(owner, name, _pm().tracker_binding.hold_labels)


def _binding_list(
    owner: str,
    name: str,
    reader: Callable[
        [Callable[[str], str | None], Callable[[str], Mapping[str, str]]],
        tuple[str, ...],
    ],
) -> tuple[str, ...]:
    pm = _pm()

    def read(path: str) -> str | None:
        return pm._default_branch_text(owner, name, path)

    try:
        return reader(read, pm.policy.yaml_records)
    except (pm.policy.PolicyReadError, pm.tracker_binding.BindingError) as exc:
        raise PostMergeReadError(f"tracker binding: {exc}") from exc


def _default_branch_text(owner: str, name: str, path: str) -> str | None:
    """`path`'s text on the default branch, or None when it is absent (404).
    The read names no ref, so main's tip the step resolved
    (`policy.passed_main_tip`) stands for it: a `policy.CONFIG_CHECKOUT_ENV`
    checkout at that commit answers with no API call
    (`policy.checkout_file_at`). Any other failed read raises
    `PostMergeReadError`."""
    pm = _pm()
    tip = pm.policy.passed_main_tip(owner, name)
    local = pm.policy.checkout_file_at(path, tip) if tip else None
    if local is not None:
        return local
    try:
        proc = pm.gh_capture(
            [
                "api",
                "-H",
                "Accept: application/vnd.github.raw+json",
                f"repos/{owner}/{name}/contents/{path}",
            ]
        )
    except (RuntimeError, ValueError, OSError) as exc:
        raise PostMergeReadError(f"{path}: {exc}") from exc
    if proc.returncode != 0:
        detail = (proc.stderr or "").strip() or str(proc.returncode)
        if pm.gh_http_status(detail) == 404:
            return None
        raise PostMergeReadError(f"{path}: {detail}")
    return proc.stdout


def standards_sync_label(owner: str, name: str) -> str:
    """The tracker's standards-sync role label (`standards-sync` unless the
    tracker binding maps it). No branch refresh updates a pull
    request carrying it: the sync App is its only writer. A failed read other
    than a 404 raises `PostMergeReadError`."""
    return _pm()._role_label(
        owner,
        name,
        strict=True,
        role=STANDARDS_SYNC_ROLE,
        default=DEFAULT_STANDARDS_SYNC_LABEL,
    )


def standards_sync_skip(owner: str, name: str, labels: Any) -> str | None:
    """Why no branch refresh may update a pull request carrying the REST
    `labels`, or None: it carries the standards-sync role label (matched
    case-insensitively), whose only writer is the sync App. An unreadable
    label raises `PostMergeReadError`."""
    label = _pm().standards_sync_label(owner, name)
    if is_json_array(labels) and any(
        str(json_object(item).get("name") or "").casefold() == label.casefold()
        for item in labels
    ):
        return f"the PR carries the {label!r} standards-sync label"
    return None


__all__ = [
    "_call",
    "_default_branch",
    "_default_branch_text",
    "_default_branches",
    "_graphql",
    "_hold_labels",
    "_hold_roles",
    "_hold_states",
    "_immediate_enqueue",
    "_listed",
    "_merge_hold_labels",
    "_merged_page",
    "_merged_since",
    "_paginated",
    "_read",
    "_role_label",
    "_walk_merged",
    "_write",
    "native_auto_merge",
    "standards_sync_label",
    "standards_sync_skip",
]
