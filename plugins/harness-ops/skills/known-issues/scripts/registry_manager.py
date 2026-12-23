#!/usr/bin/env python3
"""Manage registry.json for the /known-issues skill.

Zero external dependencies — stdlib only.

Usage:
    python registry_manager.py [--data-dir DIR] [--dry-run] <action> [args] [--flags]

Actions:
    list      List issues, optionally filtered
    get       Find issue by number or fuzzy query
    add       Add new issue to registry
    update    Update fields on existing issue
    remove    Remove issue by number
    validate  Schema validation of registry.json
    stats     Summary dashboard

Exit codes:
    0 = success
    1 = not found
    2 = validation / input error
"""

from __future__ import annotations

import argparse
import csv
import json
import os
import re
import sys
import tempfile
from collections import Counter
from datetime import date, datetime
from pathlib import Path
from typing import Any, NamedTuple, cast

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "lib"))

import claude_config_dir

VALID_CATEGORIES: set[str] = {
    "blocking",
    "degraded",
    "cosmetic",
    "fixed",
    "feature-request",
    "informational",
}

VALID_STATUSES: set[str] = {"open", "closed"}

REQUIRED_FIELDS: set[str] = {
    "number",
    "repo",
    "title",
    "url",
    "category",
    "status",
    "feature",
    "impact",
    "last_checked",
    "added",
}

REGISTRY_FILENAME = "registry.json"

_MUTATING_ACTIONS = frozenset({"add", "update", "remove"})


def load_registry(data_dir: Path) -> dict[str, Any]:
    path = data_dir / REGISTRY_FILENAME
    if not path.exists():
        return {"version": 1, "schema_notes": "", "issues": []}
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (json.JSONDecodeError, OSError) as exc:
        print(f"Error reading {path}: {exc}", file=sys.stderr)
        sys.exit(2)
    if not isinstance(data, dict) or not isinstance(data.get("issues"), list):
        print(
            f"Invalid schema: 'issues' must be a list in {path}",
            file=sys.stderr,
        )
        sys.exit(2)
    return data


def save_registry(data_dir: Path, data: dict[str, Any]) -> None:
    data_dir.mkdir(parents=True, exist_ok=True)
    target = data_dir / REGISTRY_FILENAME
    with tempfile.NamedTemporaryFile(
        mode="w",
        encoding="utf-8",
        suffix=".tmp",
        prefix=".registry_",
        dir=data_dir,
        delete=False,
    ) as tmp_fd:
        temp_path = Path(tmp_fd.name)
        try:
            json.dump(data, tmp_fd, indent=2)
            tmp_fd.write("\n")
            tmp_fd.flush()
            os.fsync(tmp_fd.fileno())
        except Exception:
            temp_path.unlink(missing_ok=True)
            raise
    try:
        temp_path.replace(target)
    except Exception:
        temp_path.unlink(missing_ok=True)
        raise


def find_by_key(
    issues: list[dict[str, Any]],
    number: int,
    repo: str | None = None,
) -> list[dict[str, Any]]:
    """Match by issue number, narrowed by repo when given.

    GitHub issue numbers are only unique within a repo, so identity is
    (repo, number); a bare number may legitimately match several entries.
    """
    matches = [i for i in issues if i.get("number") == number]
    if repo is not None:
        matches = [i for i in matches if i.get("repo") == repo]
    return matches


def _searchable_text(issue: dict[str, Any]) -> str:
    parts = [
        str(issue.get("number", "")),
        issue.get("title", ""),
        issue.get("feature", ""),
        issue.get("impact", ""),
        issue.get("workaround", "") or "",
        issue.get("blocked_work", "") or "",
    ]
    return " ".join(parts).lower()


def find_by_query(
    issues: list[dict[str, Any]],
    query: str,
) -> list[dict[str, Any]]:
    query_lower = query.lower()
    return [i for i in issues if query_lower in _searchable_text(i)]


def _sole_match(
    action: str,
    issues: list[dict[str, Any]],
    number: int,
    repo: str | None,
) -> tuple[dict[str, Any] | None, dict[str, Any]]:
    """The one issue the key names, else None and the error reply."""
    matches = find_by_key(issues, number, repo)
    if not matches:
        return None, _not_found(action, f"No issue with number {number}")
    if len(matches) > 1:
        return None, _ambiguous(action, number, matches)
    return matches[0], {}


