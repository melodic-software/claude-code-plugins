# GENERATED from lib/media-render/media_scan.py by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
import getpass
import re
import socket
from collections import Counter
from dataclasses import dataclass, field

import redact

_LABEL = re.compile(r"<redacted:([\w.-]+)>|<email>")
GENERIC = frozenset(
    {
        "root",
        "user",
        "admin",
        "administrator",
        "runner",
        "ubuntu",
        "vscode",
        "node",
        "codespace",
        "dev",
        "test",
        "guest",
        "localhost",
    }
)


@dataclass
class ScanResult:
    findings: list = field(default_factory=list)
    fail_closed: bool = False
    rule_count: int = 0

    @property
    def ok(self):
        return not self.findings and not self.fail_closed


def _labels(text):
    return Counter(m.group(1) or "email" for m in _LABEL.finditer(text))


def _alone(word):
    return re.compile(rf"(?<![\w-]){re.escape(word)}(?![\w-])", re.I)


def _compile_extra(pattern: object) -> re.Pattern[str] | None:
    if not isinstance(pattern, str):
        return None
    try:
        return re.compile(pattern)
    except re.error:
        return None


def scan(texts, rules=None, host=None, user=None, extra=()):
    redactor = (
        redact.load_redactor(rules) if rules is not None else redact.load_redactor()
    )
    host = host if host is not None else socket.gethostname()
    try:
        user = user if user is not None else getpass.getuser()
    except (KeyError, OSError):
        user = ""
    machine = (
        [("hostname", _alone(host))] if host and host.lower() not in GENERIC else []
    )
    machine += (
        [("user-name", _alone(user))]
        if len(user) >= 3 and user.lower() not in GENERIC
        else []
    )
    result = ScanResult(
        fail_closed=redactor.fail_closed, rule_count=redactor.rule_count
    )
    for index, pattern in enumerate(extra):
        compiled = _compile_extra(pattern)
        if compiled is not None:
            machine.append(("config-pattern", compiled))
        else:
            result.findings.append(
                {"source": f"scan.extra_patterns[{index}]", "kind": "invalid-pattern"}
            )
    for source, text in texts.items():
        text = str(text)
        cleaned = redactor.redact(text)
        added = _labels(cleaned) - _labels(text)
        kinds = set(added)
        if cleaned.count("~") > text.count("~"):
            kinds.add("home-path")
        kinds |= {kind for kind, pattern in machine if pattern.search(text)}
        result.findings += [{"source": source, "kind": k} for k in sorted(kinds)]
    return result
