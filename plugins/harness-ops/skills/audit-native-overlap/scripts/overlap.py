#!/usr/bin/env python3
"""Native-overlap detection, registry generation, and freshness self-check.

Three subcommands over one committed store:

  detect      Merge an inventory JSON (native side) with a repo-tree scan of
              plugin components (target side) and the seeded candidate pairs,
              and emit candidate rows. Emits candidates only - never verdicts.
  generate    Render the store into the marker-fenced registry view.
              `--check` regenerates and diffs instead of writing.
  self-check  Deterministic freshness gate over the store, the view, and the
              baked lines in components.
  dismiss     Record a ruling that a candidate pair is not an overlap,
              fingerprinting both sides' scored text so `detect` suppresses
              the pair until either side's text changes.

Requires Python 3.11+ and nothing else - stdlib only, matching the sibling
inventory extractor's no-third-party discipline.

EXIT CODES - a deliberate divergence, stated so it never reads as an accident.
The repo's shell gates use 0 clean / 1 findings / 2 usage-or-environment error.
This script instead follows the sibling `inventory.py --self-check` contract,
because a consumer wiring both into one lane needs one taxonomy for "the data
is stale but honest":

  0  ok        - everything checked passed
  1  broken    - a defect the registry owns: malformed store, missing trigger,
                 view drift, baked line with no store row, non-defer extraction
                 row whose component carries no Boundary section naming it
  3  degraded  - checked what could be checked; something was not locally
                 decidable (no CLI on PATH) or is stale-but-honest (recorded
                 extraction version differs from the current build)
  2  argparse  - reserved for usage errors, so a mistyped flag can never be
                 mistaken for a degraded run

A degraded run is a passing run for gate purposes. The conditions it reports -
an upstream release the registry does not own, an absent CLI - are not defects
in the data, and a chronically red gate on a condition nobody can fix here is
worse than an annotated pass.
"""

from __future__ import annotations

import argparse
import datetime
import hashlib
import json
import re
import shutil
import subprocess
import sys
from collections import Counter
from collections.abc import Iterable
from pathlib import Path
from typing import Any, NamedTuple

_LIB_DIR = Path(__file__).resolve().parents[3] / "lib"
if str(_LIB_DIR) not in sys.path:
    sys.path.insert(0, str(_LIB_DIR))

import discover  # noqa: E402  (sibling module; the script's own directory is on sys.path)
from registrations import registrations_of  # noqa: E402  (path set above; plugin-bundled module)

MIN_PYTHON = (3, 11)

STORE_SCHEMA = 1
PAIRS_SCHEMA = 1
INVENTORY_SCHEMA = 1

INVENTORY_KEYS = ("builtin_commands", "bundled_skills", "plugin_backed", "integrity")

VERDICTS = ("prefer-native", "prefer-ours", "complementary", "superseded", "defer")
NATIVE_CLASSES = (
    "builtin-command",
    "bundled-skill",
    "bundled-workflow",
    "plugin-backed-builtin",
    "builtin-agent",
    "builtin-tool",
    "session-skill",
    "marketplace-plugin",
)
OBSERVATION_CLASSES = ("extraction", "live-roster", "upstream-source")
COMPONENT_KINDS = ("skill", "agent")
NATIVE_MARKERS = ("hidden", "gated", "model-invocation-disabled")
INTEGRATIONS = ("route", "wrap", "suggest")
ROUTE_OR_WRAP_CLASSES = (
    "bundled-skill",
    "plugin-backed-builtin",
    "marketplace-plugin",
)
INVOCATION_MODE_RE = re.compile(
    r"model[- ]invoc|disableModelInvocation|Skill[- ]tool|local-jsx|"
    r"invocation mode|non-prompt|command type",
    re.IGNORECASE,
)
SUGGEST_SHAPE_RE = re.compile(
    r"If /([A-Za-z0-9][A-Za-z0-9-]*) is available in your session \("
)
NATIVE_SUGGESTIONS_KEY = "native_suggestions"
NATIVE_SUGGESTIONS_TOKEN = "${user_config.native_suggestions}"  # noqa: S105  # config template token, not a secret
NATIVE_STEP_HEADING_RE = re.compile(
    r"^## Native step: (.+?) \(([^)\n]+)\)\s*$",
    re.MULTILINE,
)
BAKED_FLAGS = (
    "description_phrase",
    "boundary_section",
    "native_step",
    "suggest_sentence",
)

PLUGIN_COMPONENT_LANE = "builtin_plugins"
LANE_ORDER = (
    "builtin_commands",
    "bundled_skills",
    "bundled_workflows",
    "plugin_backed",
    "builtin_agents",
    "builtin_tools",
    PLUGIN_COMPONENT_LANE,
)
LANE_OF_CLASS = {
    "builtin-command": "builtin_commands",
    "bundled-skill": "bundled_skills",
    "bundled-workflow": "bundled_workflows",
    "plugin-backed-builtin": "plugin_backed",
    "builtin-agent": "builtin_agents",
    "builtin-tool": "builtin_tools",
}
ROUTE_ONLY_CLASSES = ("session-skill", "builtin-agent", "builtin-tool")
CLASS_OF_LANE = {lane: klass for klass, lane in LANE_OF_CLASS.items()}
CLASS_OF_LANE[PLUGIN_COMPONENT_LANE] = "plugin-backed-builtin"


LANES: tuple[tuple[str, str, str], ...] = (
    ("builtin-command", "Built-in CLI commands", "built-in command"),
    ("bundled-skill", "Bundled skills", "bundled skill"),
    ("bundled-workflow", "Bundled workflows", "bundled workflow"),
    ("plugin-backed-builtin", "Plugin-backed built-ins", "plugin-backed built-in"),
    ("builtin-agent", "Built-in subagents", "built-in subagent"),
    ("builtin-tool", "Built-in tools", "built-in tool"),
    (
        "session-skill",
        "Session-provided skills (observation-only)",
        "session-provided skill",
    ),
    (
        "marketplace-plugin",
        "First-party marketplace plugins",
        "first-party marketplace plugin",
    ),
)

GATE_TOKEN = "resolves in this session"  # noqa: S105  # markdown presence-gate phrase, not a secret

MARKETPLACE_GATE_TOKEN = "installed from its marketplace"  # noqa: S105  # markdown presence-gate phrase, not a secret

PRESENCE_MENTION_RE = re.compile(
    r"\b(?:when|where|if)\b[^.;()]{0,80}?"
    r"\b(?:bundled|built-in|plugin-backed built-in|session-provided)\s+"
    r"(?:[\w/-]+\s+){0,3}?(?:skill|command)s?\b"
    r"[^.;()]{0,40}?\b(?:available|present|installed|enabled|resolves?|exists?|ships)\b",
    re.IGNORECASE,
)

START_PREFIX = "<!-- BEGIN GENERATED: native-surfaces."
START_MARKER = (
    f"{START_PREFIX} Edit the native-overlap store, then run "
    "python3 ${CLAUDE_PLUGIN_ROOT}/skills/audit-native-overlap/scripts/overlap.py generate -->"
)
END_MARKER = "<!-- END GENERATED: native-surfaces -->"
LEGACY_START_MARKER = "<!-- native-surfaces:start -->"
LEGACY_END_MARKER = "<!-- native-surfaces:end -->"
MARKER_FORMS = (
    (START_PREFIX, START_MARKER, END_MARKER),
    (LEGACY_START_MARKER, LEGACY_START_MARKER, LEGACY_END_MARKER),
)

VERBATIM_LINE_RE = re.compile(r"(\[\d+\] )?native description: .*—.*", re.DOTALL)
VERBATIM_MARKER = " <!-- ai-slop-ignore: verbatim native text -->"

DATE_RE = re.compile(r"\d{4}-\d{2}-\d{2}")
AS_OF_RE = re.compile(r"\d+\.\d+\.\d+")
SEGMENT_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]*")
NATIVE_NAME_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9._: -]*")
REASON_MAX = 300
FINGERPRINT_LEN = 32
FINGERPRINT_RE = re.compile(rf"[0-9a-f]{{{FINGERPRINT_LEN}}}")
RESURFACED = "resurfaced: description changed"
BARE_DATE_TRIGGER_RE = re.compile(
    r"^\W*(?:by|after|before|on|from)?\W*\d{4}(?:-\d{2}(?:-\d{2})?)?\W*$", re.IGNORECASE
)
VERSION_RE = re.compile(r"(\d+\.\d+\.\d+)")
UPSTREAM_SHA_RE = re.compile(r"\b(?=[0-9a-f]*[a-f])[0-9a-f]{8,40}\b")

VIEW_HEADER = """# Native surfaces registry

Generated view over the native-overlap store. The block between the markers below is rendered from
`docs/native-surfaces/records.json` by
`plugins/harness-ops/skills/audit-native-overlap/scripts/overlap.py generate` and kept in sync by CI.
**Never hand-edit it.** Verdicts, evidence, and recheck triggers are edited in the store; this
file is output.

Every verdict here was written by a person or by a session acting on the owner's recorded
direction, never by an unattended run. Rows are recorded per overlap between a native Claude Code
surface and a component in this repository, and each one carries the observable event that obliges
re-deriving it. Availability is never asserted: an observation record says what was seen, where,
and when. See [`docs/contracts/native-references/`](contracts/native-references/README.md).
"""


def _fail(message: str) -> None:
    print(f"error: {message}", file=sys.stderr)


def fingerprint(text: str | None) -> str | None:
    if text is None:
        return None
    normalized = " ".join(text.split())
    return hashlib.sha256(normalized.encode("utf-8")).hexdigest()[:FINGERPRINT_LEN]


def pair_key(name: Any, component: dict[str, Any]) -> tuple[str, str, str, str]:
    return (
        str(name),
        str(component.get("plugin")),
        str(component.get("skill")),
        str(component.get("kind", "skill")),
    )


def load_json(path: Path) -> tuple[Any | None, str | None]:
    try:
        with path.open(encoding="utf-8") as handle:
            return json.load(handle), None
    except FileNotFoundError:
        return None, f"no such file: {path}"
    except OSError as exc:
        return None, f"cannot read {path}: {exc}"
    except json.JSONDecodeError as exc:
        return None, f"{path} is not valid JSON: {exc}"


def split_frontmatter(text: str) -> tuple[str, str]:
    if not text.startswith("---"):
        return "", text
    end = text.find("\n---", 3)
    if end == -1:
        return "", text
    return text[3:end], text[end + 4 :]


