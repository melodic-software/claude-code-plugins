#!/usr/bin/env python3
"""Generate the options reference block in each plugin README from its manifest.

    scripts/sync-plugin-options-docs.py           rewrite every plugin README
    scripts/sync-plugin-options-docs.py --check   fail if any README is stale

SINGLE SOURCE OF TRUTH: `plugins/<name>/.claude-plugin/plugin.json` -> `userConfig`.
The block between the markers below is GENERATED. Never hand-edit it: add or change
the option in the manifest and re-run this script. CI runs `--check` and rejects drift,
the same contract `scripts/sync-shared-copies.sh` uses for the shared hook library.

Why a generated block rather than prose alone: a hand-written Configuration section
carries nuance a generator cannot (see plugins/actionlint/README.md, which explains the
stdin timeout's slicing behavior). That prose is preserved untouched. What it cannot
guarantee is COMPLETENESS and FRESHNESS -- an option added to the manifest six months
from now is silently undocumented. The generated block guarantees both; the prose keeps
the nuance. They sit next to each other in the plugin's own folder so they change together.
"""

from __future__ import annotations

import json
import os
import pathlib
import re
import sys

BEGIN = "<!-- BEGIN GENERATED: plugin options. Edit plugin.json, then run scripts/sync-plugin-options-docs.py -->"
LEGACY_BEGIN = "<!-- BEGIN GENERATED: plugin options — edit plugin.json, then run scripts/sync-plugin-options-docs.py -->"
END = "<!-- END GENERATED: plugin options -->"

REPO = pathlib.Path(
    os.environ.get("CHECK_DATA_ROOT") or pathlib.Path(__file__).resolve().parent.parent
)
PLUGINS = REPO / "plugins"

MARKETPLACE = "<marketplace>"


CONVENTION_PATH = "docs/contracts/plugin-reconfiguration/README.md"
CONVENTION_URL = (
    "https://github.com/melodic-software/claude-code-plugins/blob/main/"
    + CONVENTION_PATH
)


def convention_cite(plugin: str) -> str:
    if plugin in {"github", "autonomy"}:
        return f"this marketplace's plugin-reconfiguration convention (`{CONVENTION_PATH}`)"
    return f"the [plugin-reconfiguration convention]({CONVENTION_URL})"


UNINSTALL_DOCS = (
    "https://code.claude.com/docs/en/plugins/cli-reference"
    "#what-an-uninstall-deletes-and-keeps"
)
CONFIGURE_DOCS = (
    "https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure"
)
INSTALL_DOCS = "https://code.claude.com/docs/en/plugins/cli-reference#plugin-install"
SESSION_DOCS = (
    "https://code.claude.com/docs/en/plugins/cli-reference#plugin-in-a-session"
)
USER_CONFIG_DOCS = (
    "https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration"
)
PLUGIN_CONFIGS_DOCS = "https://code.claude.com/docs/en/settings-reference#pluginconfigs"


CODE_SPAN = re.compile(r"(`[^`]*`)")
# A `<name>` placeholder and the non-space text joined to it; an autolink such
# as <https://example.com> and an HTML comment are left alone.
_NAME = r"<(?![A-Za-z][A-Za-z0-9+.-]{1,31}:[^\s<>]*>)[^\s<>!][^<>]*>"
PLACEHOLDER = re.compile(rf"(?:[^\s<]|{_NAME})*{_NAME}(?:[^\s<]|{_NAME})*")
CLOSERS = {")": "(", "]": "["}
OPENERS = {"(": ")", "[": "]"}


def _code_span(match: re.Match[str]) -> str:
    """Wrap one placeholder token in a code span, leaving trailing punctuation,
    enclosing brackets and unbalanced brackets outside it."""
    token, head, tail = match.group(0), "", ""
    while True:
        if token[-1] in ".,;:" or (
            token[-1] in CLOSERS
            and token.count(token[-1]) > token.count(CLOSERS[token[-1]])
        ):
            token, tail = token[:-1], token[-1] + tail
        elif token[0] in OPENERS and (
            token[-1] == OPENERS[token[0]]
            or token.count(token[0]) > token.count(OPENERS[token[0]])
        ):
            if token[-1] == OPENERS[token[0]]:
                token, tail = token[:-1], token[-1] + tail
            token, head = token[1:], head + token[0]
        else:
            return f"{head}`{token}`{tail}"


def escape_cell(text: str) -> str:
    """Neutralize prose for one table cell: a `<name>` placeholder outside a code
    span goes into one (bare, markdown reads it as an HTML tag), `|` is escaped
    everywhere, and `[`, `]` and `$` (math) outside code spans."""
    text = "".join(
        part if i % 2 else PLACEHOLDER.sub(_code_span, part)
        for i, part in enumerate(CODE_SPAN.split(text))
    )
    return "".join(
        part
        if i % 2
        else part.replace("[", "\\[").replace("]", "\\]").replace("$", "\\$")
        for i, part in enumerate(CODE_SPAN.split(text))
    ).replace("|", "\\|")