def _today() -> date:
    return datetime.now().astimezone().date()


def _is_stale(
    issue: dict[str, Any],
    today: date,
    days: int,
    *,
    missing_is_stale: bool,
) -> bool:
    checked = issue.get("last_checked")
    if not checked:
        return missing_is_stale
    try:
        return (today - date.fromisoformat(checked)).days >= days
    except (ValueError, TypeError):
        return True


def _validate_issue_dates(issue: dict[str, Any], prefix: str) -> list[str]:
    errors: list[str] = []
    for date_field in ("last_checked", "added"):
        val = issue.get(date_field)
        if val is not None:
            try:
                date.fromisoformat(val)
            except (ValueError, TypeError):
                errors.append(f"{prefix}: invalid date in '{date_field}': {val}")

    closed = issue.get("closedAt")
    if closed is not None:
        try:
            datetime.fromisoformat(str(closed).replace("Z", "+00:00"))
        except (ValueError, TypeError):
            errors.append(f"{prefix}: invalid date/datetime in 'closedAt': {closed}")
    return errors


def validate_issue(issue: dict[str, Any], index: int) -> list[str]:
    prefix = f"issues[{index}]"
    errors = [
        f"{prefix}: missing required field '{field}'"
        for field in REQUIRED_FIELDS
        if field not in issue
    ]

    num = issue.get("number")
    if num is not None and not isinstance(num, int):
        errors.append(f"{prefix}: 'number' must be int, got {type(num).__name__}")

    cat = issue.get("category")
    if cat is not None and cat not in VALID_CATEGORIES:
        valid = ", ".join(sorted(VALID_CATEGORIES))
        errors.append(f"{prefix}: invalid category '{cat}'. Valid: {valid}")

    status = issue.get("status")
    if status is not None and status not in VALID_STATUSES:
        valid = ", ".join(sorted(VALID_STATUSES))
        errors.append(f"{prefix}: invalid status '{status}'. Valid: {valid}")

    url = issue.get("url", "")
    if url and not url.startswith("https://github.com/"):
        errors.append(f"{prefix}: url must start with https://github.com/")

    errors.extend(_validate_issue_dates(issue, prefix))

    for list_field in ("affected_files", "related"):
        val = issue.get(list_field)
        if val is not None and not isinstance(val, list):
            errors.append(f"{prefix}: '{list_field}' must be a list")

    return errors


def _result(status: str, action: str, message: str, data: Any) -> dict[str, Any]:
    return {"status": status, "action": action, "message": message, "data": data}


def _ok(action: str, message: str, data: Any) -> dict[str, Any]:
    return _result("ok", action, message, data)


def _not_found(action: str, message: str) -> dict[str, Any]:
    return _result("not_found", action, message, {})


def _error(action: str, message: str, data: Any = None) -> dict[str, Any]:
    return _result("error", action, message, data if data is not None else {})


def _invalid_choice(
    action: str, field: str, value: str, valid: set[str]
) -> dict[str, Any]:
    choices = ", ".join(sorted(valid))
    return _error(action, f"Invalid {field} '{value}'. Valid: {choices}")


def _ambiguous(
    action: str, number: int, matches: list[dict[str, Any]]
) -> dict[str, Any]:
    repos = ", ".join(str(i.get("repo")) for i in matches)
    return _error(
        action, f"#{number} is ambiguous across repos ({repos}) — pass --repo"
    )


def action_list(
    issues: list[dict[str, Any]],
    *,
    category_filter: str | None = None,
    status_filter: str | None = None,
    feature_filter: str | None = None,
    stale_days: int | None = None,
) -> dict[str, Any]:
    filtered = issues

    if category_filter:
        filtered = [i for i in filtered if i.get("category") == category_filter]
    if status_filter:
        filtered = [i for i in filtered if i.get("status") == status_filter]
    if feature_filter:
        feat = feature_filter.lower()
        filtered = [i for i in filtered if feat in (i.get("feature", "")).lower()]
    if stale_days is not None:
        today = _today()
        filtered = [
            i
            for i in filtered
            if _is_stale(i, today, stale_days, missing_is_stale=True)
        ]

    return _ok(
        "list",
        f"Found {len(filtered)} issues",
        {
            "issues": filtered,
            "total": len(filtered),
        },
    )