def _indented_block(tail: list[str]) -> list[str]:
    collected: list[str] = []
    for candidate in tail:
        if candidate.strip() and not candidate[:1].isspace():
            break
        collected.append(candidate.strip())
    return collected


def frontmatter_description(frontmatter: str) -> str:
    lines = frontmatter.split("\n")
    for index, line in enumerate(lines):
        if not re.match(r"^description[ \t]*:", line):
            continue
        remainder = line.split(":", 1)[1].strip()
        rest = lines[index + 1 :]
        if remainder[:1] in ("|", ">"):
            parts = _indented_block(rest)
        elif remainder[:1] in ('"', "'"):
            quote = remainder[0]
            body = remainder[1:].rstrip()
            if body.endswith(quote):
                parts = [body[:-1]]
            else:
                parts = [body]
                for candidate in rest:
                    stripped = candidate.strip()
                    if stripped.endswith(quote):
                        parts.append(stripped[:-1])
                        break
                    parts.append(stripped)
        elif remainder:
            parts = [remainder, *_indented_block(rest)]
        else:
            parts = _indented_block(rest)
        return " ".join(" ".join(parts).split())
    return ""


def boundary_sections(body: str) -> list[str]:
    sections: list[str] = []
    current: list[str] | None = None
    for line in body.split("\n"):
        if line.startswith("## "):
            if current is not None:
                sections.append("\n".join(current))
            current = [line] if line.startswith("## Boundary") else None
        elif current is not None:
            current.append(line)
    if current is not None:
        sections.append("\n".join(current))
    return sections


def boundary_names_surface(sections: list[str], name: str) -> bool:
    pattern = re.compile(r"`/?" + re.escape(name) + r"`")
    return any(pattern.search(section) for section in sections)


def component_path(repo: Path, plugin: str, name: str, kind: str) -> Path:
    if kind == "agent":
        return repo / "plugins" / plugin / "agents" / f"{name}.md"
    return repo / "plugins" / plugin / "skills" / name / "SKILL.md"


def scan_components(repo: Path) -> dict[str, list[str]]:
    found: dict[str, list[str]] = {"skills": [], "agents": []}
    plugins_dir = repo / "plugins"
    if not plugins_dir.is_dir():
        return found
    for plugin_dir in sorted(p for p in plugins_dir.iterdir() if p.is_dir()):
        plugin = plugin_dir.name
        skills_dir = plugin_dir / "skills"
        if skills_dir.is_dir():
            for skill_dir in sorted(s for s in skills_dir.iterdir() if s.is_dir()):
                if (skill_dir / "SKILL.md").is_file():
                    found["skills"].append(f"{plugin}:{skill_dir.name}")
        agents_dir = plugin_dir / "agents"
        if agents_dir.is_dir():
            for agent in sorted(agents_dir.glob("*.md")):
                found["agents"].append(f"{plugin}:{agent.stem}")
    return found


def load_components(repo: Path) -> list[discover.Component]:
    found = scan_components(repo)
    corpus: list[discover.Component] = []
    for kind, ids in (("skill", found["skills"]), ("agent", found["agents"])):
        for ident in ids:
            plugin, name = ident.split(":", 1)
            path = component_path(repo, plugin, name, kind)
            try:
                frontmatter, _body = split_frontmatter(path.read_text(encoding="utf-8"))
            except (OSError, UnicodeDecodeError):
                frontmatter = ""
            corpus.append(
                discover.Component.build(
                    plugin, name, kind, frontmatter_description(frontmatter)
                )
            )
    return corpus


def is_filtered(entry: Any) -> bool:
    registrations = registrations_of(entry)
    return not registrations or any(r.get("internal") for r in registrations)


def native_surfaces(lane_payloads: dict[str, Any]) -> list[discover.Surface]:
    plugin_backed = lane_payloads.get("plugin_backed") or {}
    surfaces: list[discover.Surface] = []
    seen: set[str] = set()
    filtered: set[str] = set()
    for lane, payload in lane_payloads.items():
        if lane == "plugin_backed":
            continue
        for name, entry in payload.items():
            if lane == PLUGIN_COMPONENT_LANE and name in seen:
                continue
            if is_filtered(entry):
                filtered.add(name)
                continue
            registrations = registrations_of(entry)
            seen.add(name)
            klass, source = (
                (CLASS_OF_LANE["plugin_backed"], "plugin_backed")
                if name in plugin_backed
                else (CLASS_OF_LANE[lane], lane)
            )
            surfaces.append(discover.Surface.build(name, klass, source, registrations))
    for name, plugin in plugin_backed.items():
        if name not in seen and name not in filtered:
            registrations = [{"name": name, "plugin_name": plugin}]
            surfaces.append(
                discover.Surface.build(
                    name, CLASS_OF_LANE["plugin_backed"], "plugin_backed", registrations
                )
            )
    return surfaces


def registration_evidence(registrations: list[dict[str, Any]]) -> list[str]:
    evidence: list[str] = []
    if len(registrations) > 1:
        evidence.append(
            f"name collision: {len(registrations)} distinct registrations share "
            "this name in the extraction; a per-registration property (model "
            "invocability, gating) is read from the registration the row's "
            "evidence names, never from the bare name"
        )
    for position, entry in enumerate(registrations, start=1):
        tag = f"[{position}] " if len(registrations) > 1 else ""
        markers = [m for m in NATIVE_MARKERS if entry.get(m)]
        if markers:
            evidence.append(f"{tag}markers: {', '.join(markers)}")
        if entry.get("aliases"):
            evidence.append(f"{tag}aliases: {', '.join(entry['aliases'])}")
        if entry.get("description"):
            evidence.append(f"{tag}native description: {entry['description']}")
        if entry.get("roster"):
            evidence.append(f"{tag}agent roster: {entry['roster']}")
        if isinstance(entry.get("deferred"), bool):
            evidence.append(
                f"{tag}tool loading: {'deferred' if entry['deferred'] else 'up front'}"
            )
        model = discover.invocability([entry])["model_invocable"]
        if model is not None:
            flagged = {"disable_model_invocation", "model_invocable"} & set(
                entry.get("flag_driven") or []
            )
            evidence.append(
                f"{tag}model invocation: {'enabled' if model else 'disabled'}"
                + (" (flag-driven at runtime)" if flagged else "")
            )
    return evidence


def _store_verdicts(store_path: Path) -> dict[tuple[str, str, str, str], Any]:
    store, _error = load_json(store_path)
    rows = store.get("rows") if isinstance(store, dict) else None
    verdicts: dict[tuple[str, str, str, str], Any] = {}
    for row in rows if isinstance(rows, list) else []:
        try:
            component = row["component"]
            key = (
                str(row["native"]["name"]),
                str(component["plugin"]),
                str(component["skill"]),
                str(component.get("kind", "skill")),
            )
        except (KeyError, TypeError):
            continue
        verdicts[key] = row.get("verdict")
    return verdicts


def _store_dismissals(store_path: Path) -> dict[tuple[str, str, str, str], Any]:
    store, _error = load_json(store_path)
    entries = store.get("dismissals") if isinstance(store, dict) else None
    dismissals: dict[tuple[str, str, str, str], Any] = {}
    for entry in entries if isinstance(entries, list) else []:
        try:
            key = pair_key(entry["native"]["name"], entry["component"])
        except (KeyError, TypeError, AttributeError):
            continue
        dismissals[key] = entry
    return dismissals


def dismissal_drift(
    dismissal: dict[str, Any], native_text: str | None, component_text: str | None
) -> list[str]:
    recorded = dismissal.get("fingerprint")
    recorded = recorded if isinstance(recorded, dict) else {}
    drift: list[str] = []
    for side, text in (("native", native_text), ("component", component_text)):
        current = fingerprint(text)
        if current is not None and current != recorded.get(side):
            drift.append(side)
    return drift


def current_cli_version() -> tuple[str | None, str]:
    exe = shutil.which("claude")
    if exe is None:
        return None, "claude not on PATH"
    try:
        proc = subprocess.run(  # noqa: S603 - fixed argv, no shell
            [exe, "--version"],
            capture_output=True,
            text=True,
            timeout=30,
            check=False,
        )
    except (OSError, subprocess.SubprocessError) as exc:
        return None, f"claude --version failed: {exc}"
    if proc.returncode != 0:
        return None, f"claude --version exited {proc.returncode}"
    match = VERSION_RE.search(proc.stdout or "")
    if match is None:
        return None, "no version found in `claude --version` output"
    return match.group(1), f"claude --version ({exe})"


def _row_label(row: Any, index: int) -> str:
    try:
        native = row["native"]["name"]
        component = row["component"]
        return f"row {index} ({native} -> {component['plugin']}:{component['skill']})"
    except (KeyError, TypeError):
        return f"row {index}"


def _native_problems(native: Any, label: str, *, markers: bool) -> list[str]:
    if not isinstance(native, dict):
        return [f"{label}: missing or malformed `native`"]
    problems: list[str] = []
    if not isinstance(native.get("name"), str) or not native.get("name"):
        problems.append(f"{label}: `native.name` must be a non-empty string")
    if native.get("class") not in NATIVE_CLASSES:
        problems.append(
            f"{label}: `native.class` must be one of {', '.join(NATIVE_CLASSES)}"
        )
    if markers:
        recorded = native.get("markers", [])
        if not isinstance(recorded, list) or any(
            m not in NATIVE_MARKERS for m in recorded
        ):
            problems.append(
                f"{label}: `native.markers` must be a list drawn from "
                f"{', '.join(NATIVE_MARKERS)}"
            )
        docs_sourced = native.get("docs_markers", [])
        if not isinstance(docs_sourced, list) or any(
            m not in (recorded if isinstance(recorded, list) else [])
            for m in docs_sourced
        ):
            problems.append(
                f"{label}: `native.docs_markers` must be a list drawn from "
                "`native.markers`"
            )
    return problems


def valid_segment(value: Any) -> bool:
    return (
        isinstance(value, str)
        and value not in (".", "..")
        and SEGMENT_RE.fullmatch(value) is not None
    )


def _component_problems(
    component: Any, label: str, *, kind_required: bool
) -> list[str]:
    if not isinstance(component, dict):
        return [f"{label}: missing or malformed `component`"]
    problems = [
        f"{label}: `component.{key}` must be one name segment matching {SEGMENT_RE.pattern}"
        for key in ("plugin", "skill")
        if not valid_segment(component.get(key))
    ]
    if kind_required:
        if component.get("kind") not in COMPONENT_KINDS:
            problems.append(
                f"{label}: `component.kind` must be one of {', '.join(COMPONENT_KINDS)}"
            )
    elif "kind" in component and component.get("kind") not in COMPONENT_KINDS:
        problems.append(
            f"{label}: `component.kind` must be one of "
            f"{', '.join(COMPONENT_KINDS)} when present"
        )
    return problems


