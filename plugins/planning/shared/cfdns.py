"""Cloudflare checks for the shared session's named tunnel, run by the owner by hand. Python 3 stdlib.

  python cfdns.py plan  --zone-id Z --hostname H --tunnel-id T
  python cfdns.py write --zone-id Z --hostname H --tunnel-id T --confirm H
  python cfdns.py connectors --account-id A --tunnel-id T

Both first check that H is the zone's name or under it (GET /zones/Z). `plan` lists the zone's DNS records (read only) and prints the one record the tunnel needs, a proxied
CNAME from H to <T>.cfargotunnel.com, with every record already named H: none means no clash.
`write` lists again and creates that record, only when --confirm repeats H and nothing is named H.
`connectors` lists the machines running the tunnel: Cloudflare sends each guest to the nearest one,
so more than one means guests can reach another machine's session.

The API token is read only from --api-token-file and goes only into the Authorization header: never on
a command line, in output or in an error (an API message quoting it prints it as [token]). Each command
prints one JSON line on stdout. Exit codes: 0 done; 1 refused (bad arguments, no token, an API
error); 4 a clash: a record already named H, or more than one connector.

Endpoints, bodies and the permissions each accepts, as of 2026-10-28:
https://developers.cloudflare.com/api/resources/zones/methods/get/ (DNS Read or Write among others),
https://developers.cloudflare.com/api/resources/dns/subresources/records/methods/list/ (DNS Read or Write),
https://developers.cloudflare.com/api/resources/dns/subresources/records/methods/create/ (DNS Write),
https://developers.cloudflare.com/api/resources/zero_trust/subresources/tunnels/subresources/cloudflared/subresources/connections/methods/get/
("Cloudflare One Connector: cloudflared" or the older "Cloudflare Tunnel", Read or Write); the record's shape is step 3 of
https://developers.cloudflare.com/cloudflare-one/networks/connectors/cloudflare-tunnel/get-started/create-remote-tunnel-api/.
Recheck when one of those pages changes a path, a field or the permissions it accepts.
"""

from __future__ import annotations

import argparse
import base64
import binascii
import json
import os
import re
import sys
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

if str(HERE := Path(__file__).resolve().parent) not in sys.path:
    sys.path.insert(0, str(HERE))

import tunnel

API = "https://api.cloudflare.com/client/v4"
ID = re.compile(r"[0-9a-f]{32}")
UUID = re.compile(r"[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}")
PER_PAGE = 100
MAX_PAGES = 100
RECORD_FIELDS = ("id", "type", "name", "content", "proxied")
TUNNEL_ID = "--tunnel-id must be the tunnel's id, a UUID"


class RefusedError(Exception):
    def __init__(self, code, message):
        super().__init__(message)
        self.code = code


Refused = RefusedError


def run_token_ids(token_file: str) -> tuple[str, str]:
    # TunnelToken: https://github.com/cloudflare/cloudflared/blob/2026.9.3/connection/connection.go
    try:
        doc = json.loads(
            base64.b64decode(
                Path(token_file).read_text(encoding="utf-8").strip(), validate=True
            )
        )
    except (OSError, ValueError, binascii.Error):
        doc = None
    match doc:
        case {"a": str(account), "t": str(tunnel_id)} if ID.fullmatch(
            account
        ) and UUID.fullmatch(tunnel_id):
            return account, tunnel_id
        case _:
            raise Refused(
                1,
                f"the tunnel token file {token_file} does not hold a run token naming its account and tunnel",
            )


def api_token(path):
    if not path:
        raise Refused(1, "no API token: pass --api-token-file, a file holding it")
    try:
        token = Path(path).read_text(encoding="utf-8").strip()
    except OSError as exc:
        raise Refused(
            1, f"the API token file {path} cannot be read: {exc.strerror}"
        ) from None
    if not token or any(c.isspace() for c in token):
        raise Refused(1, f"the API token file {path} holds no token")
    return token


def api_base():
    base = os.environ.get("SHARED_CF_API")
    if not base:
        return API
    u = urllib.parse.urlsplit(base)
    if u.scheme == "https" or (
        u.scheme == "http" and u.hostname in ("127.0.0.1", "localhost", "::1")
    ):
        return base
    raise Refused(
        1, f"SHARED_CF_API must be an https or loopback http URL, got {base!r}"
    )


def request(token, method, path, query=None, body=None):
    url = api_base() + path + ("?" + urllib.parse.urlencode(query) if query else "")
    data = json.dumps(body).encode("utf-8") if body is not None else None
    req = urllib.request.Request(  # noqa: S310  # false-positive: api_base() allows only https and loopback http
        url,
        data=data,
        method=method,
        headers={
            "Authorization": f"Bearer {token}",
            "Content-Type": "application/json",
        },
    )

    def refused(message):
        return Refused(1, f"{method} {path}: {message}".replace(token, "[token]"))

    try:
        with urllib.request.urlopen(req, timeout=30) as resp:  # noqa: S310  # false-positive: api_base() allows only https and loopback http
            doc = json.loads(resp.read())
    except urllib.error.HTTPError as exc:
        try:
            with exc:
                doc = json.loads(exc.read())
        except ValueError:
            doc = {}
        raise refused(f"HTTP {exc.code} {errors(doc)}") from None
    except (OSError, ValueError) as exc:
        raise refused(exc) from None
    if not doc.get("success"):
        raise refused(errors(doc))
    return doc.get("result"), doc.get("result_info") or {}