def action_get(
    issues: list[dict[str, Any]],
    query: str,
    repo: str | None = None,
) -> dict[str, Any]:
    try:
        number = int(query)
        matches = find_by_key(issues, number, repo)
        if len(matches) == 1:
            return _ok("get", f"Found issue #{number}", {"issue": matches[0]})
        if matches:
            return _ok(
                "get",
                f"#{number} matches {len(matches)} repos — pass --repo",
                {"issues": matches, "count": len(matches)},
            )
        return _not_found("get", f"No issue with number {number}")
    except ValueError:
        pass

    matches = find_by_query(issues, query)
    if not matches:
        return _not_found("get", f"No issue matching '{query}'")
    if len(matches) == 1:
        return _ok("get", "Found 1 issue", {"issue": matches[0]})
    return _ok(
        "get",
        f"Found {len(matches)} issues",
        {"issues": matches, "count": len(matches)},
    )


class AddIssueInput(NamedTuple):
    number: int
    repo: str
    title: str
    url: str
    category: str
    feature: str
    impact: str
    status: str = "open"
    workaround: str | None = None
    affected_files: list[str] | None = None
    blocked_work: str | None = None
    related: list[int] | None = None


def action_add(
    data: dict[str, Any],
    issue: AddIssueInput,
) -> dict[str, Any]:
    if issue.category not in VALID_CATEGORIES:
        return _invalid_choice("add", "category", issue.category, VALID_CATEGORIES)
    if issue.status not in VALID_STATUSES:
        return _invalid_choice("add", "status", issue.status, VALID_STATUSES)
    if find_by_key(data["issues"], issue.number, issue.repo):
        return _error("add", f"Duplicate: {issue.repo}#{issue.number} already exists")

    today = _today().isoformat()
    new_issue: dict[str, Any] = {
        "number": issue.number,
        "repo": issue.repo,
        "title": issue.title,
        "url": issue.url,
        "category": issue.category,
        "status": issue.status,
        "feature": issue.feature,
        "impact": issue.impact,
        "workaround": issue.workaround,
        "affected_files": issue.affected_files or [],
        "blocked_work": issue.blocked_work,
        "last_checked": today,
        "added": today,
    }
    if issue.related:
        new_issue["related"] = issue.related

    data["issues"].append(new_issue)
    return _ok("add", f"Added issue #{issue.number}", {"issue": new_issue})


def action_update(
    data: dict[str, Any],
    number: int,
    repo: str | None = None,
    **updates: Any,
) -> dict[str, Any]:
    issue, error = _sole_match("update", data["issues"], number, repo)
    if issue is None:
        return error

    if "category" in updates and updates["category"] not in VALID_CATEGORIES:
        return _invalid_choice(
            "update", "category", updates["category"], VALID_CATEGORIES
        )
    if "status" in updates and updates["status"] not in VALID_STATUSES:
        return _invalid_choice("update", "status", updates["status"], VALID_STATUSES)

    changed: list[str] = []
    for key, value in updates.items():
        if value is not None and issue.get(key) != value:
            issue[key] = value
            changed.append(key)

    if not changed:
        return _ok("update", f"Issue #{number}: no changes", {"issue": issue})
    return _ok(
        "update",
        f"Issue #{number}: updated {', '.join(changed)}",
        {"issue": issue, "changed": changed},
    )


def action_remove(
    data: dict[str, Any],
    number: int,
    repo: str | None = None,
) -> dict[str, Any]:
    issue, error = _sole_match("remove", data["issues"], number, repo)
    if issue is None:
        return error
    data["issues"] = [i for i in data["issues"] if i is not issue]
    return _ok("remove", f"Removed issue #{number}", {"removed": issue})