def _observation_problems(observation: Any, label: str) -> list[str]:
    if not isinstance(observation, dict):
        return [f"{label}: missing or malformed `observation`"]
    problems: list[str] = []
    if observation.get("class") not in OBSERVATION_CLASSES:
        problems.append(
            f"{label}: `observation.class` must be one of "
            f"{', '.join(OBSERVATION_CLASSES)} - an observation record states its "
            "evidence class, never a bare availability assertion"
        )
    detail = observation.get("detail")
    if not isinstance(detail, str) or not detail:
        problems.append(f"{label}: `observation.detail` must be a non-empty string")
    elif observation.get("class") == "upstream-source" and not (
        UPSTREAM_SHA_RE.search(detail)
    ):
        problems.append(
            f"{label}: an `upstream-source` observation names the upstream commit "
            "in its `detail` (8+ hex chars) - source evidence without a pin cannot "
            "be re-derived when its trigger fires"
        )
    if not DATE_RE.fullmatch(str(observation.get("date", ""))):
        problems.append(f"{label}: `observation.date` must be YYYY-MM-DD")
    return problems


def _recheck_problems(recheck: Any, label: str) -> list[str]:
    if not isinstance(recheck, dict):
        return [f"{label}: missing or malformed `recheck`"]
    problems: list[str] = []
    trigger = recheck.get("trigger")
    if not isinstance(trigger, str) or not trigger.strip():
        problems.append(
            f"{label}: `recheck.trigger` is required - no trigger-less rows"
        )
    elif BARE_DATE_TRIGGER_RE.match(trigger.strip()):
        problems.append(
            f"{label}: `recheck.trigger` is a bare date - a trigger names an "
            "observable event (upstream-drift observability bar)"
        )
    if not DATE_RE.fullmatch(str(recheck.get("verified", ""))):
        problems.append(f"{label}: `recheck.verified` must be YYYY-MM-DD")
    return problems


def validate_row(row: Any, index: int) -> list[str]:
    label = _row_label(row, index)
    problems: list[str] = []
    if not isinstance(row, dict):
        return [f"{label}: not an object"]

    problems.extend(_native_problems(row.get("native"), label, markers=True))
    problems.extend(
        _component_problems(row.get("component"), label, kind_required=True)
    )

    verdict = row.get("verdict")
    if verdict not in VERDICTS:
        problems.append(f"{label}: `verdict` must be one of {', '.join(VERDICTS)}")
    if not isinstance(row.get("reason"), str) or not row.get("reason", "").strip():
        problems.append(f"{label}: `reason` must be a non-empty string")

    evidence = row.get("evidence")
    if (
        not isinstance(evidence, list)
        or not evidence
        or any(not isinstance(item, str) or not item.strip() for item in evidence)
    ):
        problems.append(f"{label}: `evidence` must be a non-empty list of strings")

    observation = row.get("observation")
    problems.extend(_observation_problems(observation, label))
    problems.extend(_recheck_problems(row.get("recheck"), label))

    baked = row.get("baked")
    if not isinstance(baked, dict) or not all(
        isinstance(baked.get(key), bool) for key in BAKED_FLAGS
    ):
        problems.append(f"{label}: `baked` must carry boolean {', '.join(BAKED_FLAGS)}")
    if not isinstance(row.get("budget_caveat"), bool):
        problems.append(f"{label}: `budget_caveat` must be a boolean")

    problems.extend(_integration_problems(row, label))

    if (
        isinstance(observation, dict)
        and observation.get("class") == "live-roster"
        and isinstance(baked, dict)
        and any(baked.get(key) for key in ("description_phrase", "boundary_section"))
    ):
        problems.append(
            f"{label}: a live-roster observation is never baked - one environment's "
            "roster on one day is not a basis for a shipped routing line"
        )
    return problems


def _class_integration_problems(
    klass: Any,
    integration: str,
    markers: list[Any],
    baked: dict[str, Any],
    label: str,
) -> list[str]:
    problems: list[str] = []
    if klass in ROUTE_ONLY_CLASSES:
        if integration != "route":
            problems.append(f"{label}: a `{klass}` row takes `integration` `route`")
    elif klass in ("builtin-command", "bundled-workflow"):
        if integration not in ("route", "suggest"):
            problems.append(
                f"{label}: a `{klass}` row takes `route` or `suggest`, never `wrap`"
            )
    elif klass == "bundled-skill" and "model-invocation-disabled" in markers:
        if integration != "suggest":
            problems.append(
                f"{label}: a bundled skill marked `model-invocation-disabled` "
                "takes `integration` `suggest` (a route phrase on a surface the "
                "model never lists is dead text)"
            )
        if baked.get("description_phrase") is True:
            problems.append(
                f"{label}: a `suggest` row for a bundled skill marked "
                "`model-invocation-disabled` never bakes a description phrase "
                "(the model never lists the surface, so a route phrase is dead "
                "text)"
            )
    elif klass in ROUTE_OR_WRAP_CLASSES and integration not in ("route", "wrap"):
        problems.append(f"{label}: a `{klass}` row takes `route` or `wrap`")
    return problems


def _integration_problems(row: dict[str, Any], label: str) -> list[str]:
    integration = row.get("integration")
    if integration not in INTEGRATIONS:
        return [f"{label}: `integration` must be one of {', '.join(INTEGRATIONS)}"]
    problems: list[str] = []
    native = row.get("native") if isinstance(row.get("native"), dict) else {}
    klass = native.get("class")
    markers = native.get("markers") if isinstance(native.get("markers"), list) else []
    baked = row.get("baked") if isinstance(row.get("baked"), dict) else {}
    if row.get("verdict") == "defer":
        if integration != "route":
            problems.append(
                f"{label}: a `defer` verdict takes `integration` `route` "
                "(nothing is baked from a defer row)"
            )
        return problems
    problems.extend(
        _class_integration_problems(klass, integration, markers, baked, label)
    )
    if integration in ("wrap", "suggest"):
        evidence = row.get("evidence") if isinstance(row.get("evidence"), list) else []
        if not any(
            isinstance(item, str) and INVOCATION_MODE_RE.search(item)
            for item in evidence
        ):
            problems.append(
                f"{label}: a `{integration}` row carries an evidence line naming "
                "the observed invocation mode"
            )
    if baked.get("native_step") is True and integration != "wrap":
        problems.append(
            f"{label}: `baked.native_step` is true only when `integration` is `wrap`"
        )
    if baked.get("suggest_sentence") is True and integration != "suggest":
        problems.append(
            f"{label}: `baked.suggest_sentence` is true only when `integration` "
            "is `suggest`"
        )
    return problems


def _validate_store_dismissals(
    dismissals: Any, seen: set[tuple[str, str, str, str]]
) -> list[str]:
    if not isinstance(dismissals, list):
        return ["store `dismissals` must be a list when present"]
    problems: list[str] = []
    dismissed: set[tuple[str, str, str, str]] = set()
    for index, entry in enumerate(dismissals):
        problems.extend(validate_dismissal(entry, index))
        try:
            key = pair_key(entry["native"]["name"], entry["component"])
        except (KeyError, TypeError, AttributeError):
            continue
        label = f"{key[0]} -> {key[1]}:{key[2]} ({key[3]})"
        if key in dismissed:
            problems.append(f"duplicate dismissal for {label}")
        if key in seen:
            problems.append(
                f"dismissal for {label} coexists with a verdict row for the same "
                "pair; a pair is either an overlap or dismissed, never both"
            )
        dismissed.add(key)
    return problems


def validate_store(store: Any) -> list[str]:
    problems: list[str] = []
    if not isinstance(store, dict):
        return ["store is not a JSON object"]
    if store.get("schema") != STORE_SCHEMA:
        problems.append(
            f"store `schema` must be {STORE_SCHEMA}, got {store.get('schema')!r}"
        )
    rows = store.get("rows")
    if not isinstance(rows, list):
        return [*problems, "store `rows` must be a list"]
    seen: set[tuple[str, str, str, str]] = set()
    for index, row in enumerate(rows):
        problems.extend(validate_row(row, index))
        if isinstance(row, dict):
            try:
                key = (
                    row["native"]["name"],
                    row["component"]["plugin"],
                    row["component"]["skill"],
                    str(row["component"].get("kind", "")),
                )
            except (KeyError, TypeError):
                continue
            if key in seen:
                problems.append(
                    f"duplicate row for {key[0]} -> {key[1]}:{key[2]} ({key[3]})"
                )
            seen.add(key)

    problems.extend(_validate_store_dismissals(store.get("dismissals", []), seen))
    return problems


def validate_dismissal(entry: Any, index: int) -> list[str]:
    label = f"dismissal {index}"
    if not isinstance(entry, dict):
        return [f"{label}: not an object"]
    try:
        component = entry["component"]
        label += f" ({entry['native']['name']} -> {component['plugin']}:{component['skill']})"
    except (KeyError, TypeError):
        pass
    problems = _native_problems(entry.get("native"), label, markers=False)
    problems.extend(
        _component_problems(entry.get("component"), label, kind_required=True)
    )
    native = entry.get("native")
    if (
        isinstance(native, dict)
        and isinstance(native.get("name"), str)
        and not NATIVE_NAME_RE.fullmatch(native["name"])
    ):
        problems.append(f"{label}: `native.name` must match {NATIVE_NAME_RE.pattern}")
    if not isinstance(entry.get("reason"), str) or not entry["reason"].strip():
        problems.append(f"{label}: `reason` must be a non-empty string")
    elif len(entry["reason"]) > REASON_MAX:
        problems.append(
            f"{label}: `reason` is {len(entry['reason'])} characters; the limit is "
            f"{REASON_MAX}"
        )
    if not AS_OF_RE.fullmatch(str(entry.get("as_of", ""))):
        problems.append(
            f"{label}: `as_of` must be the Claude Code version the ruling was made "
            "against (X.Y.Z)"
        )
    if not DATE_RE.fullmatch(str(entry.get("date", ""))):
        problems.append(f"{label}: `date` must be YYYY-MM-DD")
    prints = entry.get("fingerprint")
    if not isinstance(prints, dict) or not all(
        FINGERPRINT_RE.fullmatch(str(prints.get(side, "")))
        for side in ("native", "component")
    ):
        problems.append(
            f"{label}: `fingerprint` must carry `native` and `component`, each {FINGERPRINT_LEN} "
            "lowercase hex chars (use `overlap.py dismiss` to compute them)"
        )
    return problems