def errors(doc):
    msgs = [
        f"{e.get('code', '')} {e.get('message', '')}".strip()
        for e in doc.get("errors") or []
        if isinstance(e, dict)
    ]
    return "; ".join(msgs) or "no error message"


def zone_records(token, zone):
    out = []
    for page in range(1, MAX_PAGES + 1):
        result, info = request(
            token,
            "GET",
            f"/zones/{zone}/dns_records",
            {"page": page, "per_page": PER_PAGE},
        )
        out += result or []
        if page >= int(info.get("total_pages") or 1):
            return out
    raise Refused(
        1,
        f"the zone has more than {PER_PAGE * MAX_PAGES} records; this tool lists no more",
    )


def planned(hostname, tunnel_id):
    return {
        "type": "CNAME",
        "name": hostname,
        "content": f"{tunnel_id}.cfargotunnel.com",
        "proxied": True,
    }


def same(record, want):
    return (
        all(
            str(record.get(k)).lower() == str(want[k]).lower()
            for k in ("type", "name", "content")
        )
        and record.get("proxied") is True
    )


def in_zone(token, zone, hostname):
    name = str(
        (request(token, "GET", f"/zones/{zone}")[0] or {}).get("name", "")
    ).lower()
    if not name or not (hostname == name or hostname.endswith("." + name)):
        raise Refused(1, f"{hostname} is not in the zone {name or zone}")


def plan(token, zone, hostname, tunnel_id):
    in_zone(token, zone, hostname)
    want = planned(hostname, tunnel_id)
    records = zone_records(token, zone)
    named = [
        {k: r.get(k) for k in RECORD_FIELDS}
        for r in records
        if str(r.get("name", "")).lower() == hostname
    ]
    done = len(named) == 1 and same(named[0], want)
    out = {
        "ok": True,
        "zoneRecords": len(records),
        "planned": want,
        "named": named,
        "inPlace": done,
        "clash": bool(named) and not done,
    }
    return out, 4 if out["clash"] else 0


def matching(pattern, value, message):
    if not pattern.fullmatch(value or ""):
        raise Refused(1, message)


def checked(a):
    matching(
        ID,
        a.zone_id,
        "--zone-id must be the zone's 32-character id (the zone's Overview page shows it)",
    )
    problem = tunnel.hostname_problem(a.hostname)
    if problem:
        raise Refused(1, problem)
    matching(UUID, a.tunnel_id, TUNNEL_ID)


def cmd_plan(a):
    checked(a)
    return plan(api_token(a.api_token_file), a.zone_id, a.hostname, a.tunnel_id)


def cmd_write(a):
    checked(a)
    if a.confirm != a.hostname:
        raise Refused(
            1,
            f"--confirm must repeat the hostname ({a.hostname}): the record is written only on that yes",
        )
    token = api_token(a.api_token_file)
    out, code = plan(token, a.zone_id, a.hostname, a.tunnel_id)
    if code or out["inPlace"]:
        return {**out, "written": False}, code
    result, _ = request(
        token, "POST", f"/zones/{a.zone_id}/dns_records", body=out["planned"]
    )
    return {
        **out,
        "written": True,
        "record": {k: (result or {}).get(k) for k in RECORD_FIELDS},
    }, 0


def cmd_connectors(a):
    matching(ID, a.account_id, "--account-id must be the account's 32-character id")
    matching(UUID, a.tunnel_id, TUNNEL_ID)
    result, _ = request(
        api_token(a.api_token_file),
        "GET",
        f"/accounts/{a.account_id}/cfd_tunnel/{a.tunnel_id}/connections",
    )
    connectors = [
        {
            "id": c.get("id"),
            "version": c.get("version"),
            "runAt": c.get("run_at"),
            "originIps": sorted(
                {x.get("origin_ip") for x in c.get("conns") or [] if x.get("origin_ip")}
            ),
        }
        for c in result or []
    ]
    many = len(connectors) > 1
    return {
        "ok": True,
        "connectors": connectors,
        "count": len(connectors),
        "clash": many,
    }, 4 if many else 0


def main(argv=None):
    p = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    sub = p.add_subparsers(dest="cmd", required=True)
    for name, fn in (
        ("plan", cmd_plan),
        ("write", cmd_write),
        ("connectors", cmd_connectors),
    ):
        s = sub.add_parser(name)
        s.add_argument("--api-token-file", help="a file holding the API token")
        s.add_argument("--tunnel-id", required=True)
        if name == "connectors":
            s.add_argument("--account-id", required=True)
        else:
            s.add_argument("--zone-id", required=True)
            s.add_argument("--hostname", required=True, type=str.lower)
        if name == "write":
            s.add_argument(
                "--confirm",
                required=True,
                type=str.lower,
                help="the hostname again: the owner's yes to the planned record",
            )
        s.set_defaults(fn=fn)
    a = p.parse_args(argv)
    try:
        out, code = a.fn(a)
    except Refused as exc:
        print(str(exc), file=sys.stderr)
        return exc.code
    print(json.dumps(out), flush=True)
    return code


if __name__ == "__main__":
    sys.exit(main())
