from __future__ import annotations

import functools
import importlib
import json
import re
from typing import Protocol, cast

from away_state import COMMAND_READ_LIMIT, DETAIL_LIMIT, FIELD_LIMIT

WITHHELD = "(withheld: the redaction rules did not load)"


class _Redactor(Protocol):
    fail_closed: bool

    def excerpt(self, text: str, limit: int) -> str | None: ...

    def redact(self, text: str) -> str: ...


_REDACTOR: _Redactor | None = None


def _redactor() -> _Redactor:
    global _REDACTOR
    if _REDACTOR is None:
        redact_module = importlib.import_module("redact")
        _REDACTOR = cast("_Redactor", redact_module.load_redactor())
    return _REDACTOR


def redact(text: str, limit: int = DETAIL_LIMIT) -> str:
    excerpt = _redactor().excerpt(" ".join(text.split()), limit)
    return WITHHELD if excerpt is None else excerpt


def one_line(value: object) -> str:
    """A name from outside (a file name, an agent label) as one report line: control characters
    and line separators escaped."""

    def escaped(match: re.Match[str]) -> str:
        code = ord(match.group())
        return f"\\x{code:02x}" if code < 0x100 else f"\\u{code:04x}"

    return re.sub(r"[\x00-\x1f\x7f\x85\u2028\u2029]", escaped, str(value))


def clean(value: object, limit: int = FIELD_LIMIT) -> str | None:
    return None if value is None else redact(str(value), limit)


def _redact_leaves(value: object) -> object:
    if isinstance(value, str):
        return WITHHELD if _redactor().fail_closed else _redactor().redact(value)
    if isinstance(value, dict):
        return {key: _redact_leaves(item) for key, item in value.items()}
    if isinstance(value, list):
        return [_redact_leaves(item) for item in value]
    return value


_QUOTED_PART = r"""'[^'\n]{0,200}'|"(?:[^"\\\n]|\\.){0,200}"|\\."""
_EXPANSION = (
    r"""\$\{[^}]*?(?:\$\(|`).*|\$\{(?:[^}'"\\\n]|"""
    + _QUOTED_PART
    + r"""){0,200}\}|\$\{.*"""
    r"""|\$\(.*"""
    r"""|`(?:[^`]*(?<=\\)`.*|[^`]*(?:`|$))"""
)
_SHELL_WORD = (
    r"""(?:\$\$|\\"(?:[^\\]|\\[^"])*(?:\\")?|\\'(?:[^\\]|\\[^'])*(?:\\')?"""
    r"""|\$'(?:[^'\\]|\\.)*(?:'|\\?$)|'[^']*(?:'|$)|"(?:[^"\\]|\\.)*?(?:\$[({]|`).*|"(?:[^"\\]|\\.)*(?:"|\\?$)|"""
    + _EXPANSION
    + r"""|\\\\[;&|]|\\.|[^\s'"\\;&|])+"""
)
_CUT_URL_LOGIN = re.compile(
    r"(?i)(?<![a-z0-9+.-])([a-z][a-z0-9+.-]{0,30}://)[^\s:/@]*(?::\S*)?(?!\S)"
)
_EXPANDS = re.compile(r"[^\s;&|]*?(?:\$[({]|`)")
_GAP = r"""(?:[\s=]|\\\n|(?(q)(?<=[\w-])(?P=q)(?=[\s=])|(?!)))"""
_FLAG_START = r"""\s(?P<q>['"](?=-))?"""


def _credential_flags(flags: str) -> re.Pattern[str]:
    return re.compile(rf"(?={_FLAG_START}(?:{flags})(?P<v>{_SHELL_WORD}))", re.S)


@functools.cache
def _credentials() -> tuple[tuple[re.Pattern[str], re.Pattern[str]], ...]:
    return (
        (
            re.compile(""),
            _credential_flags(
                rf"--(?i:[\w-]{{0,31}}(?:password|passwd|passphrase|token|otp|secret|key|credential)s?|proxy-user){_GAP}+"
            ),
        ),
        (
            re.compile(r"\bcurl\b"),
            _credential_flags(
                rf"-[aBfgGiIjJklLMnNOpqRsSvVZ0-9#]{{0,10}}[EUu]{_GAP}*"
                rf"|--(?:user|oauth2-bearer|(?:proxy-)?(?:pass|cert|tlspassword)){_GAP}+"
            ),
        ),
        (
            re.compile(r"\bgh\b.{0,2000}?\ssecret\b", re.S),
            _credential_flags(rf"-b{_GAP}*|--body{_GAP}+"),
        ),
        (
            re.compile(r"\baz\b.{0,2000}?\ssecret\s+set\b", re.S),
            _credential_flags(rf"--value{_GAP}+"),
        ),
        (
            re.compile(r"\baz\b.{0,2000}?\ssecret\s+set\b", re.S),
            re.compile(
                rf"(?={_FLAG_START}--secrets{_GAP}+(?P<v>{_SHELL_WORD}(?:[ \t]+(?![-&|;]){_SHELL_WORD})*))",
                re.S,
            ),
        ),
        (
            re.compile(r"\baws\b.{0,2000}?\s(?:secretsmanager|ssm)\b", re.S),
            _credential_flags(
                rf"--(?:secret-string|secret-binary|value|cli-input-json|cli-input-yaml){_GAP}+"
            ),
        ),
        (
            re.compile(r"\b(?:kubectl|oc)\b.{0,2000}?\screate\b", re.S),
            _credential_flags(rf"--from-literal{_GAP}+"),
        ),
        (
            re.compile(r"\baws\b.{0,2000}?\sconfigure\s+set\b", re.S),
            _credential_flags(rf"[\w.]{{0,40}}(?:secret|token)[\w.]{{0,40}}{_GAP}+"),
        ),
        (
            re.compile(
                r"\bsshpass\b|\b(?:docker|podman|helm|az|oc|cf)\b.{0,2000}?\slogin\b",
                re.S,
            ),
            _credential_flags(rf"-v*p{_GAP}*"),
        ),
    )