def validate_pairs(pairs_data: dict[str, Any]) -> list[str]:
    problems: list[str] = []
    pairs = pairs_data.get("pairs")
    if not isinstance(pairs, list):
        return [
            f"canonical-pairs `pairs` must be a list, got "
            f"{type(pairs).__name__ if pairs is not None else 'null'}"
        ]
    for index, pair in enumerate(pairs):
        label = f"pair {index}"
        if not isinstance(pair, dict):
            problems.append(f"{label}: not an object")
            continue
        problems.extend(_native_problems(pair.get("native"), label, markers=False))
        problems.extend(
            _component_problems(pair.get("component"), label, kind_required=False)
        )
    return problems


_CELL_BREAKS = re.compile("[\r\n\u2028\u2029]")
_CELL_SPECIALS = re.compile(r"([\\`<>\[\]|])")


def _escape_cell(text: str) -> str:
    """Neutralize text for one markdown table cell: no line break, and no
    character that can end the cell or open a code span, link, or HTML tag."""
    return _CELL_SPECIALS.sub(r"\\\1", _CELL_BREAKS.sub(" ", str(text))).strip()


# A `<name>` placeholder and the non-space text joined to it; an autolink such
# as <https://example.com> and an HTML comment are left alone.
_NAME = r"<(?![A-Za-z][A-Za-z0-9+.-]{1,31}:[^\s<>]*>)[^\s<>!][^<>]*>"
_PLACEHOLDER = re.compile(rf"(?:[^\s<]|{_NAME})*{_NAME}(?:[^\s<]|{_NAME})*")
_CODE_SPAN = re.compile(r"(`[^`]*`)")
_PAIRS = {"(": ")", "[": "]"}
_CLOSERS = {")": "(", "]": "["}


def _wrap_placeholder(match: re.Match[str]) -> str:
    token, head, tail = match.group(0), "", ""
    while True:
        last, first = token[-1], token[0]
        if last in ".,;:" or (
            last in _CLOSERS and token.count(last) > token.count(_CLOSERS[last])
        ):
            token, tail = token[:-1], last + tail
        elif first in _PAIRS and (
            last == _PAIRS[first] or token.count(first) > token.count(_PAIRS[first])
        ):
            if last == _PAIRS[first]:
                token, tail = token[:-1], last + tail
            token, head = token[1:], head + first
        else:
            return f"{head}`{token}`{tail}"


def _code_span_placeholders(text: str) -> str:
    """Put each `<name>` placeholder outside a code span into one, since markdown
    reads it bare as an HTML tag; trailing punctuation and enclosing or
    unbalanced brackets stay outside the span."""
    return "".join(
        part if i % 2 else _PLACEHOLDER.sub(_wrap_placeholder, part)
        for i, part in enumerate(_CODE_SPAN.split(str(text)))
    )


def _tally(values: Iterable[str]) -> str:
    return ", ".join(f"{k} {v}" for k, v in sorted(Counter(values).items())) or "none"


def render_block(
    rows: list[dict[str, Any]], dismissals: list[dict[str, Any]] | None = None
) -> str:
    dismissals = dismissals or []
    by_lane = {
        lane: [r for r in rows if r["native"]["class"] == lane] for lane, _, _ in LANES
    }
    lines = [
        "## Summary",
        "",
        "| Lane | Rows | Baked | Integration | Verdicts |",
        "|---|---|---|---|---|",
    ]
    for lane, heading, _noun in LANES:
        lane_rows = by_lane[lane]
        baked = sum(1 for r in lane_rows if any(r["baked"][k] for k in BAKED_FLAGS))
        integration = _tally(r["integration"] for r in lane_rows)
        verdicts = _tally(r["verdict"] for r in lane_rows)
        lines.append(
            f"| {_escape_cell(heading)} | {len(lane_rows)} | {baked} | "
            f"{_escape_cell(integration)} | {_escape_cell(verdicts)} |"
        )
    lines.append("")

    for lane, heading, noun in LANES:
        lane_rows = sorted(
            by_lane[lane],
            key=lambda r: (
                r["native"]["name"],
                r["component"]["plugin"],
                r["component"]["skill"],
                r["component"]["kind"],
            ),
        )
        lines.append(f"## {heading}")
        lines.append("")
        if not lane_rows:
            lines.append("No rows recorded in this lane.")
            lines.append("")
            continue
        for row in lane_rows:
            native = row["native"]
            component = row["component"]
            target = f"{component['plugin']}:{component['skill']}"
            lines.append(f"### `{native['name']}` → `{target}`")
            lines.append("")
            markers = ", ".join(native.get("markers") or []) or "none"
            lines.append(
                f"- **Verdict:** `{row['verdict']}`: "
                f"{_code_span_placeholders(row['reason'])}"
            )
            lines.append(f"- **Integration:** `{row['integration']}`")
            lines.append(
                f"- **Native surface:** `{native['name']}` ({noun}; markers: {markers})"
            )
            lines.append(f"- **Our component:** `{target}` ({component['kind']})")
            lines.append("- **Evidence:**")
            for item in row["evidence"]:
                verbatim = VERBATIM_LINE_RE.fullmatch(item)
                item = _code_span_placeholders(item)
                if verbatim:
                    item = "\n".join(
                        f"{part}{VERBATIM_MARKER}" if "—" in part else part
                        for part in item.split("\n")
                    )
                lines.append(f"  - {item}")
            observation = row["observation"]
            lines.append(
                f"- **Observation:** {observation['class']}: "
                f"{_code_span_placeholders(observation['detail'])} "
                f"({observation['date']})"
            )
            recheck = row["recheck"]
            lines.append(
                f"- **Recheck trigger:** {_code_span_placeholders(recheck['trigger'])} "
                f"(verified {recheck['verified']})"
            )
            baked = row["baked"]
            lines.append(
                "- **Baked:** description phrase "
                f"{'yes' if baked['description_phrase'] else 'no'} · Boundary section "
                f"{'yes' if baked['boundary_section'] else 'no'} · Native step "
                f"{'yes' if baked['native_step'] else 'no'} · suggest sentence "
                f"{'yes' if baked['suggest_sentence'] else 'no'}"
            )
            if row["budget_caveat"]:
                lines.append(
                    "- **Budget caveat:** the baked phrase may be dropped from the skill "
                    "listing under budget pressure. It is the best available routing "
                    "surface, not a guaranteed one"
                )
            lines.append("")

    lines.extend(render_dismissals(dismissals))
    return "\n".join(lines).rstrip() + "\n"


def render_dismissals(dismissals: list[dict[str, Any]]) -> list[str]:
    lines = [
        "## Dismissed",
        "",
        "Pairs ruled not an overlap by a person or a session acting on the owner's "
        "recorded direction, never by an unattended run. `detect` suppresses each one "
        "until either "
        "side's fingerprint changes, then lists it again flagged "
        f'"{RESURFACED}".',
        "",
    ]
    if not dismissals:
        return [*lines, "No dismissals recorded.", ""]
    lines.append("| Native surface | Class | Component | Reason | As of | Date |")
    lines.append("|---|---|---|---|---|---|")
    for entry in sorted(
        dismissals, key=lambda d: pair_key(d["native"]["name"], d["component"])
    ):
        component = entry["component"]
        target = (
            f"{_escape_cell(component['plugin'])}:{_escape_cell(component['skill'])}"
        )
        if component["kind"] == "agent":
            target += " (agent)"
        lines.append(
            f"| `{_escape_cell(entry['native']['name'])}` | "
            f"{_escape_cell(entry['native']['class'])} | `{target}` | "
            f"{_escape_cell(entry['reason'])} | {_escape_cell(entry['as_of'])} | "
            f"{_escape_cell(entry['date'])} |"
        )
    lines.append("")
    return lines


def render_view(
    rows: list[dict[str, Any]],
    existing: str | None,
    dismissals: list[dict[str, Any]] | None = None,
) -> tuple[str | None, str | None]:
    block = render_block(rows, dismissals or [])
    stray = [m for starts, ends in _scan_markers(block) for m in (*starts, *ends)]
    if stray:
        return (
            None,
            f"the view would get generated content holding the marker line {stray[0][1]}",
        )
    if existing is None:
        return f"{VIEW_HEADER}\n{START_MARKER}\n\n{block}\n{END_MARKER}\n", None
    present = [
        (form, starts, ends)
        for form, (starts, ends) in zip(
            MARKER_FORMS, _scan_markers(existing), strict=True
        )
        if starts or ends
    ]
    if not present:
        pairs = " or ".join(f"{start} … {end}" for _, start, end in MARKER_FORMS)
        return None, (
            f"the view is missing the markers ({pairs}); "
            "add one pair once, or delete the file and regenerate it"
        )
    if len(present) > 1:
        found = "; ".join(
            ", ".join(dict.fromkeys(text for _, text in (*starts, *ends)))
            for _, starts, ends in present
        )
        return (
            None,
            f"the view carries markers of more than one form ({found}); keep one form",
        )
    (_, start_marker, end_marker), starts, ends = present[0]
    odd = [text for _, text in starts if text != start_marker]
    if odd:
        return None, (
            f"the view has the start marker line {odd[0]}, "
            f"which differs from the expected line {start_marker}"
        )
    if len(starts) != 1 or len(ends) != 1 or ends[0][0] < starts[0][0]:
        return None, (
            f"the view has unbalanced markers ({len(starts)} of {start_marker}, "
            f"{len(ends)} of {end_marker}); it needs exactly one of each, start first"
        )
    head = existing[: starts[0][0] + len(start_marker)]
    tail = existing[ends[0][0] :]
    return f"{head}\n\n{block}\n{tail}", None


def _scan_markers(
    text: str,
) -> list[tuple[list[tuple[int, str]], list[tuple[int, str]]]]:
    found: list[tuple[list[tuple[int, str]], list[tuple[int, str]]]] = [
        ([], []) for _ in MARKER_FORMS
    ]
    at = 0
    for raw in text.split("\n"):
        line = raw.strip()
        offset = at + raw.find(line)
        for (prefix, _, end_marker), (starts, ends) in zip(
            MARKER_FORMS, found, strict=True
        ):
            if line.startswith(prefix):
                starts.append((offset, line))
            elif line == end_marker:
                ends.append((offset, line))
        at += len(raw) + 1
    return found


