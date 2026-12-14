"""Harness-agnostic PowerShell string-data stripping and mutation-spelling rules."""

from __future__ import annotations

import re
import unicodedata
from collections.abc import Callable

_PATH_SEPARATOR = re.compile(r"[/\\:]")
_POWERSHELL_TYPOGRAPHIC_QUOTES = frozenset("\u2018\u2019\u201a\u201b\u201c\u201d\u201e")
_POWERSHELL_CODE_CHARS = frozenset("$`#()[]{}@&;|<>")
_POWERSHELL_HERE_STRING_OPEN = re.compile(r"@(['\"])[ \t]*\r?\n")
_POWERSHELL_EXECUTORS = frozenset(
    {
        "pwsh",
        "powershell",
        "iex",
        "invoke-expression",
        "start-process",
        "saps",
        "start",
        "cmd",
        "bash",
        "sh",
        "wsl",
        "invoke-item",
        "ii",
        "invoke-command",
        "icm",
        "start-job",
        "sajb",
    }
)
LAUNCHER_WRAPPERS = frozenset(
    {
        "env",
        "nohup",
        "nice",
        "time",
        "timeout",
        "setsid",
        "stdbuf",
        "sudo",
        "doas",
        "exec",
        "command",
    }
)
_POWERSHELL_INTERPRETER = re.compile(
    r"(?<![\w.\-])(?:py|python[\w.\-]*)(?![\w\-])", re.IGNORECASE
)

_POWERSHELL_MUTATION_WORDS = re.compile(
    r"(?i)(?<![\w./\\-])("
    r"remove-item|rm|rmdir|del|erase|rd|ri|clear-content|clear-recyclebin|rimraf|unlink"
    r"|sendtorecyclebin|deletefile|deletedirectory|removedirectory"
    r"|move-item|rename-item|mv|move|ren|rename"
    r"|set-content|out-file|add-content"
    r"|format-volume|clear-disk|initialize-disk"
    r")(?![\w-])"
)
_POWERSHELL_RELIEF_HEADS = frozenset(
    {
        "write-output",
        "echo",
        "write-host",
        "get-childitem",
        "gci",
        "ls",
        "dir",
        "where-object",
        "where",
        "?",
        "select-object",
        "sort-object",
        "measure-object",
        "select-string",
        "sls",
        "format-table",
        "format-list",
        "out-string",
        "out-null",
        "get-content",
        "gc",
        "cat",
        "test-path",
        "get-item",
    }
)
_POWERSHELL_RELIEF_SUBCOMMANDS: dict[str, frozenset[str]] = {
    "git": frozenset({"log", "show", "status", "diff", "commit"}),
    "gh": frozenset({"issue", "pr", "search"}),
}
_POWERSHELL_RELIEF_RAW_FALLBACK = re.compile(
    r"[`\x80-\U0010ffff]|[$@]\(|@['\"]|\$\{|--%"
)
_POWERSHELL_QUOTED_LITERAL = re.compile(r"'(?:[^']|'')*'|\"(?:[^\"]|\"\")*\"")
_POWERSHELL_RELIEF_MASKED_FALLBACK = re.compile(r"#|::|\.[\w'$\s]*\(|(?<![>&])&(?!&)")
_POWERSHELL_SEGMENT_SPLIT = re.compile(r"&&|[|;\r\n{}()]")
_POWERSHELL_PIPELINE_VARIABLE = re.compile(r"(?i)\$(?:_|psitem)(?!\w)")
_POWERSHELL_NEW_ITEM_FORCE = re.compile(
    r"(?i)(?<![\w./\\-])new-item(?![\w-]).*-force\b"
)
_POWERSHELL_OUTPUT_REDIRECT = re.compile(
    r"(?i)(?<![<>])>(?![=>&])(?![^\S\n]*\$null(?=[\s;|)}]|$))"
)
_POWERSHELL_APPEND_REDIRECT = re.compile(
    r"(?i)(?<![<>])>>(?![^\S\n]*\$null(?=[\s;|)}]|$))"
)
_POWERSHELL_DOTNET_DELETE = re.compile(r"(?i)(::\s*delete|\.\s*delete\s*\()")
_POWERSHELL_ROBOCOPY_PURGE = re.compile(
    r"(?i)(?<![\w-])robocopy(\.exe)?(?![\w-]).*(/mir|/purge|/mov|/move)(?![\w-])"
)
_POWERSHELL_QUALIFIED_DELETE = re.compile(
    r"(?i)[a-z][\w.]*\\(remove-item|clear-content|clear-recyclebin)(?![\w-])"
)
_POWERSHELL_VB_FILESYSTEM_DELETE = re.compile(
    r"(?i)Microsoft\.VisualBasic\.FileIO\.FileSystem\s*\]?\s*::\s*"
    r"Delete(?:File|Directory)\b"
)
_POWERSHELL_SHELL_APP_NAMESPACE_BIN = re.compile(
    r"(?i)NameSpace\s*\(\s*(?:10|0x0*a)\s*\)"
)
_POWERSHELL_SHELL_APP_BIN_ACTION = re.compile(
    r"(?i)(?<![\w])(?:MoveHere|InvokeVerb(?:Ex)?)\b"
)
_POWERSHELL_SHELL_APP_INVOKE_VERB_ARG = re.compile(
    r"(?i)(?<![\w])InvokeVerb(?:Ex)?\s*\(\s*(?P<quote>[\"'])(?P<verb>[^\"']*)(?P=quote)"
)
_SHELL_APP_DELETE_VERB_NAMES = frozenset({"delete"})
_POWERSHELL_LITERAL_PATH = re.compile(
    r"""'([^']*)'|"([^"]*)"|(?<![\w'"])([A-Za-z]:[\\/][^\s'"`;|(){}]*)"""
)


