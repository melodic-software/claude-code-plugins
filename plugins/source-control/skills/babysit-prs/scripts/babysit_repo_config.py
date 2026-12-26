#!/usr/bin/env python3
from __future__ import annotations

import argparse
import base64
import json
import re
import subprocess
import sys
from collections.abc import Callable, Mapping
from dataclasses import dataclass

from babysit_classify import normalize_login_set
from babysit_gh import gh_capture, gh_http_status, is_owner_repo_pair
from babysit_util import is_json_object

YAML_CONFIG_PATH = "docs/conventions/source-control.yaml"
YAML_CONFIG_PATHS = ("config/source-control.yaml", YAML_CONFIG_PATH)

UNION_KEYS = (
    "babysit_merge_block_labels",
    "babysit_extra_dependency_manager_logins",
    "babysit_approval_downgrade_logins",
)
REVIEW_BOTS = "babysit_review_bot_logins"
REVIEW_SETTLE = "babysit_review_settle_minutes"
TRIGGER_PHRASE = "babysit_review_trigger_phrase"
SKIP_DOWNGRADE = "babysit_skip_downgrade_logins"
OVERRIDE_KEYS = (
    "babysit_merge_method",
    "babysit_review_gate_context",
    "babysit_ci_gateway_context",
)
LIST_KEYS = frozenset((*UNION_KEYS, REVIEW_BOTS, SKIP_DOWNGRADE))
LOGIN_KEYS = LIST_KEYS - {"babysit_merge_block_labels"}
KEYS = (
    *UNION_KEYS,
    REVIEW_BOTS,
    REVIEW_SETTLE,
    TRIGGER_PHRASE,
    SKIP_DOWNGRADE,
    *OVERRIDE_KEYS,
)
USER_CONFIG_ONLY_KEYS = (REVIEW_BOTS, REVIEW_SETTLE, TRIGGER_PHRASE)
POLICY_KEYS = (*UNION_KEYS, SKIP_DOWNGRADE, *OVERRIDE_KEYS)
MERGE_METHODS = ("squash", "merge", "rebase")

FLAG_DESTS = {
    "babysit_merge_method": "method",
    "babysit_merge_block_labels": "block_labels",
    "babysit_extra_dependency_manager_logins": "extra_dependency_manager_logins",
    "babysit_approval_downgrade_logins": "approval_downgrade_logins",
    "babysit_skip_downgrade_logins": "skip_downgrade_logins",
    TRIGGER_PHRASE: "trigger_phrase",
    REVIEW_BOTS: "review_bot_logins",
    REVIEW_SETTLE: "review_settle_minutes",
    "babysit_review_gate_context": "review_gate_context",
    "babysit_ci_gateway_context": "ci_gateway_context",
}

LOOP_KEYS: dict[str, tuple[str, ...] | None] = {
    "babysit_loop_stop_mode": ("standing", "drain"),
    "babysit_loop_tier": ("safe", "worker", "autopilot"),
    "babysit_loop_merge": (
        "human-only",
        "c2-mechanical",
        "c3-autonomous",
        "full-autonomy",
    ),
    "babysit_loop_grace_window_minutes": None,
}
LOOP_MERGE = "babysit_loop_merge"
LOOP_PREFIX = "babysit_loop_"
LOOP_YAML_KEY_RE = re.compile(rf"^{LOOP_PREFIX}\w+[ \t]*:", re.M)
LOOP_DEFAULTS = {
    "babysit_loop_stop_mode": "standing",
    "babysit_loop_tier": "safe",
    "babysit_loop_grace_window_minutes": "30",
}
DEFAULT_LAYER = "default"

GhRunner = Callable[[list[str]], subprocess.CompletedProcess[str]]
RepoLayer = dict[str, str | frozenset[str]]


class RepoConfigError(RuntimeError):
    pass


@dataclass(frozen=True)
class EffectiveConfig:
    merge_method: str | None
    merge_block_labels: frozenset[str]
    extra_dependency_manager_logins: frozenset[str]
    approval_downgrade_logins: frozenset[str]
    skip_downgrade_logins: frozenset[str]
    review_trigger_phrase: str | None
    review_bot_logins: frozenset[str] | None
    review_settle_minutes: str | None
    review_gate_context: str | None
    ci_gateway_context: str | None
    fallback_keys_used: frozenset[str]
    notes: tuple[str, ...] = ()


def _split_list(lines: list[str]) -> frozenset[str]:
    items: set[str] = set()
    for line in lines:
        line = re.sub(r"^[-*+]\s+", "", line.strip())
        items.update(part.strip().strip("`").strip() for part in line.split(","))
    return frozenset(item for item in items if item)