def action_validate(
    issues: list[dict[str, Any]],
) -> dict[str, Any]:
    all_errors: list[str] = []
    keys_seen: set[tuple[str, int]] = set()

    for idx, issue in enumerate(issues):
        errors = validate_issue(issue, idx)
        all_errors.extend(errors)

        num = issue.get("number")
        if isinstance(num, int):
            key = (str(issue.get("repo", "")), num)
            if key in keys_seen:
                all_errors.append(f"issues[{idx}]: duplicate (repo, number) {key}")
            keys_seen.add(key)

    if all_errors:
        return _error(
            "validate",
            f"Found {len(all_errors)} validation errors",
            {"errors": all_errors, "total_issues": len(issues)},
        )
    return _ok(
        "validate",
        f"All {len(issues)} issues pass validation",
        {"total_issues": len(issues)},
    )


def action_stats(
    issues: list[dict[str, Any]],
) -> dict[str, Any]:
    by_category: Counter[str] = Counter(i.get("category", "unknown") for i in issues)
    by_status: Counter[str] = Counter(i.get("status", "unknown") for i in issues)
    today = _today()
    stale_count = sum(_is_stale(i, today, 8, missing_is_stale=False) for i in issues)

    blocking = [
        {
            "number": i["number"],
            "title": i.get("title", ""),
            "feature": i.get("feature", ""),
        }
        for i in issues
        if i.get("category") == "blocking" and i.get("status") == "open"
    ]

    parts = [f"{len(issues)} issues", f"{stale_count} stale (>7d)"]
    if blocking:
        parts.append(f"{len(blocking)} open blocking")

    return _ok(
        "stats",
        ", ".join(parts),
        {
            "total": len(issues),
            "by_category": dict(by_category),
            "by_status": dict(by_status),
            "stale_count": stale_count,
            "open_blocking": blocking,
        },
    )


def _data_dir_option(value: str) -> Path | None:
    """argparse type for --data-dir.

    pathlib.Path("") normalizes to Path("."), and Path(".").resolve() is the
    current directory. An empty argument is "not given", matching the shell
    guards' [[ -n ]] check, so it falls through to the inherited-or-default
    chain instead of landing on the working directory.
    """
    if value == "":
        return None
    return Path(value)


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Manage registry.json for the /known-issues skill.",
    )
    parser.add_argument(
        "--data-dir",
        type=_data_dir_option,
        default=None,
        help="Override path to registry.json directory",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="add/update/remove: report the result without writing registry.json",
    )
    sub = parser.add_subparsers(dest="action", required=True)

    p_list = sub.add_parser("list", help="List issues, optionally filtered")
    p_list.add_argument("--category", choices=sorted(VALID_CATEGORIES))
    p_list.add_argument("--status", choices=sorted(VALID_STATUSES))
    p_list.add_argument("--feature", help="Filter by feature substring")
    p_list.add_argument(
        "--stale",
        type=int,
        metavar="DAYS",
        help="Only issues not checked in N days",
    )

    p_get = sub.add_parser("get", help="Find issue by number or fuzzy query")
    p_get.add_argument("query", help="Issue number (int) or search text")
    p_get.add_argument("--repo", help="owner/repo (disambiguates a bare number)")

    p_add = sub.add_parser("add", help="Add new issue to registry", allow_abbrev=False)
    p_add.add_argument("number", type=int, help="GitHub issue number")
    p_add.add_argument("--repo", required=True, help="owner/repo")
    p_add.add_argument(
        "--title-from",
        dest="title_from",
        type=Path,
        required=True,
        metavar="RESULTS_TSV",
        help="Take the title from this issue's current_title in check-all-results.tsv",
    )
    p_add.add_argument("--url", required=True, help="Issue URL")
    p_add.add_argument(
        "--category",
        required=True,
        choices=sorted(VALID_CATEGORIES),
    )
    p_add.add_argument("--feature", required=True, help="Feature area")
    p_add.add_argument("--impact", required=True, help="Impact description")
    p_add.add_argument(
        "--status",
        default="open",
        choices=sorted(VALID_STATUSES),
    )
    p_add.add_argument("--workaround", help="Known workaround")
    p_add.add_argument(
        "--affected-files",
        help="Comma-separated file paths",
    )
    p_add.add_argument("--blocked-work", help="What work is blocked")
    p_add.add_argument(
        "--related",
        help="Comma-separated related issue numbers",
    )

    p_up = sub.add_parser("update", help="Update existing issue")
    p_up.add_argument("number", type=int, help="Issue number to update")
    p_up.add_argument("--repo", help="owner/repo (disambiguates a bare number)")
    p_up.add_argument(
        "--title-from",
        dest="title_from",
        type=Path,
        metavar="RESULTS_TSV",
        help="Set the title to this issue's current_title in check-all-results.tsv",
    )
    p_up.add_argument("--category", choices=sorted(VALID_CATEGORIES))
    p_up.add_argument("--status", choices=sorted(VALID_STATUSES))
    p_up.add_argument("--stateReason", help="Reason for closure")
    p_up.add_argument("--closedAt", help="Closure date (YYYY-MM-DD)")
    p_up.add_argument("--workaround", help="Updated workaround")
    p_up.add_argument(
        "--blocked-work",
        dest="blocked_work",
        help="Updated blocked work",
    )
    p_up.add_argument("--impact", help="Updated impact")
    p_up.add_argument(
        "--last-checked",
        dest="last_checked",
        help="Date last checked (YYYY-MM-DD), default: today",
    )
    p_up.add_argument(
        "--affected-files",
        dest="affected_files",
        help="Comma-separated file paths (replaces existing)",
    )
    p_up.add_argument(
        "--related",
        help="Comma-separated related issue numbers (replaces existing)",
    )

    p_rm = sub.add_parser("remove", help="Remove issue by (repo, number)")
    p_rm.add_argument("number", type=int, help="Issue number to remove")
    p_rm.add_argument("--repo", help="owner/repo (disambiguates a bare number)")

    sub.add_parser("validate", help="Validate registry.json schema")

    sub.add_parser("stats", help="Summary dashboard")

    return parser