_CONTINUED = re.compile(r"(?<!\\)((?:\\\\)*)\\\n")


def join_continued(command: str) -> str:
    """The command with each continued line joined the way bash joins it: with nothing between."""
    return _CONTINUED.sub(r"\1", command)


def _tool_start(tool: re.Pattern[str], text: str, every_tool: bool) -> int | None:
    if every_tool:
        return 0
    named = tool.search(text)
    return None if named is None else named.start()


def _hide_credentials(
    command: str, limit: int = COMMAND_READ_LIMIT, every_tool: bool = False
) -> str:
    withheld = len(command) - limit
    every_tool = every_tool or withheld > 0
    command = command[:limit]
    dropped = {
        at
        for match in _CONTINUED.finditer(command)
        for at in (match.end() - 2, match.end() - 1)
    }
    kept = [at for at in range(len(command)) if at not in dropped]
    spans = sorted(
        (
            places[match.start("v")],
            len(command)
            if _EXPANDS.match(text, match.start("v"))
            else places[match.end("v") - 1] + 1,
        )
        for places in ([range(len(command)), kept] if dropped else [kept])
        for text in ["".join(command[at] for at in places)]
        for tool, flags in _credentials()
        if (start := _tool_start(tool, text, every_tool)) is not None
        for match in flags.finditer(text, start)
    )
    shown: list[str] = []
    at = 0
    for start, end in spans:
        if start >= at:
            shown += [command[at:start], "<redacted:flag-credential>"]
        at = max(at, end)
    if withheld <= 0:
        return "".join([*shown, command[at:]])
    rest = command[at:]
    end = len(rest) - rest.endswith("\n")
    rest_kept = [pos - at for pos in kept if pos >= at]
    cuts = [
        places[m.end(1) - 1] + 1
        for places in ([range(len(rest)), rest_kept] if dropped else [range(len(rest))])
        for text in ["".join(rest[pos] for pos in places)]
        for text_end in [len(text) - text.endswith("\n")]
        for m in _CUT_URL_LOGIN.finditer(text, 0, text_end)
        if m.end() == text_end
    ]
    if cuts:
        rest = rest[: min(cuts)] + "<redacted:url-credential>" + rest[end:]
    return "".join([*shown, rest, f" <withheld: {withheld} more characters>"])


def describe_tool(name: object, tool_input: object) -> str:
    tool = clean(name)
    if isinstance(tool_input, dict):
        file_path: object = tool_input.get("file_path")
        if isinstance(file_path, str):
            return f"{tool} {redact(file_path)}"
        command: object = tool_input.get("command")
        if isinstance(command, str):
            hidden = _hide_credentials(command)
            return redact(hidden.replace("\\\n", " "))
    return redact(f"{tool} {json.dumps(_redact_leaves(tool_input), sort_keys=True)}")


_TAIL_MARK = "\x1e"


def describe_tail(command: str) -> str:
    if len(command) > 2 * COMMAND_READ_LIMIT:
        command = join_continued(command)
    cut = len(command) > 2 * COMMAND_READ_LIMIT
    head = command[:COMMAND_READ_LIMIT]
    if cut:
        command = command.replace(_TAIL_MARK, " ")
        command = (
            f"{command[:COMMAND_READ_LIMIT]}{_TAIL_MARK}{command[-COMMAND_READ_LIMIT:]}"
        )
    hidden = _hide_credentials(command, len(command), every_tool=cut)
    if cut and _TAIL_MARK not in hidden:
        hidden = _hide_credentials(head, every_tool=True)
    elif cut:
        head, tail = hidden.split(_TAIL_MARK, 1)
        head = (
            head.rsplit("\n", 1)[0]
            if "\n" in head
            else re.sub(r"""(?:\s*\S*(?:['"`]|\$[({]).*)?\S*$""", "", head)
        )
        tail = (
            re.sub(r"""^(?:.*['"`)}])?""", "", tail.split("\n", 1)[1], flags=re.S)
            if "\n" in tail
            else re.sub(r"""^(?:\\.|\S)*(?:\s+(?:\\.|\S)*)?(?:.*['"`)}])?""", "", tail)
        )
        hidden = f"{head} … {tail}"
    text = _redactor().excerpt(" ".join(hidden.split()), len(hidden))
    return WITHHELD if text is None else "…" + text[-(DETAIL_LIMIT - 1) :]