def yaml_writes(text: str, key: str) -> bool:
    return re.search(rf"^{key}[ \t]*:", text, re.M) is not None


def fix_text(
    found: str,
    fix: str,
    not_a_fix: str = "removing the setting",
    path: str = YAML_CONFIG_PATHS[0],
    then: str = "",
) -> str:
    return (
        f"{found}. To fix it, {fix} in {path} on the default branch{then}. "
        f"Not a fix: {not_a_fix}."
    )


SUBSET_FIX = (
    "write each key once, in block style, with values on one line and no "
    "{...}, anchor, tag, tab indentation, control character or `---`,"
)


def subset_text(
    refused: str,
    effect: str = "",
    not_a_fix: str = "removing a setting",
    then: str = "",
    path: str = YAML_CONFIG_PATHS[0],
) -> str:
    return fix_text(
        f"{path} is not in the YAML subset that is read here ({refused}){effect}",
        SUBSET_FIX,
        not_a_fix,
        path,
        then,
    )


def scalar_text(key: str, path: str = YAML_CONFIG_PATHS[0]) -> str:
    return fix_text(
        f"{key} is not a scalar value",
        f"write one value on the line of {key}",
        path=path,
    )


def choice_text(
    key: str,
    value: str,
    allowed: tuple[str, ...],
    path: str = YAML_CONFIG_PATHS[0],
) -> str:
    return fix_text(
        f"{key} {value!r} is not one of {allowed}",
        f"write one of those values for {key}",
        "removing the setting, or a value picked to pass one change",
        path=path,
    )


def parse_yaml_policy(text: str) -> RepoLayer:
    keys = [(key, key in LIST_KEYS) for key in POLICY_KEYS]
    found = _policy_yaml_values(text, keys)
    if found is None:
        raise RepoConfigError(subset_text(_shared_yaml_refusal(text, keys)))
    layer: RepoLayer = {}
    for key in POLICY_KEYS:
        items = [item.strip() for item in found.get(key) or [] if item.strip()]
        if key in LIST_KEYS and items:
            values = frozenset(items)
            layer[key] = normalize_login_set(values) if key in LOGIN_KEYS else values
        elif items:
            layer[key] = items[0]
        if not layer.get(key) and yaml_writes(text, key):
            raise RepoConfigError(
                fix_text(
                    f"{key} is not a list with an item",
                    f"write {key} with one `- ` item on each line below it",
                )
                if key in LIST_KEYS
                else scalar_text(key)
            )
    method = layer.get("babysit_merge_method")
    if method is not None and method not in MERGE_METHODS:
        raise RepoConfigError(
            choice_text("babysit_merge_method", str(method), MERGE_METHODS)
        )
    return layer


def _fallback_set(fallback: Mapping[str, str], key: str) -> frozenset[str]:
    values = _split_list([fallback.get(key, "")])
    return normalize_login_set(values) if key in LOGIN_KEYS else values


def _repo_set(repo: RepoLayer, key: str) -> frozenset[str] | None:
    value = repo.get(key)
    return value if isinstance(value, frozenset) else None


def _repo_scalar(repo: RepoLayer, key: str) -> str | None:
    value = repo.get(key)
    return value if isinstance(value, str) else None


def merge_repo_config(
    repo: RepoLayer, raw_fallback: Mapping[str, str | None]
) -> EffectiveConfig:
    fallback = {k: v for k, v in raw_fallback.items() if v and v.strip()}
    used: set[str] = set()
    notes: list[str] = []

    unions: dict[str, frozenset[str]] = {}
    for key in UNION_KEYS:
        unions[key] = _fallback_set(fallback, key) | (
            _repo_set(repo, key) or frozenset()
        )
        if key in fallback:
            used.add(key)

    skip = _fallback_set(fallback, SKIP_DOWNGRADE)
    repo_skip = _repo_set(repo, SKIP_DOWNGRADE)
    if repo_skip is not None:
        skip &= repo_skip

    if REVIEW_BOTS in repo or REVIEW_SETTLE in repo:
        notes.append(
            f"{REVIEW_BOTS} and {REVIEW_SETTLE} are userConfig-only, so the "
            "repository's declaration is ignored"
        )
    bots = _fallback_set(fallback, REVIEW_BOTS) if REVIEW_BOTS in fallback else None
    if TRIGGER_PHRASE in repo:
        notes.append(
            f"{TRIGGER_PHRASE} is userConfig-only, so the repository's "
            "declaration is ignored"
        )

    overrides: dict[str, str | None] = {}
    for key in OVERRIDE_KEYS:
        overrides[key] = _repo_scalar(repo, key)
        if overrides[key] is None and key in fallback:
            overrides[key] = fallback[key]
            used.add(key)

    return EffectiveConfig(
        merge_method=overrides["babysit_merge_method"],
        merge_block_labels=unions["babysit_merge_block_labels"],
        extra_dependency_manager_logins=unions[
            "babysit_extra_dependency_manager_logins"
        ],
        approval_downgrade_logins=unions["babysit_approval_downgrade_logins"],
        skip_downgrade_logins=skip,
        review_trigger_phrase=fallback.get(TRIGGER_PHRASE),
        review_bot_logins=bots,
        review_settle_minutes=fallback.get(REVIEW_SETTLE),
        review_gate_context=overrides["babysit_review_gate_context"],
        ci_gateway_context=overrides["babysit_ci_gateway_context"],
        fallback_keys_used=frozenset(used),
        notes=tuple(notes),
    )