def _parse_csv_strings(raw: str | None) -> list[str] | None:
    if not raw:
        return None
    return [s.strip() for s in raw.split(",") if s.strip()]


def _parse_csv_ints(raw: str | None) -> list[int] | None:
    if not raw:
        return None
    result: list[int] = []
    for s in raw.split(","):
        s = s.strip()
        if s:
            try:
                result.append(int(s))
            except ValueError:
                print(f"Warning: ignoring non-integer '{s}'", file=sys.stderr)
    return result or None


def _results_title(results: Path, number: int, repo: str | None) -> str:
    """The current_title check-all.sh recorded for repo#number.

    Read from the results file so an issue title, which anyone who can edit
    the issue controls, never passes through a shell command line.
    """
    title = ""
    if repo:
        try:
            with results.open(encoding="utf-8", newline="") as fh:
                rows = csv.DictReader(fh, delimiter="\t", quoting=csv.QUOTE_NONE)
                for row in rows:
                    if row.get("number") == str(number) and row.get("repo") == repo:
                        title = (row.get("current_title") or "").strip()
                        break
        except OSError as exc:
            print(f"--title-from: cannot read {results}: {exc}", file=sys.stderr)
            sys.exit(2)
    if not title:
        print(
            f"--title-from: no current_title for {repo}#{number} in {results}"
            " (--title-from needs --repo)",
            file=sys.stderr,
        )
        sys.exit(2)
    return title


def output_result(
    result: dict[str, Any],
    exit_code: int = 0,
) -> None:
    print(json.dumps(result, indent=2))
    sys.exit(exit_code)


PLUGIN_ROOT = Path(__file__).resolve().parents[3]


def plugin_data_id(plugin_root: str | Path) -> str:
    """This plugin's data directory name, as Claude Code names it.

    The plugin id `<name>@<marketplace>` with every character outside
    A-Za-z0-9_- replaced by `-`. The marketplace comes from an install at
    <config>/plugins/cache/<marketplace>/<name>/<version>, the layout
    lib/plugin-options.mjs resolveInstall reads; anywhere else is a
    --plugin-dir session, whose plugin id ends in @inline.
    """
    parts = str(plugin_root).replace("\\", "/").split("/")
    tail = parts[-4:]
    cached = (
        len(parts) > 4 and parts[-5] == "plugins" and tail[0] == "cache" and all(tail)
    )
    marketplace = tail[1] if cached else "inline"
    return re.sub(r"[^A-Za-z0-9_-]", "-", f"harness-ops@{marketplace}")