def display_text(value: str) -> str:
    return "".join(
        char if char.isprintable() else char.encode("unicode_escape").decode()
        for char in value
    )


_UNSAFE_CATEGORIES = frozenset({"Cc", "Cf", "Co", "Cn", "Cs", "Zl", "Zp", "Zs"})
_DEFAULT_IGNORABLE = re.compile(
    "[\u034f\u115f\u1160\u17b4\u17b5\u180b-\u180f\u3164\uffa0\ufe00-\ufe0f\U000e0000-\U000e0fff]"
)


def _display_unsafe(command: str) -> bool:
    return any(
        char not in "\t "
        and (
            unicodedata.category(char) in _UNSAFE_CATEGORIES
            or _DEFAULT_IGNORABLE.match(char) is not None
        )
        for char in command
    )


def owner_run_tail(command: str, tool_name: str) -> str:
    """The closing lines of a denial: hand the exact command to the owner."""
    if _display_unsafe(command):
        return (
            "Do not retry it another way. The command holds characters that cannot "
            "be shown safely, so it is not repeated for the owner to run."
        )
    if tool_name == "PowerShell":
        return (
            "Do not retry it another way. If it is still needed, ask the owner to "
            f"run it themselves in PowerShell:\n{command}"
        )
    return (
        "Do not retry it another way. If it is still needed, ask the owner to "
        f"run it themselves with the ! prefix:\n! {command}"
    )


def _consume_powershell_string(command: str, index: int) -> tuple[str, str, int] | None:
    here = _POWERSHELL_HERE_STRING_OPEN.match(command, index)
    if here:
        quote = here.group(1)
        closer = re.compile(r"\r?\n" + re.escape(quote) + "@").search(
            command, here.end() - 1
        )
        if closer is None:
            return None
        return quote, command[here.end() : closer.start()], closer.end()
    quote = command[index]
    end = command.find(quote, index + 1)
    if end < 0:
        return None
    return quote, command[index + 1 : end], end + 1


def _strip_powershell_strings(command: str) -> str | None:
    out: list[str] = []
    index = 0
    while index < len(command):
        char = command[index]
        if char in {"'", '"'} or _POWERSHELL_HERE_STRING_OPEN.match(command, index):
            parsed = _consume_powershell_string(command, index)
            if parsed is None:
                return None
            quote, body, index = parsed
            if quote == '"' and ("$" in body or "`" in body):
                return None
            out.append("_")
            continue
        if char in _POWERSHELL_CODE_CHARS or (char.isspace() and char not in " \t"):
            return None
        out.append(char)
        index += 1
    return "".join(out)


def powershell_without_string_data(command: str) -> str | None:
    if any(char in _POWERSHELL_TYPOGRAPHIC_QUOTES for char in command) or (
        command.lstrip(" \t")[:1] in {"'", '"'}
    ):
        return None
    stripped = _strip_powershell_strings(command)
    if stripped is None:
        return None
    words = stripped.split()
    if not words or "--%" in words or _POWERSHELL_INTERPRETER.search(stripped):
        return None
    command_word = _PATH_SEPARATOR.split(words[0].casefold())[-1]
    command_word = command_word.removesuffix(".exe")
    if command_word in _POWERSHELL_EXECUTORS or command_word in LAUNCHER_WRAPPERS:
        return None
    return stripped


def _powershell_relief_head(segment: str) -> bool:
    words = segment.split()
    head = words[0].lower()
    if head in _POWERSHELL_RELIEF_SUBCOMMANDS:
        return (
            len(words) > 1 and words[1].lower() in _POWERSHELL_RELIEF_SUBCOMMANDS[head]
        )
    if _POWERSHELL_PIPELINE_VARIABLE.match(head):
        return "=" not in segment
    return head in _POWERSHELL_RELIEF_HEADS


def _powershell_mutation_word_text(command: str) -> str:
    if _POWERSHELL_RELIEF_RAW_FALLBACK.search(command):
        return command
    if re.search(r"['\"]", _POWERSHELL_QUOTED_LITERAL.sub("", command)):
        return command
    text = _POWERSHELL_QUOTED_LITERAL.sub("''", command)
    if _POWERSHELL_RELIEF_MASKED_FALLBACK.search(text):
        return command
    for segment in _POWERSHELL_SEGMENT_SPLIT.split(text):
        if segment.strip() and not _powershell_relief_head(segment):
            return command
    return text