def render(plugin: str, marketplace: str, options: dict) -> str:
    lines = [
        BEGIN,
        "",
        "### Options reference",
        "",
        "Generated from this plugin's `.claude-plugin/plugin.json`. For how Claude Code asks for",
        f"these and hands them to the plugin, see [User configuration]({USER_CONFIG_DOCS}).",
        "",
        "| Option | Type | Default | Description |",
        "| --- | --- | --- | --- |",
    ]
    for key, spec in options.items():
        typ = spec.get("type", "string")
        if spec.get("multiple"):
            typ = f"{typ} (multiple)"
        bounds = [f"{k} {spec[k]}" for k in ("min", "max") if k in spec]
        if spec.get("required"):
            bounds.insert(0, "required")
        if bounds:
            typ = f"{typ}<br>*{', '.join(bounds)}*"
        default = spec.get("default", "")
        default = (
            "*(none)*"
            if default == ""
            else "`" + json.dumps(default).replace("|", "\\|") + "`"
        )
        desc = escape_cell(
            " ".join(str(spec.get("description", spec.get("title", ""))).split())
        )
        if spec.get("sensitive"):
            desc = f"**Sensitive.** {desc}"
        lines.append(f"| `{key}` | {typ} | {default} | {desc} |")

    cite = convention_cite(plugin)
    sensitive = [k for k, s in options.items() if s.get("sensitive")]
    settable_by_hand = len(sensitive) < len(options)
    sensitive_note = (
        [
            "",
            f"Never put this plugin's `sensitive` option(s) ({', '.join(f'`{k}`' for k in sensitive)})"
            f" on a command line or, by hand, in a settings file. How `plugin configure` handles one is recorded in {cite}.",
        ]
        if sensitive
        else []
    )

    lines += [
        "",
        "### How to set these",
        "",
        f"Set the options above for `{plugin}@{marketplace}`, replacing `{marketplace}` with the",
        "marketplace you installed this plugin from:",
        "",
        f"- **In a session or headless:** [`/plugin` in a session]({SESSION_DOCS}) or",
        f"  [`claude plugin configure`]({CONFIGURE_DOCS}). The configure command is the preferred",
        f"  headless route in {cite}, which records its limits.",
        *(
            [
                f"- **By hand:** under [`pluginConfigs`]({PLUGIN_CONFIGS_DOCS}) in your **user** settings."
            ]
            if settable_by_hand
            else []
        ),
        *sensitive_note,
        "",
        f"Do **not** uninstall the plugin to reconfigure it: see [What an uninstall deletes and keeps]({UNINSTALL_DOCS}).",
        f"For a Claude Code release without `plugin configure`, see [Plugin install]({INSTALL_DOCS})."
        if settable_by_hand
        else "Every option here is `sensitive`, so the install fallback for a release without `plugin configure` does not apply.",
        "",
        "### Upstream documentation",
        "",
        f"- [User configuration]({USER_CONFIG_DOCS})",
        f"- [Plugin configure]({CONFIGURE_DOCS})",
        f"- [Plugin install options]({INSTALL_DOCS})",
        "- [Plugins and skills settings](https://code.claude.com/docs/en/settings-reference#plugins-and-skills)",
        "- [Settings files and who they affect](https://code.claude.com/docs/en/settings#settings-files-and-who-they-affect)",
        "- [Manage installed plugins](https://code.claude.com/docs/en/plugins/install#manage-installed-plugins)",
        "",
        END,
    ]
    return "\n".join(lines)


def split_block(readme: str) -> tuple[str, str] | None:
    if END not in readme:
        return None
    begin = BEGIN if BEGIN in readme else LEGACY_BEGIN
    if begin not in readme:
        return None
    return readme[: readme.index(begin)], readme[readme.index(END) + len(END) :]


def splice(readme: str, block: str) -> str:
    halves = split_block(readme)
    if halves is not None:
        head, tail = halves
        return head + block + tail
    marker = "\n## License"
    if marker in readme:
        i = readme.index(marker)
        return readme[:i] + "\n" + block + "\n" + readme[i:]
    return readme.rstrip("\n") + "\n\n" + block + "\n"


def strip_stale_block(readme: pathlib.Path, check: bool) -> str | None:
    if not readme.exists():
        return None
    halves = split_block(readme.read_text(encoding="utf-8"))
    if halves is None:
        return None
    if check:
        return "stale"
    head, tail = halves
    stripped = (head.rstrip("\n") + "\n" + tail.lstrip("\n")).rstrip("\n") + "\n"
    readme.write_text(stripped, encoding="utf-8", newline="\n")
    print(f"  removed stale block: plugins/{readme.parent.name}/README.md (0 options)")
    return "wrote"


def main() -> int:
    check = "--check" in sys.argv
    stale, wrote, skipped = [], 0, 0
    for d in sorted(PLUGINS.iterdir()):
        manifest = d / ".claude-plugin" / "plugin.json"
        readme = d / "README.md"
        if not manifest.exists():
            continue
        try:
            options = (
                json.loads(manifest.read_text(encoding="utf-8")).get("userConfig") or {}
            )
        except json.JSONDecodeError as exc:
            print(f"  MANIFEST UNPARSABLE: {d.name}: {exc}", file=sys.stderr)
            return 2
        if not options:
            removal = strip_stale_block(readme, check)
            if removal is None:
                skipped += 1
            elif removal == "stale":
                stale.append(d.name)
            else:
                wrote += 1
            continue
        if not readme.exists():
            print(
                f"  MISSING README: {d.name} declares {len(options)} option(s)",
                file=sys.stderr,
            )
            stale.append(d.name)
            continue
        current = readme.read_text(encoding="utf-8")
        updated = splice(current, render(d.name, MARKETPLACE, options))
        if updated != current:
            if check:
                stale.append(d.name)
            else:
                readme.write_text(updated, encoding="utf-8", newline="\n")
                wrote += 1
                print(f"  synced: plugins/{d.name}/README.md ({len(options)} options)")

    if check:
        if stale:
            print(
                f"\nSTALE options docs in {len(stale)} plugin(s): {', '.join(stale)}",
                file=sys.stderr,
            )
            print("Run: python scripts/sync-plugin-options-docs.py", file=sys.stderr)
            return 1
        print("plugin options docs: up to date")
        return 0
    print(f"\nsynced {wrote} README(s); {skipped} plugin(s) declare no options")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
