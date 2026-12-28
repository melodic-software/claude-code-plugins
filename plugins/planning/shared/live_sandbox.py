from __future__ import annotations

import argparse
import json
import re
import sys
from collections.abc import Callable
from dataclasses import dataclass
from pathlib import Path

import detached

RECORD = ".shared-live-sandbox.json"
MAX_LIVE_URL = 300
_LABEL = r"[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?"
HOSTNAME = re.compile(rf"(?=.{{4,253}}\Z)(?:{_LABEL}\.)+[a-z][a-z0-9-]{{0,61}}[a-z0-9]")
LIVE_HTTPS_ORIGIN = re.compile(
    r"https://(?!api\.trycloudflare\.com\Z)" + HOSTNAME.pattern
)
QUICK_URL = re.compile(rf"https://(?!api\.){_LABEL}\.trycloudflare\.com")

_MULTI_LABEL_SUFFIXES = frozenset(
    [
        "ac.uk",
        "co.uk",
        "gov.uk",
        "ltd.uk",
        "me.uk",
        "net.uk",
        "org.uk",
        "plc.uk",
        "sch.uk",
        "asn.au",
        "com.au",
        "edu.au",
        "gov.au",
        "id.au",
        "net.au",
        "org.au",
        "ac.jp",
        "co.jp",
        "go.jp",
        "ne.jp",
        "or.jp",
        "co.nz",
        "net.nz",
        "org.nz",
        "com.br",
        "net.br",
        "org.br",
        "co.in",
        "net.in",
        "org.in",
        "com.sg",
        "co.kr",
        "com.mx",
        "co.za",
        "com.tw",
        "com.hk",
        "com.cn",
        "net.cn",
        "org.cn",
        "com.ar",
        "com.tr",
        "co.id",
        "co.il",
        "co.th",
        "github.io",
        "pages.dev",
        "workers.dev",
        "trycloudflare.com",
        "appspot.com",
        "herokuapp.com",
        "vercel.app",
        "netlify.app",
        "fly.dev",
        "onrender.com",
        "azurewebsites.net",
        "cloudfront.net",
        "gitlab.io",
        "web.app",
        "firebaseapp.com",
    ]
)


@dataclass(frozen=True)
class LiveSandbox:
    hostname: str
    token_file: str
    api_file: str = ""

    def identity_problem(
        self, interview_token: str, decode: Callable[[str], tuple[str, str]]
    ) -> str | None:
        if interview_token and decode(interview_token) == decode(self.token_file):
            return "The live sandbox needs a separate named tunnel from the interview."
        return None


def hostname_problem(hostname: str) -> str | None:
    if not HOSTNAME.fullmatch(hostname or ""):
        return f"the tunnel hostname must be a DNS name such as interview.example.com, got {hostname!r}"
    if hostname == "trycloudflare.com" or hostname.endswith(".trycloudflare.com"):
        return "a trycloudflare.com address is a quick tunnel's: leave the tunnel hostname empty for one"
    return None


def is_quick_live_url(url: object) -> bool:
    return isinstance(url, str) and QUICK_URL.fullmatch(url) is not None


def is_valid_live_origin(url: object) -> bool:
    return (
        isinstance(url, str)
        and len(url) <= MAX_LIVE_URL
        and LIVE_HTTPS_ORIGIN.fullmatch(url) is not None
    )


def is_allowed_live_url(url: object, sandbox_hostname: str = "") -> bool:
    return is_quick_live_url(url) or (
        url == f"https://{sandbox_hostname}"
        and is_valid_live_origin(url)
        and hostname_problem(sandbox_hostname) is None
    )


def normalize_host(hostname: str) -> str:
    return hostname.lower().removesuffix(".")


def _site(hostname: str) -> str:
    labels = hostname.split(".")
    suffix = ".".join(labels[-2:])
    return ".".join(labels[-3:]) if suffix in _MULTI_LABEL_SUFFIXES else suffix


def site_isolation_problem(
    sandbox_hostname: str, interview_hostname: str
) -> str | None:
    a, b = normalize_host(sandbox_hostname), normalize_host(interview_hostname)
    if problem := hostname_problem(a) or hostname_problem(b):
        return problem
    if a == b or a.endswith("." + b) or b.endswith("." + a) or _site(a) == _site(b):
        return "The live sandbox must be on a separate site from the interview."
    return None


def read_sandbox_config(data_dir: Path) -> LiveSandbox | None:
    try:
        doc = json.loads((Path(data_dir) / RECORD).read_text(encoding="utf-8"))
    except FileNotFoundError:
        return None
    match doc:
        case {"hostname": str(host), "tokenFile": str(token)} if isinstance(
            api := doc.get("apiTokenFile", ""), str
        ):
            return LiveSandbox(host, token, api)
        case _:
            raise ValueError("Invalid live sandbox configuration.")