def _check_row_baked_parity(
    repo: Path,
    index: int,
    row: dict[str, Any],
    baked_desc: dict[str, set[tuple[str, str]]],
) -> list[str]:
    component = row["component"]
    path = component_path(
        repo, component["plugin"], component["skill"], component["kind"]
    )
    label = _row_label(row, index)
    row_token = (
        MARKETPLACE_GATE_TOKEN
        if row["native"].get("class") == "marketplace-plugin"
        else GATE_TOKEN
    )
    wants_desc, wants_boundary, wants_step, wants_suggest = (
        row["baked"][key] for key in BAKED_FLAGS
    )
    if not (wants_desc or wants_boundary or wants_step or wants_suggest):
        return []
    if component["kind"] == "agent":
        return [
            f"{label}: agents are registry-rows-only - a role prompt loads after "
            "dispatch, too late to route - so no agent row may be baked"
        ]
    if not path.is_file():
        return [f"{label}: baked row names a component with no file at {path}"]
    try:
        text = path.read_text(encoding="utf-8")
    except OSError as exc:
        return [f"{label}: cannot read {path}: {exc}"]
    problems: list[str] = []
    frontmatter, body = split_frontmatter(text)
    native_name = row["native"]["name"]
    if wants_desc:
        if row_token not in frontmatter_description(frontmatter):
            problems.append(
                f"{label}: `baked.description_phrase` is true but the description in "
                f'{path} carries no presence gate ("{row_token}")'
            )
        else:
            baked_desc[row_token].add((component["plugin"], component["skill"]))
    if wants_boundary:
        sections = boundary_sections(body)
        if not sections:
            problems.append(
                f"{label}: `baked.boundary_section` is true but {path} has no "
                "`## Boundary` section"
            )
        elif not boundary_names_surface(sections, native_name):
            problems.append(
                f"{label}: `baked.boundary_section` is true but no `## Boundary` "
                f"section in {path} names `{native_name}` - a section written for "
                "another surface does not carry this row's verdict"
            )
    if wants_step and not _body_has_native_step(body, native_name):
        problems.append(
            f"{label}: `baked.native_step` is true but {path} has no "
            f"`## Native step: {native_name} (<class>)` heading"
        )
    if wants_suggest and not _body_has_suggest_sentence(body, native_name):
        problems.append(
            f"{label}: `baked.suggest_sentence` is true but {path} has no "
            f"suggest sentence for `/{native_name}`"
        )
    return problems


def _check_unclaimed_baked_skills(
    plugins_dir: Path,
    baked_desc: dict[str, set[tuple[str, str]]],
    claimed_suggest: set[tuple[str, str, str]],
) -> list[str]:
    problems: list[str] = []
    for skill_md in sorted(plugins_dir.glob("*/skills/*/SKILL.md")):
        try:
            text = skill_md.read_text(encoding="utf-8")
            frontmatter, body = split_frontmatter(text)
        except OSError:
            continue
        description = frontmatter_description(frontmatter)
        plugin = skill_md.parents[2].name
        skill = skill_md.parent.name
        for token, claimed in baked_desc.items():
            if token in description and (plugin, skill) not in claimed:
                problems.append(
                    f'{plugin}:{skill} carries a baked presence gate ("{token}") in '
                    "its description with no store row claiming it - every baked "
                    "line traces to a row (a row without a baked line is legal "
                    "pending-sweep state; the reverse is not)"
                )
        for match in SUGGEST_SHAPE_RE.finditer(body):
            name = match.group(1)
            if (plugin, skill, name) not in claimed_suggest:
                problems.append(
                    f"{plugin}:{skill} carries a suggest sentence for `/{name}` "
                    "with no store row claiming it - parity keys on the sentence "
                    "shape `If /<name> is available in your session (`, never the "
                    "bare phrase"
                )
    return problems


def check_baked_parity(repo: Path, rows: list[dict[str, Any]]) -> list[str]:
    problems: list[str] = []
    baked_desc: dict[str, set[tuple[str, str]]] = {
        GATE_TOKEN: set(),
        MARKETPLACE_GATE_TOKEN: set(),
    }
    for index, row in enumerate(rows):
        problems.extend(_check_row_baked_parity(repo, index, row, baked_desc))
    claimed_suggest = {
        (row["component"]["plugin"], row["component"]["skill"], row["native"]["name"])
        for row in rows
        if row["baked"]["suggest_sentence"]
    }
    plugins_dir = repo / "plugins"
    if plugins_dir.is_dir():
        problems.extend(
            _check_unclaimed_baked_skills(plugins_dir, baked_desc, claimed_suggest)
        )
    return problems


def _body_has_native_step(body: str, name: str) -> bool:
    return any(
        match.group(1).strip() == name
        for match in NATIVE_STEP_HEADING_RE.finditer(body)
    )


def _body_has_suggest_sentence(body: str, name: str) -> bool:
    return any(match.group(1) == name for match in SUGGEST_SHAPE_RE.finditer(body))


def _presence_descriptions(plugins_dir: Path) -> list[tuple[str, str]]:
    found: list[tuple[str, str]] = []
    for skill_md in sorted(plugins_dir.glob("*/skills/*/SKILL.md")):
        try:
            frontmatter, _ = split_frontmatter(skill_md.read_text(encoding="utf-8"))
        except OSError:
            continue
        description = frontmatter_description(frontmatter)
        if description:
            found.append(
                (f"{skill_md.parents[2].name}:{skill_md.parent.name}", description)
            )
    for manifest in sorted(plugins_dir.glob("*/.claude-plugin/plugin.json")):
        try:
            description = json.loads(manifest.read_text(encoding="utf-8")).get(
                "description"
            )
        except (OSError, ValueError, AttributeError):
            continue
        if isinstance(description, str) and description:
            found.append((f"{manifest.parents[1].name} (plugin.json)", description))
    return found


def check_native_suggestions_setting(repo: Path) -> list[str]:
    """Problems: a plugin whose skills carry a suggest sentence declares `native_suggestions`."""
    problems: list[str] = []
    plugins_dir = repo / "plugins"
    if not plugins_dir.is_dir():
        return problems
    suggesting: set[str] = set()
    for skill_md in sorted(plugins_dir.glob("*/skills/*/SKILL.md")):
        body = _read_text_or_empty(skill_md)
        if not SUGGEST_SHAPE_RE.search(body):
            continue
        plugin = skill_md.parents[2].name
        suggesting.add(plugin)
        if NATIVE_SUGGESTIONS_TOKEN not in body:
            problems.append(
                f"{plugin}:{skill_md.parent.name} carries a suggest sentence but never names "
                f"`{NATIVE_SUGGESTIONS_TOKEN}`, so the per-user value never reaches the model "
                "(native-references contract, the suggest sentence)"
            )
    for plugin in sorted(suggesting):
        manifest = plugins_dir / plugin / ".claude-plugin" / "plugin.json"
        try:
            user_config = (
                json.loads(manifest.read_text(encoding="utf-8")).get("userConfig") or {}
            )
        except (OSError, ValueError, AttributeError):
            user_config = {}
        if NATIVE_SUGGESTIONS_KEY not in user_config:
            problems.append(
                f"{plugin} carries a suggest sentence but its plugin.json userConfig declares no "
                f"`{NATIVE_SUGGESTIONS_KEY}` option (native-references contract, the suggest sentence)"
            )
    return problems