def resolve_data_dir(cli_data_dir: Path | None) -> Path:
    """Resolve the registry directory.

    Precedence: --data-dir flag, then an inherited CLAUDE_PLUGIN_DATA whose
    last path segment names this plugin, then its conventional location under
    plugins/data/ in CLAUDE_CONFIG_DIR, else ~/.claude (plugin_data_id). The Bash tool does not carry this plugin's
    CLAUDE_PLUGIN_DATA, and another plugin's SessionStart hook can export its
    own data directory under that name, so any other inherited value is
    ignored. Never the plugin's own install directory: that is replaced on
    every update.
    """
    if cli_data_dir:
        if "${" in str(cli_data_dir) or "<plugin-data>" in str(cli_data_dir):
            sys.exit(f"--data-dir got an unsubstituted placeholder: {cli_data_dir}")
        return cli_data_dir.resolve()
    env_dir = os.environ.get("CLAUDE_PLUGIN_DATA", "")
    segment = Path(env_dir.rstrip("/\\")).name if env_dir else ""
    if segment == "harness-ops" or segment.startswith("harness-ops-"):
        return Path(env_dir).resolve()
    config_dir: Path = cast(Any, claude_config_dir).resolve_claude_config_dir()
    return config_dir / "plugins" / "data" / plugin_data_id(PLUGIN_ROOT)


def _build_update_kwargs(args: argparse.Namespace) -> dict[str, Any]:
    updates: dict[str, Any] = {
        "last_checked": args.last_checked or _today().isoformat(),
    }
    if args.title_from:
        updates["title"] = _results_title(args.title_from, args.number, args.repo)
    for key in (
        "category",
        "status",
        "stateReason",
        "closedAt",
        "workaround",
        "impact",
        "blocked_work",
    ):
        if value := getattr(args, key):
            updates[key] = value
    if args.affected_files:
        updates["affected_files"] = _parse_csv_strings(args.affected_files)
    if args.related:
        updates["related"] = _parse_csv_ints(args.related)
    return updates


def _dispatch_action(args: argparse.Namespace, data: dict[str, Any]) -> dict[str, Any]:
    issues = data["issues"]
    match args.action:
        case "stats":
            return action_stats(issues)
        case "list":
            return action_list(
                issues,
                category_filter=args.category,
                status_filter=args.status,
                feature_filter=args.feature,
                stale_days=args.stale,
            )
        case "get":
            return action_get(issues, args.query, repo=args.repo)
        case "add":
            return action_add(
                data,
                AddIssueInput(
                    number=args.number,
                    repo=args.repo,
                    title=_results_title(args.title_from, args.number, args.repo),
                    url=args.url,
                    category=args.category,
                    feature=args.feature,
                    impact=args.impact,
                    status=args.status,
                    workaround=args.workaround,
                    affected_files=_parse_csv_strings(args.affected_files),
                    blocked_work=args.blocked_work,
                    related=_parse_csv_ints(args.related),
                ),
            )
        case "update":
            return action_update(
                data, args.number, repo=args.repo, **_build_update_kwargs(args)
            )
        case "remove":
            return action_remove(data, args.number, repo=args.repo)
        case "validate":
            return action_validate(issues)
        case _:
            msg = f"Unknown action: {args.action}"
            raise ValueError(msg)


def main() -> None:
    parser = build_parser()
    args = parser.parse_args()
    data_dir = resolve_data_dir(args.data_dir)

    data = load_registry(data_dir)
    result = _dispatch_action(args, data)

    if args.action in _MUTATING_ACTIONS and result["status"] == "ok":
        if args.dry_run:
            result["dry_run"] = True
        else:
            try:
                save_registry(data_dir, data)
            except OSError as exc:
                print(
                    f"Error writing {data_dir / REGISTRY_FILENAME}: {exc}",
                    file=sys.stderr,
                )
                sys.exit(2)

    exit_code = {"not_found": 1, "error": 2}.get(result["status"], 0)
    output_result(result, exit_code)


if __name__ == "__main__":
    main()