def write_sandbox_config(data_dir: Path, sandbox: LiveSandbox | None) -> None:
    path = Path(data_dir) / RECORD
    if sandbox is None:
        path.unlink(missing_ok=True)
        return
    doc = {
        "hostname": sandbox.hostname,
        "tokenFile": sandbox.token_file,
        "apiTokenFile": sandbox.api_file,
    }
    detached.write_private(path, json.dumps(doc, indent=2) + "\n")


def _option(value: str | None) -> str:
    return "" if not value or value.startswith("${user_config.") else value


def token_path(path: str) -> str:
    return str(Path(path).expanduser()) if path.startswith("~") else path


@dataclass(frozen=True)
class NamedTunnel:
    hostname: str
    token_file: str
    api_file: str = ""


def _interview_tunnels(d: Path) -> set[NamedTunnel]:
    import tunnel

    tunnels: set[NamedTunnel] = set()
    for rec in (tunnel.read(d), tunnel.retired(d)):
        if not rec:
            continue
        hostname, token = tunnel.config(rec)
        if hostname:
            tunnels.add(NamedTunnel(hostname, token))
        if not is_quick_live_url(rec["url"]):
            tunnels.add(NamedTunnel(tunnel.host(rec["url"]), token))
    return tunnels


def sandbox_token_problem(sandbox: LiveSandbox) -> str | None:
    import cfdns
    import tunnel

    problem = tunnel.token_file_problem(
        sandbox.token_file, "live sandbox token file", "live_sandbox_token_file"
    )
    if not problem and sandbox.api_file:
        problem = tunnel.token_file_problem(
            sandbox.api_file,
            "live sandbox API token file",
            "live_sandbox_api_token_file",
        )
    if problem:
        return problem
    try:
        cfdns.run_token_ids(sandbox.token_file)
        if sandbox.api_file:
            cfdns.api_token(sandbox.api_file)
    except cfdns.Refused as exc:
        return f"Invalid live sandbox credentials: {exc}"
    except UnicodeError:
        return "The live sandbox API token file must contain a UTF-8 token."
    return None


def sandbox_isolation_problem(
    sandbox: LiveSandbox,
    d: Path,
    *,
    requested: NamedTunnel | None = None,
    interview_hosts: tuple[str, ...] = (),
    warn_unverified: bool = False,
) -> str | None:
    import cfdns
    import tunnel

    if problem := hostname_problem(sandbox.hostname):
        return problem
    tunnels = _interview_tunnels(d)
    recorded_tokens = {nt.token_file for nt in tunnels}
    if requested and requested.hostname:
        tunnels.add(requested)
    hosts = {nt.hostname for nt in tunnels}
    hosts.update(
        h for h in interview_hosts if h and not is_quick_live_url(f"https://{h}")
    )
    for host in hosts:
        if problem := site_isolation_problem(sandbox.hostname, host):
            return problem
    for token in {nt.token_file for nt in tunnels}:
        problem = tunnel.token_file_problem(token)
        if not problem:
            try:
                if match := sandbox.identity_problem(token, cfdns.run_token_ids):
                    return match
            except cfdns.Refused:
                problem = "Cannot verify that the live sandbox and interview use separate named tunnels."
        if problem:
            if not warn_unverified or token not in recorded_tokens:
                return problem
            print(
                f"warning: Check the recorded interview token before approving the live sandbox. {problem}",
                file=sys.stderr,
            )
    return None


def configure_sandbox(
    d: Path, a: argparse.Namespace, interview: NamedTunnel | None
) -> str | None:
    saved = a.live_sandbox_hostname is None
    if saved:
        try:
            sandbox = read_sandbox_config(d)
        except (OSError, ValueError):
            print(
                "warning: Cannot read the saved live sandbox settings. Fix or clear them before approving a prototype.",
                file=sys.stderr,
            )
            return None
    else:
        host = _option(a.live_sandbox_hostname).strip()
        sandbox = (
            LiveSandbox(
                normalize_host(host),
                token_path(_option(a.live_sandbox_token_file)),
                token_path(_option(a.live_sandbox_api_token_file)),
            )
            if host
            else None
        )
    if sandbox:
        problem = sandbox_token_problem(sandbox)
        if problem and saved:
            print(
                f"warning: {problem}. Fix or clear the saved live sandbox before approving a prototype.",
                file=sys.stderr,
            )
            return None
        problem = problem or sandbox_isolation_problem(
            sandbox, d, requested=interview, warn_unverified=True
        )
        if problem:
            return problem
    if not saved:
        write_sandbox_config(d, sandbox)
    return None