def fallback_from_args(args: object) -> dict[str, str | None]:
    fallback = {key: getattr(args, dest, None) for key, dest in FLAG_DESTS.items()}
    if fallback["babysit_merge_method"] == "auto":
        fallback["babysit_merge_method"] = None
    return fallback


def _contents_readable(gh_runner: GhRunner, owner: str, name: str) -> bool:
    try:
        return gh_runner(["api", f"repos/{owner}/{name}/contents"]).returncode == 0
    except (RuntimeError, ValueError, OSError):
        return False


def _fetch_file(
    owner_repo: str, path: str, gh_runner: GhRunner | None = None
) -> str | None:
    gh_runner = gh_runner or gh_capture
    owner, _, name = owner_repo.partition("/")
    if not is_owner_repo_pair(owner, name):
        raise RepoConfigError(f"not an owner/repo pair: {owner_repo!r}")
    try:
        proc = gh_runner(["api", f"repos/{owner}/{name}/contents/{path}"])
    except (RuntimeError, ValueError, OSError) as exc:
        raise RepoConfigError(f"{owner_repo}: {path} fetch failed: {exc}") from exc
    if proc.returncode != 0:
        stderr = proc.stderr or ""
        if gh_http_status(stderr) == 404:
            if _contents_readable(gh_runner, owner, name):
                return None
            raise RepoConfigError(
                f"{owner_repo}: {path} answered 404 and the repository "
                "contents are not readable, so the file may exist but be hidden "
                "from this token"
            )
        detail = stderr.strip() or f"exit {proc.returncode}"
        raise RepoConfigError(f"{owner_repo}: {path} fetch failed: {detail}")
    try:
        payload = json.loads(proc.stdout)
        if not (
            is_json_object(payload)
            and payload.get("type") == "file"
            and payload.get("encoding") == "base64"
            and payload.get("content")
        ):
            raise ValueError("response is not a base64 file payload")
        return base64.b64decode(str(payload["content"])).decode("utf-8")
    except ValueError as exc:
        raise RepoConfigError(f"{owner_repo}: {path} unreadable: {exc}") from exc


def _fetch_config_file(
    owner_repo: str, gh_runner: GhRunner | None = None
) -> tuple[str | None, str]:
    for path in YAML_CONFIG_PATHS:
        text = _fetch_file(owner_repo, path, gh_runner)
        if text is not None:
            return text, path
    return None, YAML_CONFIG_PATHS[0]


def fetch_repo_config(
    owner_repo: str,
    gh_runner: GhRunner | None = None,
) -> RepoLayer:
    yaml_text, _ = _fetch_config_file(owner_repo, gh_runner)
    if yaml_text is None:
        return {}
    try:
        layer = parse_yaml_policy(yaml_text)
    except RepoConfigError as exc:
        raise RepoConfigError(f"{owner_repo}: {exc}") from exc
    ignored = (key for key in USER_CONFIG_ONLY_KEYS if yaml_writes(yaml_text, key))
    return {**layer, **dict.fromkeys(ignored, "")}


_cache: dict[str, RepoLayer | RepoConfigError] = {}
_noted: set[str] = set()


def reset_cache() -> None:
    _cache.clear()
    _noted.clear()


def _note_once(token: str, message: str) -> None:
    if token not in _noted:
        _noted.add(token)
        print(f"babysit-prs: {message}", file=sys.stderr)


def resolve(
    owner_repo: str,
    fallback: Mapping[str, str | None],
    gh_runner: GhRunner | None = None,
) -> EffectiveConfig:
    cache_key = owner_repo.casefold()
    if cache_key not in _cache:
        try:
            _cache[cache_key] = fetch_repo_config(owner_repo, gh_runner)
        except RepoConfigError as exc:
            _cache[cache_key] = exc
    layer = _cache[cache_key]
    if isinstance(layer, RepoConfigError):
        raise layer
    effective = merge_repo_config(layer, fallback)
    for note in effective.notes:
        _note_once(f"{cache_key}:{note}", f"{owner_repo}: {note}")
    for key in sorted(effective.fallback_keys_used):
        _note_once(
            key,
            f"the userConfig value for {key} is deprecated; set {key} in each "
            f"target repository's tracked {YAML_CONFIG_PATHS[0]} instead",
        )
    return effective


