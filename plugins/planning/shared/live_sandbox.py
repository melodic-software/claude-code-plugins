from __future__ import annotations

import argparse
import json
import re
import sys
from dataclasses import dataclass
from pathlib import Path

import cfdns
import detached
import tunnel
from tunnel import NamedTunnel as LiveSandbox
from tunnel import hostname_problem, token_path

RECORD = ".shared-live-sandbox.json"
MAX_LIVE_URL = 300
LIVE_HTTPS_ORIGIN = re.compile(
    r"https://(?!api\.trycloudflare\.com\Z)" + tunnel.HOSTNAME.pattern
)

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


def is_quick_live_url(url: object) -> bool:
    return isinstance(url, str) and tunnel.URL.fullmatch(url) is not None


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


def _interview_tunnels(d: Path) -> set[tunnel.NamedTunnel]:
    tunnels: set[tunnel.NamedTunnel] = set()
    for rec in (tunnel.read(d), tunnel.retired(d)):
        if not rec:
            continue
        hostname, token = tunnel.config(rec)
        if hostname:
            tunnels.add(tunnel.NamedTunnel(hostname, token))
        if not is_quick_live_url(rec["url"]):
            tunnels.add(tunnel.NamedTunnel(tunnel.host(rec["url"]), token))
    return tunnels


@dataclass(frozen=True)
class SandboxCheck:
    conflict: str | None = None
    token_problem: str | None = None


def _api_token_problem(path: str) -> str | None:
    if not path:
        return None
    if problem := tunnel.token_file_problem(
        path, "live sandbox API token file", "live_sandbox_api_token_file"
    ):
        return problem
    try:
        cfdns.api_token(path)
    except cfdns.Refused as exc:
        return f"Invalid live sandbox credentials: {exc}"
    except UnicodeError:
        return "The live sandbox API token file must contain a UTF-8 token."
    return None


def _check_tokens(
    sandbox: LiveSandbox, recorded: set[str], interview_token: str
) -> SandboxCheck:
    if problem := tunnel.token_file_problem(
        sandbox.token_file, "live sandbox token file", "live_sandbox_token_file"
    ):
        return SandboxCheck(token_problem=problem)
    try:
        sandbox_ids = cfdns.run_token_ids(sandbox.token_file)
    except cfdns.Refused as exc:
        return SandboxCheck(token_problem=f"Invalid live sandbox credentials: {exc}")

    unverified = None
    tokens = recorded.copy()
    if interview_token:
        tokens.add(interview_token)
    for token in tokens:
        problem = tunnel.token_file_problem(token)
        if not problem:
            try:
                if cfdns.run_token_ids(token) == sandbox_ids:
                    return SandboxCheck(
                        conflict="The live sandbox needs a separate named tunnel from the interview."
                    )
            except cfdns.Refused:
                problem = "Cannot verify that the live sandbox and interview use separate named tunnels."
        if problem:
            if token not in recorded:
                return SandboxCheck(conflict=problem)
            unverified = f"Check the recorded interview token. {problem}"
    return SandboxCheck(
        token_problem=unverified or _api_token_problem(sandbox.api_file)
    )


def check_sandbox(
    sandbox: LiveSandbox,
    d: Path,
    *,
    interview_hosts: tuple[str, ...],
    interview_token: str = "",
) -> SandboxCheck:
    if problem := hostname_problem(sandbox.hostname):
        return SandboxCheck(conflict=problem)
    tunnels = _interview_tunnels(d)
    hosts = {nt.hostname for nt in tunnels}
    hosts.update(
        h for h in interview_hosts if h and not is_quick_live_url(f"https://{h}")
    )
    for host in hosts:
        if problem := site_isolation_problem(sandbox.hostname, host):
            return SandboxCheck(conflict=problem)
    return _check_tokens(sandbox, {nt.token_file for nt in tunnels}, interview_token)


def configure_sandbox(
    d: Path,
    a: argparse.Namespace,
    *,
    interview_hosts: tuple[str, ...],
    interview_token: str,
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
        check = check_sandbox(
            sandbox, d, interview_hosts=interview_hosts, interview_token=interview_token
        )
        if check.conflict:
            return check.conflict
        if check.token_problem:
            print(
                f"warning: Fix the live sandbox settings before approving a prototype. {check.token_problem}",
                file=sys.stderr,
            )
    if not saved:
        write_sandbox_config(d, sandbox)
    return None
