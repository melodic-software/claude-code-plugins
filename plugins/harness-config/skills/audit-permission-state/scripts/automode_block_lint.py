from __future__ import annotations

import json
import re
import sys
from pathlib import Path
from typing import Any, cast


def load(path: str) -> tuple[Any, str | None]:
    raw = Path(path).read_text(encoding="utf-8", errors="replace")
    try:
        return json.loads(raw, strict=False), None
    except json.JSONDecodeError as exc:
        return None, str(exc)


config, config_err = load(sys.argv[1])
defaults, defaults_err = load(sys.argv[2])

if config is None or defaults is None:
    print(
        "BLOCK-NOTE: autoMode block lane could not parse the classifier output even "
        "with a non-strict parser (%s). Reporting it as unread rather than as an "
        "empty block." % (config_err or defaults_err)
    )
    print("automode summary findings=0 sections=0 status=unparsable")
    raise SystemExit(0)

for _payload, _name in ((config, "config"), (defaults, "defaults")):
    if not isinstance(_payload, dict):
        print(
            f"BLOCK-NOTE: autoMode block lane read the {_name} payload but it is a {type(_payload).__name__}, not "
            "an object with the four rule sections. Reporting it as unusable rather "
            "than as an empty block."
        )
        print("automode summary findings=0 sections=0 status=unexpected-shape")
        raise SystemExit(0)

SECTIONS = ("environment", "allow", "soft_deny", "hard_deny")
findings = 0


def finding(severity: str, check: str, section: str, detail: str) -> None:
    global findings
    print(f"finding {severity} [{check}] {section} {detail}")
    findings += 1


unusable_sections: list[str] = []


def entries(block: dict[str, Any], name: str) -> list[Any]:
    value: Any = block.get(name)
    if value is None:
        return []
    if isinstance(value, list):
        return cast("list[Any]", value)
    unusable_sections.append(f"{name} ({type(value).__name__})")
    return []


def label_of(entry: object) -> str:
    if not isinstance(entry, str):
        return ""
    return re.split(r"[:\[]", entry, maxsplit=1)[0].strip()


def subject_of(entry: object) -> str:
    return re.sub(r"[^a-z0-9]+", " ", label_of(entry).lower()).strip()


current = {s: entries(config, s) for s in SECTIONS}
built_ins = {s: entries(defaults, s) for s in SECTIONS}
present = [s for s in SECTIONS if s in config]

customized: list[str] = []
for _s in present:
    _cur = current[_s]
    _base = built_ins[_s]
    if any(e not in _base for e in _cur) or any(e not in _cur for e in _base):
        customized.append(_s)
if present:
    if customized:
        print(
            "AUTOMODE-NOTE: customized section(s): {}. Still the built-in list: {}. "
            "Only a customized section can carry your own rules, and only it can "
            'discard built-in entries by omitting "$defaults".'.format(
                ",".join(customized),
                ",".join(s for s in present if s not in customized) or "none",
            )
        )
    else:
        print(
            f"AUTOMODE-NOTE: all {len(present)} section(s) present are the built-in lists, unmodified. "
            "No custom rule of yours is in force here, so a finding count of zero says "
            "the shipped defaults are intact, not that your rules are clean."
        )

for section in SECTIONS:
    custom = current[section]
    if not custom:
        continue
    if any(isinstance(e, str) and e.strip() == "$defaults" for e in custom):
        continue
    built_in = built_ins[section]
    missing = [e for e in built_in if e not in custom]
    if not missing:
        continue
    finding(
        "error",
        "C4-defaults",
        section,
        f'"$defaults" is absent and {len(missing)} of the {len(built_in)} built-in {section} entries are gone with it: '
        "a customized section REPLACES the built-in list rather than adding to it. "
        'Add "$defaults" to keep them. First missing: '
        + (label_of(missing[0]) or "(unlabeled)"),
    )

by_subject: dict[str, set[str]] = {}
for section in ("allow", "soft_deny", "hard_deny"):
    for entry in current[section]:
        subject = subject_of(entry)
        if not subject:
            continue
        by_subject.setdefault(subject, set()).add(section)

for subject, sections in sorted(by_subject.items()):
    if "allow" in sections and (sections & {"soft_deny", "hard_deny"}):
        other = sorted(sections - {"allow"})
        finding(
            "warning",
            "C2b-contradiction",
            "allow",
            'the subject "{}" appears in both allow and {} -- the classifier reads '
            "both, so decide which one governs rather than leaving it to resolve them".format(
                subject, "/".join(other)
            ),
        )

hard_subjects = {s for s in map(subject_of, current["hard_deny"]) if s}
for section in ("allow", "soft_deny"):
    for entry in current[section]:
        subject = subject_of(entry)
        if subject and subject in hard_subjects:
            finding(
                "warning",
                "C3-shadowed",
                section,
                f'the subject "{subject}" is already in hard_deny, which cannot be overridden, '
                "so this entry can never change an outcome",
            )

PROVENANCE = re.compile(
    r"\b20\d\d-\d\d-\d\d\b|https?://\S+/(?:issues|pull)/\d+|(?<![\w/.:-])(?:[\w.-]+/[\w.-]+)?#\d+\b"
)
for section in SECTIONS:
    built_in = built_ins[section]
    for entry in current[section]:
        if not isinstance(entry, str) or entry in built_in:
            continue
        hit = PROVENANCE.search(entry)
        if hit:
            finding(
                "info",
                "C5-provenance",
                section,
                '"{}" carries provenance text ({}): move dates and issue references to '
                "git history and keep the entry to the rule".format(
                    label_of(entry) or "(unlabeled)", hit.group(0)
                ),
            )

if unusable_sections:
    print(
        "BLOCK-NOTE: section(s) {} are present but are not lists of entries, so no "
        "check could examine them. The findings below cover the remaining sections "
        "only.".format(", ".join(sorted(set(unusable_sections))))
    )
print(
    f"automode summary findings={findings} sections={len(present)} "
    f"status={'partial' if unusable_sections else 'read'}"
)