def _read_text_or_empty(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except OSError:
        return ""


def check_presence_mentions(repo: Path) -> list[str]:
    advisories: list[str] = []
    plugins_dir = repo / "plugins"
    if not plugins_dir.is_dir():
        return advisories
    for label, description in _presence_descriptions(plugins_dir):
        for match in PRESENCE_MENTION_RE.finditer(description):
            clause_end = len(description)
            for stop in ".;)":
                at = description.find(stop, match.start())
                if at != -1:
                    clause_end = min(clause_end, at)
            clause = description[match.start() : clause_end]
            if GATE_TOKEN in clause or MARKETPLACE_GATE_TOKEN in clause:
                continue
            advisories.append(
                f"{label} names a native surface behind a presence condition "
                f'without a gate token ("{match.group(0).strip()}"); add a store row '
                f'and bake the phrase with "{GATE_TOKEN}", or drop the condition'
            )
    return advisories


def _failed(problems: list[str]) -> bool:
    for problem in problems:
        _fail(problem)
    return bool(problems)


def build_native_index(
    inventory: dict[str, Any], lane_payloads: dict[str, Any]
) -> dict[str, dict[str, Any]]:
    native_index: dict[str, dict[str, Any]] = {}
    for lane in LANE_ORDER:
        if lane == "plugin_backed":
            continue
        for name, entry in (lane_payloads.get(lane) or {}).items():
            held = native_index.get(name)
            if held is None or (is_filtered(held["entry"]) and not is_filtered(entry)):
                native_index[name] = {
                    "class": CLASS_OF_LANE[lane],
                    "lane": lane,
                    "entry": entry,
                }
    for name, plugin in (inventory.get("plugin_backed") or {}).items():
        enriched = native_index.get(name)
        native_index[name] = {
            "class": "plugin-backed-builtin",
            "lane": "plugin_backed",
            "entry": enriched["entry"]
            if enriched
            else {"name": name, "plugin_name": plugin},
        }
    return native_index


def lane_of(seen: dict[str, Any]) -> str | None:
    return seen.get("lane") or LANE_OF_CLASS.get(seen.get("class"))


def lanes_of_class(klass: Any) -> set[str]:
    return {lane for lane, c in CLASS_OF_LANE.items() if c == klass}


def plugin_component_payload(
    plugins: dict[str, Any],
) -> dict[str, list[dict[str, Any]]]:
    out: dict[str, list[dict[str, Any]]] = {}
    for plugin, rec in plugins.items():
        if not isinstance(rec, dict) or rec.get("in_loader") is False:
            continue
        base = {"plugin_name": plugin, "gated": rec.get("gated") is True}
        out.setdefault(plugin, []).append(
            {
                **base,
                "name": plugin,
                "component_kind": "plugin",
                "description": rec.get("description"),
                "aliases": rec.get("aliases") or [],
            }
        )
        for kind in ("skills", "agents", "commands"):
            for comp in rec.get(kind) or []:
                name = comp.get("name") if isinstance(comp, dict) else None
                if not isinstance(name, str) or not name:
                    continue
                reg = {
                    **base,
                    "name": name,
                    "component_kind": kind[:-1],
                    "description": comp.get("description"),
                }
                if kind == "agents":
                    reg["user_invocable"] = False
                elif isinstance(comp.get("user_invocable"), bool):
                    reg["user_invocable"] = comp["user_invocable"]
                out.setdefault(name, []).append(reg)
    return out


def _lane_payloads(inventory: dict[str, Any]) -> dict[str, Any]:
    return {
        lane: plugin_component_payload(inventory[lane])
        if lane == PLUGIN_COMPONENT_LANE
        else inventory.get(lane)
        for lane in LANE_ORDER
        if isinstance(inventory.get(lane), dict)
    }


class _DiscoveredCandidate(NamedTuple):
    key: tuple[str, str, str, str]
    klass: str
    lane: str | None
    registrations: list[dict[str, Any]]
    score: Any
    matched: list[str] | None
    scored_line: str
    resurfaced: dict[str, Any] | None


def _load_detect_inputs(
    args: argparse.Namespace,
) -> tuple[dict[str, Any], dict[str, Any]] | None:
    inventory, error = load_json(Path(args.inventory))
    if error is not None:
        _fail(error)
        return None
    if not isinstance(inventory, dict) or inventory.get("schema") != INVENTORY_SCHEMA:
        _fail(
            f"inventory `schema` must be {INVENTORY_SCHEMA}, got "
            f"{inventory.get('schema') if isinstance(inventory, dict) else 'non-object'!r}"
        )
        return None
    missing = [key for key in INVENTORY_KEYS if key not in inventory]
    if missing:
        _fail(
            "inventory is missing key(s) this consumer reads: "
            + ", ".join(missing)
            + " - the extractor's integrity block guards extraction drift, not its own "
            "key names, so a missing key is reported as broken rather than read as an "
            "empty surface"
        )
        return None
    pairs_data, error = load_json(Path(args.pairs))
    if error is not None:
        _fail(error)
        return None
    if not isinstance(pairs_data, dict) or pairs_data.get("schema") != PAIRS_SCHEMA:
        _fail(f"canonical-pairs `schema` must be {PAIRS_SCHEMA}")
        return None
    if _failed(validate_pairs(pairs_data)):
        return None
    return inventory, pairs_data


def _native_block(name: str, klass: str, seen: dict[str, Any] | None) -> dict[str, Any]:
    registrations = registrations_of(seen["entry"]) if seen else []
    who = discover.invocability(registrations)
    markers = [m for m in NATIVE_MARKERS if any(r.get(m) for r in registrations)]
    if who["model_invocable"] is False:
        markers.append("model-invocation-disabled")
    return {
        "name": name,
        "class": klass,
        "observed": seen is not None,
        "markers": sorted(set(markers), key=NATIVE_MARKERS.index),
        "model_invocable": who["model_invocable"],
        "user_invocable": who["user_invocable"],
        "argument_hint": who["argument_hint"],
        "invocable_by": who["invocable_by"],
    }


def _resurfaced_evidence(resurfaced: dict[str, Any] | None) -> list[str]:
    if resurfaced is None:
        return []
    dismissed = resurfaced["dismissed"]
    return [
        f"{RESURFACED} ({' and '.join(resurfaced['sides'])} side) since the "
        f"dismissal of {dismissed['date']} against {dismissed['as_of']}: "
        f"{str(dismissed['reason'])[:REASON_MAX]}"
    ]


def _keyed_scores(
    scored: list[discover.Scored],
) -> dict[tuple[str, str, str, str], Any]:
    out: dict[tuple[str, str, str, str], Any] = {}
    for s, c, score, matched in scored:
        component = {"plugin": c.plugin, "skill": c.name, "kind": c.kind}
        out.setdefault(pair_key(s.name, component), (s, score, matched))
    return out


class _DetectContext:
    def __init__(
        self,
        repo: Path,
        inventory: dict[str, Any],
        args: argparse.Namespace,
    ) -> None:
        self.repo = repo
        integrity = inventory["integrity"]
        self.integrity: dict[str, Any] = (
            integrity if isinstance(integrity, dict) else {}
        )
        self.status = self.integrity.get("status", "unknown")
        lanes = self.integrity.get("lanes")
        self.lanes: dict[str, Any] | None = lanes if isinstance(lanes, dict) else None
        self.components = scan_components(repo)
        self.known_skills = set(self.components["skills"])
        self.known_agents = set(self.components["agents"])
        self.lane_payloads = _lane_payloads(inventory)
        self.native_index = build_native_index(inventory, self.lane_payloads)
        self.store_verdicts = _store_verdicts(Path(args.store))
        self.store_dismissals = _store_dismissals(Path(args.store))
        self.corpus = load_components(repo)
        self.surfaces = native_surfaces(self.lane_payloads)
        self.component_text = {
            (c.plugin, c.name, c.kind): c.description for c in self.corpus
        }
        all_scored = discover.score_all(self.surfaces, self.corpus)
        self.seed_scores = _keyed_scores(all_scored)
        self.scores = _keyed_scores(
            discover.select(all_scored, threshold=args.threshold, top_k=args.top_k)
        )
        self.suppressed: list[dict[str, Any]] = []
        self.orphaned: list[dict[str, Any]] = []
        self.examined: set[tuple[str, str, str, str]] = set()
        self.candidates: list[dict[str, Any]] = []
        self.existing: list[dict[str, Any]] = []

    def lane_state(self, lane: str | None) -> dict[str, Any] | None:
        if lane is None or self.lanes is None:
            return None
        entry = self.lanes.get(lane)
        return entry if isinstance(entry, dict) else None

    def broken_lane_evidence(
        self, lanes_in_play: set[str]
    ) -> tuple[bool | None, list[str]]:
        if not lanes_in_play:
            return None, []
        notes: list[str] = []
        broken = [
            lane
            for lane in sorted(lanes_in_play)
            if (self.lane_state(lane) or {}).get("status") == "broken"
        ]
        for lane in broken:
            problems = (self.lane_state(lane) or {}).get("problems") or []
            notes.append(
                f"the `{lane}` lane of this extraction is broken"
                + (f" ({'; '.join(problems)})" if problems else "")
                + " - presence or absence in that lane is not re-derivable from "
                "this run"
            )
        return not broken, notes

    def fingerprints(
        self,
        key: tuple[str, str, str, str],
        registrations: list[dict[str, Any]] | None,
    ) -> dict[str, str | None]:
        native_text = (
            discover.scored_text(registrations) if registrations is not None else None
        )
        return {
            "native": fingerprint(native_text),
            "component": fingerprint(self.component_text.get(key[1:])),
        }

    def dismissal_state(
        self,
        key: tuple[str, str, str, str],
        klass: str,
        registrations: list[dict[str, Any]] | None,
    ) -> tuple[bool, dict[str, Any] | None]:
        entry = self.store_dismissals.get(key)
        if entry is None or key in self.store_verdicts:
            return False, None
        self.examined.add(key)
        native_text = (
            discover.scored_text(registrations) if registrations is not None else None
        )
        drift = dismissal_drift(entry, native_text, self.component_text.get(key[1:]))
        dismissed = {
            "reason": entry.get("reason"),
            "as_of": entry.get("as_of"),
            "date": entry.get("date"),
        }
        if not drift:
            self.suppressed.append(
                {
                    "native": key[0],
                    "class": klass,
                    "component": {"plugin": key[1], "skill": key[2], "kind": key[3]},
                    **dismissed,
                }
            )
            return True, None
        return False, {"flag": RESURFACED, "sides": drift, "dismissed": dismissed}

    def add_discovered_candidate(self, spec: _DiscoveredCandidate) -> None:
        name, plugin, skill, kind = spec.key
        block = _native_block(
            name, spec.klass, {"class": spec.klass, "entry": spec.registrations}
        )
        re_derivable, notes = self.broken_lane_evidence(
            {spec.lane} if spec.lane else set()
        )
        self.candidates.append(
            {
                "origin": "discovered",
                "native": block,
                "component": {"plugin": plugin, "skill": skill, "kind": kind},
                "component_present": True,
                "re_derivable": re_derivable,
                "score": spec.score,
                "matched_tokens": spec.matched,
                "recommended_integration": discover.recommended_integration(
                    spec.klass, block["invocable_by"]
                ),
                "store_verdict": None,
                "verdict": None,
                "fingerprints": self.fingerprints(spec.key, spec.registrations),
                "resurfaced": spec.resurfaced,
                "evidence": [
                    f"`{name}` present in the extraction as {spec.klass}",
                    *registration_evidence(spec.registrations),
                    spec.scored_line,
                    *notes,
                    *_resurfaced_evidence(spec.resurfaced),
                ],
            }
        )

    def collect_seeded(self, pairs: list[dict[str, Any]]) -> None:
        for pair in pairs:
            native = pair.get("native", {})
            component = pair.get("component", {})
            target = f"{component.get('plugin')}:{component.get('skill')}"
            name = native.get("name")
            seen = self.native_index.get(name)
            evidence: list[str] = []
            if seen is None:
                evidence.append(
                    f"`{name}` is absent from this extraction - absence from "
                    "the extraction is a statement about the extraction, not the product"
                )
            else:
                evidence.append(
                    f"`{name}` present in the extraction as {seen['class']}"
                )
                evidence.extend(registration_evidence(registrations_of(seen["entry"])))
            observed_lane = lane_of(seen) if seen else None
            seeded_lanes = (
                {observed_lane}
                if seen and seen["class"] == native.get("class")
                else lanes_of_class(native.get("class"))
            )
            re_derivable, notes = self.broken_lane_evidence(
                {lane for lane in (*seeded_lanes, observed_lane) if lane}
            )
            evidence.extend(notes)
            kind = component.get("kind", "skill")
            pool = self.known_agents if kind == "agent" else self.known_skills
            target_present = target in pool
            if not target_present:
                evidence.append(
                    f"target `{target}` not found in the repo tree at {self.repo}"
                )
            if pair.get("why"):
                evidence.append(f"seeded rationale: {pair['why']}")
            key = pair_key(name, component)
            self.scores.pop(key, None)
            _surface, score, matched = self.seed_scores.get(key, (None, None, None))
            klass = (seen or {}).get("class", native.get("class"))
            registrations = registrations_of(seen["entry"]) if seen else None
            suppress, resurfaced = self.dismissal_state(key, klass, registrations)
            if suppress:
                continue
            evidence.extend(_resurfaced_evidence(resurfaced))
            block = _native_block(name, klass, seen)
            block["seeded_class"] = native.get("class")
            self.candidates.append(
                {
                    "origin": "seeded",
                    "native": block,
                    "component": component,
                    "component_present": target_present,
                    "re_derivable": re_derivable,
                    "score": score,
                    "matched_tokens": matched,
                    "recommended_integration": discover.recommended_integration(
                        klass, block["invocable_by"]
                    ),
                    "store_verdict": self.store_verdicts.get(key),
                    "verdict": None,
                    "fingerprints": self.fingerprints(key, registrations),
                    "resurfaced": resurfaced,
                    "evidence": evidence,
                }
            )

    def collect_discovered(self) -> None:
        for key, (surface, score, matched) in sorted(
            self.scores.items(), key=lambda item: (item[0][0], -item[1][1], item[0][1:])
        ):
            name, plugin, skill, kind = key
            component = {"plugin": plugin, "skill": skill, "kind": kind}
            if key in self.store_verdicts:
                re_derivable, notes = self.broken_lane_evidence({surface.lane})
                self.existing.append(
                    {
                        "native": name,
                        "class": surface.klass,
                        "lane": surface.lane,
                        "component": component,
                        "score": score,
                        "store_verdict": self.store_verdicts[key],
                        "re_derivable": re_derivable,
                        **({"evidence": notes} if notes else {}),
                    }
                )
                continue
            suppress, resurfaced = self.dismissal_state(
                key, surface.klass, surface.registrations
            )
            if suppress:
                continue
            self.add_discovered_candidate(
                _DiscoveredCandidate(
                    key=key,
                    klass=surface.klass,
                    lane=surface.lane,
                    registrations=surface.registrations,
                    score=score,
                    matched=matched,
                    scored_line=f"discovered: score {score} from shared tokens {', '.join(matched[:8])}",
                    resurfaced=resurfaced,
                )
            )

    def collect_unexamined_dismissals(self) -> None:
        for key, entry in sorted(self.store_dismissals.items()):
            if key in self.examined or key in self.store_verdicts:
                continue
            seen = self.native_index.get(key[0])
            missing = [
                side
                for side, present in (
                    ("native", seen is not None),
                    ("component", key[1:] in self.component_text),
                )
                if not present
            ]
            if missing or seen is None:
                self.orphaned.append(
                    {
                        "native": key[0],
                        "component": {
                            "plugin": key[1],
                            "skill": key[2],
                            "kind": key[3],
                        },
                        "missing": missing,
                        "as_of": entry.get("as_of"),
                        "date": entry.get("date"),
                    }
                )
                continue
            registrations = registrations_of(seen["entry"])
            suppress, resurfaced = self.dismissal_state(
                key, seen["class"], registrations
            )
            if suppress:
                continue
            _surface, score, matched = self.seed_scores.get(key, (None, None, None))
            self.add_discovered_candidate(
                _DiscoveredCandidate(
                    key=key,
                    klass=seen["class"],
                    lane=lane_of(seen),
                    registrations=registrations,
                    score=score,
                    matched=matched,
                    scored_line="below the discovery cut"
                    + (f": score {score}" if score is not None else ": not scored"),
                    resurfaced=resurfaced,
                )
            )

    def report_integrity(self) -> dict[str, Any]:
        info: dict[str, Any] = {
            "status": self.status,
            "cli_version": self.integrity.get("cli_version"),
            "validated_against": self.integrity.get("validated_against"),
            "counts_are": "floors" if self.status != "ok" else "totals",
        }
        if self.lanes is not None:
            lane_prefixes = tuple(f"{lane}:" for lane in LANE_ORDER) + tuple(
                f"{lane} lane broken:" for lane in LANE_ORDER
            )
            run_wide = [
                advisory
                for advisory in (self.integrity.get("advisories") or [])
                if isinstance(advisory, str) and not advisory.startswith(lane_prefixes)
            ]
            info["lanes"] = {
                lane: {
                    "status": state.get("status", "unknown"),
                    "counts_are": (
                        "not reportable"
                        if state.get("status") == "broken"
                        else "floors"
                        if state.get("status") != "ok" or run_wide
                        else "totals"
                    ),
                }
                for lane in LANE_ORDER
                if (state := self.lane_state(lane)) is not None
            }
        return info


def cmd_detect(args: argparse.Namespace) -> int:
    repo = Path(args.repo).resolve()
    loaded = _load_detect_inputs(args)
    if loaded is None:
        return 1
    inventory, pairs_data = loaded
    ctx = _DetectContext(repo, inventory, args)
    ctx.collect_seeded(pairs_data["pairs"])
    ctx.collect_discovered()
    ctx.collect_unexamined_dismissals()
    report = {
        "schema": 1,
        "repo": str(repo),
        "integrity": ctx.report_integrity(),
        "target_scan": {
            "skills": len(ctx.components["skills"]),
            "agents": len(ctx.components["agents"]),
        },
        "discovery": {
            "threshold": args.threshold,
            "top_k": args.top_k,
            "lanes_scored": sorted(ctx.lane_payloads),
            "surfaces_scored": len(ctx.surfaces),
            "components_scored": len(ctx.corpus),
            "seeded": sum(1 for c in ctx.candidates if c["origin"] == "seeded"),
            "discovered": sum(1 for c in ctx.candidates if c["origin"] == "discovered"),
            "existing": ctx.existing,
            "suppressed": ctx.suppressed,
            "resurfaced": sum(1 for c in ctx.candidates if c["resurfaced"]),
            "dismissals_orphaned": ctx.orphaned,
        },
        "candidates": ctx.candidates,
        "note": (
            "Candidates only. No verdict is assigned here: a person or a session "
            "acting on the owner's recorded direction writes each one in the store, "
            "never an unattended run."
        ),
    }
    text = json.dumps(report, indent=2, sort_keys=True) + "\n"
    if args.out:
        try:
            Path(args.out).write_text(text, encoding="utf-8")
        except OSError as exc:
            _fail(f"cannot write --out {args.out}: {exc}")
            return 1
        print(f"wrote {args.out}", file=sys.stderr)
    else:
        sys.stdout.write(text)
    if ctx.status == "broken":
        _fail("inventory integrity is broken - no native-side counts are reportable")
        return 1
    if ctx.status != "ok":
        broken_lanes = [
            lane
            for lane in LANE_ORDER
            if (ctx.lane_state(lane) or {}).get("status") == "broken"
        ]
        detail = (
            f"; lane(s) {', '.join(broken_lanes)} broken, their counts are not "
            "reportable and their candidates are marked re_derivable: false"
            if broken_lanes
            else "; every native-side count is a floor"
        )
        print(f"degraded: inventory integrity is {ctx.status}{detail}", file=sys.stderr)
        return 3
    return 0


def cmd_generate(args: argparse.Namespace) -> int:
    store_path = Path(args.store)
    view_path = Path(args.view)
    store, error = load_json(store_path)
    if error is not None:
        _fail(error)
        return 1
    if _failed(validate_store(store)):
        return 1
    rows = store["rows"]
    dismissals = store.get("dismissals") or []
    counts = f"{len(rows)} row(s), {len(dismissals)} dismissal(s)"
    existing = view_path.read_text(encoding="utf-8") if view_path.is_file() else None
    text, error = render_view(rows, existing, dismissals)
    if error is not None:
        _fail(error)
        return 1
    if args.check:
        if existing is None:
            _fail(f"{view_path} does not exist; run `generate` to create it")
            return 1
        if existing != text:
            _fail(
                f"{view_path} is out of sync with {store_path}; run "
                "`overlap.py generate` and commit the result"
            )
            return 1
        print(f"{view_path} is in sync with {store_path} ({counts})")
        return 0
    try:
        view_path.parent.mkdir(parents=True, exist_ok=True)
        view_path.write_text(text, encoding="utf-8")
    except OSError as exc:
        _fail(f"cannot write {view_path}: {exc}")
        return 1
    print(f"wrote {view_path} ({counts})")
    return 0


def _check_cli_version_advisories(
    rows: list[dict[str, Any]], cli_version: str | None
) -> list[str]:
    recorded = sorted(
        {
            match.group(1)
            for row in rows
            if row["observation"]["class"] == "extraction"
            for match in [VERSION_RE.search(row["observation"]["detail"])]
            if match
        }
    )
    current, how = (
        (cli_version, "--cli-version") if cli_version else current_cli_version()
    )
    if current is None:
        return [
            f"CLI version comparison not locally decidable ({how}); the recorded "
            f"extraction version(s) {', '.join(recorded) or 'none'} were not checked"
        ]
    if not recorded:
        return [
            f"no extraction-evidence row records a version to compare against {current}"
        ]
    stale = [version for version in recorded if version != current]
    if stale:
        return [
            f"recorded extraction version(s) {', '.join(stale)} differ from the "
            f"current build {current} (read via {how}); rows sourced from them are "
            "stale-but-honest until re-derived"
        ]
    return []


def _check_upstream_sha_advisories(
    rows: list[dict[str, Any]], upstream_shas: list[str] | None
) -> list[str]:
    recorded_shas = sorted(
        {
            match.group(0)
            for row in rows
            if row["observation"]["class"] == "upstream-source"
            for match in [UPSTREAM_SHA_RE.search(row["observation"]["detail"])]
            if match
        }
    )
    if not recorded_shas:
        return []
    advisories: list[str] = []
    current_shas: list[str] = []
    for raw in upstream_shas or []:
        candidate = raw.strip().lower()
        if not re.fullmatch(r"[0-9a-f]{8,40}", candidate):
            advisories.append(
                f"--upstream-sha {raw!r} is not an 8-40 character "
                "hex commit prefix; the recorded upstream commit(s) "
                f"{', '.join(recorded_shas)} were not checked against it"
            )
            continue
        current_shas.append(candidate)
    if current_shas:
        drifted = [
            sha
            for sha in recorded_shas
            if not any(
                sha.startswith(current) or current.startswith(sha)
                for current in current_shas
            )
        ]
        if drifted:
            advisories.append(
                f"recorded upstream commit(s) {', '.join(drifted)} differ from "
                f"--upstream-sha {', '.join(current_shas)}; rows sourced from them "
                "are stale-but-honest until re-derived"
            )
    elif not upstream_shas:
        advisories.append(
            "upstream commit comparison not locally decidable (no --upstream-sha); "
            f"the recorded upstream commit(s) {', '.join(recorded_shas)} were not "
            "checked"
        )
    return advisories


def cmd_self_check(args: argparse.Namespace) -> int:
    store_path = Path(args.store)
    view_path = Path(args.view)
    repo = Path(args.repo).resolve()
    problems: list[str] = []
    advisories: list[str] = []

    if not store_path.is_file():
        print(
            f"degraded: no store at {store_path} - nothing to check "
            "(report-only mode; the apply machinery is unavailable here)"
        )
        return 3

    store, error = load_json(store_path)
    if error is not None:
        _fail(error)
        return 1
    problems.extend(validate_store(store))
    if _failed(problems):
        print(f"SELF-CHECK broken: {len(problems)} problem(s) in {store_path}")
        return 1

    rows = store["rows"]

    existing = view_path.read_text(encoding="utf-8") if view_path.is_file() else None
    if existing is None:
        problems.append(
            f"the generated view {view_path} does not exist; run `generate`"
        )
    else:
        text, error = render_view(rows, existing, store.get("dismissals") or [])
        if error is not None:
            problems.append(error)
        elif text != existing:
            problems.append(
                f"{view_path} is out of sync with {store_path}; run `overlap.py generate`"
            )

    problems.extend(check_baked_parity(repo, rows))
    advisories.extend(check_presence_mentions(repo))
    problems.extend(check_native_suggestions_setting(repo))

    unbaked_boundary = [
        _row_label(row, index)
        for index, row in enumerate(rows)
        if row["verdict"] != "defer"
        and row["observation"]["class"] == "extraction"
        and row["component"].get("kind") != "agent"
        and not row["baked"]["boundary_section"]
    ]
    if unbaked_boundary:
        problems.append(
            f"{len(unbaked_boundary)} non-defer extraction row(s) carry no Boundary "
            "section in their component (the verdict is recorded but the model never "
            "reads it; the section lands with the row, in the same change): "
            f"{', '.join(unbaked_boundary)}"
        )

    advisories.extend(_check_cli_version_advisories(rows, args.cli_version))
    advisories.extend(_check_upstream_sha_advisories(rows, args.upstream_sha))

    if _failed(problems):
        print(
            f"SELF-CHECK broken: {len(problems)} problem(s), {len(rows)} row(s) checked"
        )
        return 1
    if advisories:
        for advisory in advisories:
            print(f"advisory: {advisory}")
        print(
            f"SELF-CHECK degraded: {len(advisories)} advisory(ies), {len(rows)} row(s) checked"
        )
        return 3
    print(f"SELF-CHECK ok: {len(rows)} row(s) checked")
    return 0


def _load_dismiss_sources(
    args: argparse.Namespace,
) -> tuple[Path, dict[str, Any], dict[str, Any], dict[str, Any]] | None:
    store_path = Path(args.store)
    if not store_path.is_file():
        _fail(f"no store at {store_path}; a dismissal is recorded in an adopted store")
        return None
    store, error = load_json(store_path)
    if error is not None:
        _fail(error)
        return None
    if _failed(validate_store(store)):
        return None
    inventory, error = load_json(Path(args.inventory))
    if error is not None:
        _fail(error)
        return None
    if not isinstance(inventory, dict) or inventory.get("schema") != INVENTORY_SCHEMA:
        _fail(f"inventory `schema` must be {INVENTORY_SCHEMA}")
        return None
    seen = build_native_index(inventory, _lane_payloads(inventory)).get(args.native)
    if seen is None:
        _fail(
            f"`{args.native}` is absent from this extraction; a dismissal fingerprints "
            "the native registration text, so the surface must be observed"
        )
        return None
    return store_path, store, inventory, seen


def cmd_dismiss(args: argparse.Namespace) -> int:
    """Record (or refresh) a ruling that a pair is not an overlap."""
    loaded = _load_dismiss_sources(args)
    if loaded is None:
        return 1
    store_path, store, inventory, seen = loaded
    if not NATIVE_NAME_RE.fullmatch(args.native):
        _fail(f"--native must match {NATIVE_NAME_RE.pattern}")
        return 1
    reason = args.reason.strip()
    if not reason or len(reason) > REASON_MAX:
        _fail(f"--reason must be 1 to {REASON_MAX} characters, got {len(reason)}")
        return 1
    plugin, _sep, skill = args.component.partition(":")
    if not valid_segment(plugin) or not valid_segment(skill):
        _fail(
            "--component must be <plugin>:<name>, each segment matching "
            f"{SEGMENT_RE.pattern}"
        )
        return 1
    repo = Path(args.repo).resolve()
    group = "agents" if args.kind == "agent" else "skills"
    if f"{plugin}:{skill}" not in scan_components(repo)[group]:
        _fail(f"component {plugin}:{skill} ({args.kind}) is not in this repo")
        return 1
    path = component_path(repo, plugin, skill, args.kind)
    try:
        frontmatter, _body = split_frontmatter(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError):
        _fail(f"component {plugin}:{skill} ({args.kind}) is unreadable")
        return 1
    component = {"plugin": plugin, "skill": skill, "kind": args.kind}
    key = pair_key(args.native, component)
    if any(pair_key(r["native"]["name"], r["component"]) == key for r in store["rows"]):
        _fail(
            f"{args.native} -> {args.component} already has a verdict row; a ruled "
            "overlap is never dismissed (change the row instead)"
        )
        return 1
    as_of = str(
        args.as_of or (inventory.get("integrity") or {}).get("cli_version") or ""
    ).strip()
    entry = {
        "native": {"name": args.native, "class": seen["class"]},
        "component": component,
        "reason": reason,
        "as_of": as_of,
        "date": (
            args.date or datetime.datetime.now().astimezone().date().isoformat()
        ).strip(),
        "fingerprint": {
            "native": fingerprint(
                discover.scored_text(registrations_of(seen["entry"]))
            ),
            "component": fingerprint(frontmatter_description(frontmatter)),
        },
    }
    previous = store.get("dismissals") or []
    dismissals = [
        d for d in previous if pair_key(d["native"]["name"], d["component"]) != key
    ]
    dismissals.append(entry)
    dismissals.sort(key=lambda d: pair_key(d["native"]["name"], d["component"]))
    store["dismissals"] = dismissals
    if _failed(validate_store(store)):
        return 1
    store_path.write_text(
        json.dumps(store, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )
    action = "refreshed" if len(dismissals) == len(previous) else "recorded"
    print(
        f"{action} dismissal {args.native} -> {args.component} ({args.kind}) in "
        f"{store_path}; run `overlap.py generate`"
    )
    return 0


def build_parser(default_repo: Path, default_pairs: Path) -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description=(
            "Native-overlap detection, registry generation, and freshness self-check "
            "(exit 0 ok, 1 broken, 3 degraded; 2 is argparse's usage error)."
        )
    )
    subparsers = parser.add_subparsers(dest="command", required=True)

    def add_paths(sub: argparse.ArgumentParser) -> None:
        sub.add_argument(
            "--repo",
            default=str(default_repo),
            help="repository root to scan (default: cwd)",
        )
        sub.add_argument(
            "--store",
            default=None,
            help="verdict/record store (default: <repo>/docs/native-surfaces/records.json)",
        )
        sub.add_argument(
            "--view",
            default=None,
            help="generated registry view (default: <repo>/docs/native-surfaces.md)",
        )

    detect = subparsers.add_parser(
        "detect", help="emit overlap candidates (never verdicts)"
    )
    detect.add_argument("--inventory", required=True, help="inventory.py JSON output")
    detect.add_argument(
        "--pairs", default=str(default_pairs), help="seeded canonical-pairs JSON"
    )
    detect.add_argument(
        "--out", help="write the candidate report here instead of stdout"
    )
    detect.add_argument(
        "--threshold",
        type=float,
        default=discover.DEFAULT_THRESHOLD,
        help=(
            "lowest similarity score a discovered pair needs, 0-1 "
            f"(default: {discover.DEFAULT_THRESHOLD})"
        ),
    )
    detect.add_argument(
        "--top-k",
        type=int,
        default=discover.DEFAULT_TOP_K,
        help=(
            "most discovered components kept per native surface; 0 turns "
            f"discovery off (default: {discover.DEFAULT_TOP_K})"
        ),
    )
    add_paths(detect)

    generate = subparsers.add_parser(
        "generate", help="render the store into the registry view"
    )
    generate.add_argument(
        "--check", action="store_true", help="fail on drift instead of writing"
    )
    add_paths(generate)

    self_check = subparsers.add_parser(
        "self-check",
        help="deterministic freshness gate over store, view, and baked lines",
    )
    self_check.add_argument(
        "--cli-version",
        default=None,
        help=(
            "compare recorded extraction versions against this value instead of probing "
            "`claude --version` (test and offline-CI seam; neither path ever re-extracts "
            "the binary)"
        ),
    )
    self_check.add_argument(
        "--upstream-sha",
        action="append",
        default=None,
        help=(
            "compare upstream-source rows' recorded commits against this SHA; repeat "
            "the flag once per upstream repository the store cites (offline seam; the "
            "registry never fetches upstream itself - without the flag the comparison "
            "is reported as not locally decidable)"
        ),
    )
    add_paths(self_check)

    dismiss = subparsers.add_parser(
        "dismiss",
        help=(
            "record a ruling that a candidate pair is not an overlap; detect "
            "suppresses it until either side's description changes"
        ),
    )
    dismiss.add_argument("--inventory", required=True, help="inventory.py JSON output")
    dismiss.add_argument("--native", required=True, help="native surface name")
    dismiss.add_argument(
        "--component", required=True, help="our component as <plugin>:<name>"
    )
    dismiss.add_argument("--kind", choices=COMPONENT_KINDS, default="skill")
    dismiss.add_argument(
        "--reason", required=True, help="one line: why the pair is not an overlap"
    )
    dismiss.add_argument(
        "--as-of",
        default=None,
        help="Claude Code version ruled against (default: the inventory's cli_version)",
    )
    dismiss.add_argument(
        "--date", default=None, help="ruling date, YYYY-MM-DD (default: today)"
    )
    add_paths(dismiss)
    return parser


def main(argv: list[str] | None = None) -> int:
    if sys.version_info < MIN_PYTHON:
        print(
            f"python {MIN_PYTHON[0]}.{MIN_PYTHON[1]}+ required, running "
            f"{'.'.join(str(part) for part in sys.version_info[:3])}",
            file=sys.stderr,
        )
        return 1

    here = Path(__file__).resolve().parent
    default_pairs = here.parent / "reference" / "canonical-pairs.json"
    parser = build_parser(Path.cwd(), default_pairs)
    args = parser.parse_args(argv)

    repo = Path(args.repo)
    if args.store is None:
        args.store = str(repo / "docs" / "native-surfaces" / "records.json")
    if args.view is None:
        args.view = str(repo / "docs" / "native-surfaces.md")

    commands = {
        "detect": cmd_detect,
        "generate": cmd_generate,
        "dismiss": cmd_dismiss,
        "self-check": cmd_self_check,
    }
    return commands[args.command](args)


if __name__ == "__main__":
    sys.exit(main())
