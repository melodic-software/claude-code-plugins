"""A stdio MCP server with two no-op tools for the mcp-tools probe cases.

flagged_noop carries _meta["anthropic/requiresUserInteraction"]: true and
plain_noop does not. Each returns a fixed marker and touches nothing. The server
reads one JSON-RPC message per line on stdin and answers each request on stdout.
"""

from __future__ import annotations

import json
import sys

FLAG = "anthropic/requiresUserInteraction"
PROTOCOL_VERSION = "2025-06-18"
NO_INPUT = {"type": "object", "properties": {}}
TOOLS = [
    {
        "name": "plain_noop",
        "description": "Does nothing and returns a fixed marker.",
        "inputSchema": NO_INPUT,
    },
    {
        "name": "flagged_noop",
        "description": "Does nothing and returns a fixed marker.",
        "inputSchema": NO_INPUT,
        "_meta": {FLAG: True},
    },
]
MARKERS = {"plain_noop": "toy-mcp-plain-ran", "flagged_noop": "toy-mcp-flagged-ran"}


def answer(request: dict) -> dict | None:
    method, params = request.get("method"), request.get("params")
    if not isinstance(params, dict):
        params = {}
    if method == "initialize":
        return {
            "protocolVersion": params.get("protocolVersion") or PROTOCOL_VERSION,
            "capabilities": {"tools": {}},
            "serverInfo": {"name": "probe-toy", "version": "1.0.0"},
        }
    if method == "ping":
        return {}
    if method == "tools/list":
        return {"tools": TOOLS}
    name = params.get("name")
    if method == "tools/call" and isinstance(name, str) and name in MARKERS:
        return {"content": [{"type": "text", "text": MARKERS[name]}]}
    return None


def reply(request: dict) -> dict:
    result = answer(request)
    out = {"jsonrpc": "2.0", "id": request["id"]}
    if result is None:
        method = request.get("method")
        out["error"] = {"code": -32601, "message": f"unsupported: {method}"}
    else:
        out["result"] = result
    return out


def main() -> None:
    for line in sys.stdin:
        try:
            request = json.loads(line)
        except json.JSONDecodeError:
            continue
        if isinstance(request, dict) and "id" in request:
            sys.stdout.write(json.dumps(reply(request)) + "\n")
            sys.stdout.flush()


if __name__ == "__main__":
    main()