def _shell_verb_name_deletes(verb: str) -> bool:
    return verb.replace("&", "").strip().casefold() in _SHELL_APP_DELETE_VERB_NAMES


def _shell_application_recycle_bin_delete_reason(command: str) -> str | None:
    if (
        _POWERSHELL_SHELL_APP_NAMESPACE_BIN.search(command) is not None
        and _POWERSHELL_SHELL_APP_BIN_ACTION.search(command) is not None
    ):
        return (
            "disk-hygiene flagged a Shell.Application NameSpace(10) Recycle Bin "
            "MoveHere/InvokeVerb deletion."
        )
    if any(
        _shell_verb_name_deletes(match.group("verb"))
        for match in _POWERSHELL_SHELL_APP_INVOKE_VERB_ARG.finditer(command)
    ):
        return (
            "disk-hygiene flagged a COM shell delete verb "
            "(InvokeVerb sends the item to the Recycle Bin)."
        )
    return None


def powershell_literal_paths(command: str) -> list[str]:
    found: list[str] = []
    for match in _POWERSHELL_LITERAL_PATH.finditer(command):
        value = next(group for group in match.groups() if group is not None).strip()
        if (
            value
            and not value.startswith("-")
            and not any(char in value for char in "$`\r\n")
            and ("\\" in value or "/" in value or re.match(r"[A-Za-z]:", value))
        ):
            found.append(value)
    return list(dict.fromkeys(found))


def powershell_mutation_verdict(
    *, enabled: bool, flagged: str, command: str = ""
) -> tuple[str, str]:
    if not enabled:
        return (
            "deny",
            f"{flagged} Disk-hygiene execution is disabled (audit-only mode), so "
            "deletions are blocked on every lane.",
        )
    try:
        paths = powershell_literal_paths(command)
    except Exception:  # noqa: BLE001 -- text only; the verdict stays "deny"
        paths = []
    named = (
        f" The command contains {len(paths)} path-shaped literal(s), which may not "
        "be every path it acts on: "
        + "; ".join(display_text(path) for path in paths)
        + "."
        if paths
        else ""
    )
    return (
        "deny",
        f"{flagged}{named} Only the owner runs a deletion outside the engine, and "
        "only as the explicitly approved manual handoff that touches exactly the "
        "approved paths. " + owner_run_tail(command, "PowerShell"),
    )


def _powershell_flagged_reason(command: str) -> str | None:
    if _POWERSHELL_VB_FILESYSTEM_DELETE.search(command):
        return (
            "disk-hygiene flagged Microsoft.VisualBasic.FileIO.FileSystem "
            "DeleteFile/DeleteDirectory (Recycle Bin / FileIO deletion)."
        )
    shell_app_reason = _shell_application_recycle_bin_delete_reason(command)
    if shell_app_reason is not None:
        return shell_app_reason
    match = _POWERSHELL_MUTATION_WORDS.search(_powershell_mutation_word_text(command))
    if match:
        return f'disk-hygiene flagged the mutation spelling "{match.group(0)}".'
    if _POWERSHELL_NEW_ITEM_FORCE.search(command):
        return "disk-hygiene flagged New-Item -Force (truncates an existing file)."
    if _POWERSHELL_OUTPUT_REDIRECT.search(
        command
    ) or _POWERSHELL_APPEND_REDIRECT.search(command):
        return "disk-hygiene flagged shell output redirection (may overwrite a file)."
    if _POWERSHELL_DOTNET_DELETE.search(command):
        return "disk-hygiene flagged a .NET Delete call."
    qualified = _POWERSHELL_QUALIFIED_DELETE.search(command)
    if qualified:
        return (
            "disk-hygiene flagged the module-qualified deletion spelling "
            f'"{qualified.group(0)}".'
        )
    if _POWERSHELL_ROBOCOPY_PURGE.search(command):
        return (
            "disk-hygiene flagged a robocopy mirror/purge/move invocation "
            "(mass deletion via mirroring)."
        )
    return None


def powershell_decision(
    command: str,
    *,
    enabled: bool,
    is_engine_relevant: Callable[[str, str], bool],
) -> tuple[str, str] | None:
    """Return ``(decision, reason)`` for a PowerShell command, or ``None`` to defer."""
    if is_engine_relevant(command, "PowerShell"):
        return (
            "deny",
            "disk-hygiene engine invocations must go through the Bash tool's "
            "exact guarded command shapes, not PowerShell. To READ the engine "
            "source, use non-shell file tools.",
        )
    flagged = _powershell_flagged_reason(command)
    if flagged is None:
        return None
    return powershell_mutation_verdict(
        enabled=enabled, flagged=flagged, command=command
    )