@dataclass(frozen=True)
class LoopConfig:
    values: Mapping[str, str]
    sources: Mapping[str, str]
    adopted: bool


def _loop_value(key: str, value: str, owner_repo: str) -> str:
    allowed = LOOP_KEYS[key]
    if allowed is None:
        if not re.fullmatch(r"[1-9][0-9]*", value):
            problem = fix_text(
                f"{key} {value!r} is not a positive integer",
                f"write such a number, in digits with no leading zero, for {key}",
            )
            raise RepoConfigError(f"{owner_repo}: {problem}")
    elif value not in allowed:
        raise RepoConfigError(f"{owner_repo}: {choice_text(key, value, allowed)}")
    return value


def _shared_yaml_values(
    text: str, keys: list[tuple[str, bool]], *, keep_slash: bool = False
) -> dict[str, list[str]] | None:
    import babysit_merge_policy_types as policy_types
    import babysit_merge_policy_yaml as policy_yaml

    try:
        return policy_yaml._concern_values(text, keys, keep_slash=keep_slash)
    except policy_types.PolicyReadError as exc:
        raise RepoConfigError(f"{YAML_CONFIG_PATH}: {exc}") from exc


def _shared_yaml_refusal(text: str, keys: list[tuple[str, bool]]) -> str:
    import babysit_merge_policy_types as policy_types
    import babysit_merge_policy_yaml as policy_yaml

    try:
        return policy_yaml.yaml_refusal(text, keys)
    except policy_types.PolicyReadError as exc:
        raise RepoConfigError(f"{YAML_CONFIG_PATH}: {exc}") from exc


def _policy_yaml_values(
    text: str, keys: list[tuple[str, bool]]
) -> dict[str, list[str]] | None:
    return _shared_yaml_values(text, keys, keep_slash=True)


def resolve_loop_keys(
    owner_repo: str,
    gh_runner: GhRunner | None = None,
) -> LoopConfig:
    values: dict[str, str] = {}
    sources: dict[str, str] = {}
    adopted = False
    yaml_text, yaml_path = _fetch_config_file(owner_repo, gh_runner)
    if yaml_text is not None:
        keys = [(key, False) for key in LOOP_KEYS]
        found = _shared_yaml_values(yaml_text, keys)
        if found is None:
            refused = _shared_yaml_refusal(yaml_text, keys)
            raise RepoConfigError(
                f"{owner_repo}: {subset_text(refused, path=yaml_path)}"
            )
        for key in LOOP_KEYS:
            items = found.get(key) or []
            if items:
                values[key] = _loop_value(key, items[0], owner_repo)
                sources[key] = yaml_path
            elif yaml_writes(yaml_text, key):
                raise RepoConfigError(
                    f"{owner_repo}: {scalar_text(key, path=yaml_path)}"
                )
        adopted = bool(values or LOOP_YAML_KEY_RE.search(yaml_text))
    defaults = {
        **LOOP_DEFAULTS,
        LOOP_MERGE: "c2-mechanical" if adopted else "human-only",
    }
    return LoopConfig(
        values={key: values.get(key, defaults[key]) for key in LOOP_KEYS},
        sources={key: sources.get(key, DEFAULT_LAYER) for key in LOOP_KEYS},
        adopted=adopted,
    )


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Resolve babysit configuration from a target repository's "
        "default branch.",
        allow_abbrev=False,
    )
    commands = parser.add_subparsers(dest="command", required=True)
    loop = commands.add_parser(
        "loop-keys",
        help="print the four babysit_loop_* keys as JSON, with the layer that "
        f"supplied each: {YAML_CONFIG_PATH} or {DEFAULT_LAYER}; "
        "exit 1 when the repository's config cannot be read",
        allow_abbrev=False,
    )
    loop.add_argument("repo", metavar="OWNER/REPO")
    args = parser.parse_args(argv)
    try:
        resolved = resolve_loop_keys(args.repo)
    except RepoConfigError as exc:
        print(f"babysit-prs: {exc}", file=sys.stderr)
        return 1
    report = {
        "repository": args.repo,
        "adopted": resolved.adopted,
        "values": dict(resolved.values),
        "sources": dict(resolved.sources),
    }
    print(json.dumps(report, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
