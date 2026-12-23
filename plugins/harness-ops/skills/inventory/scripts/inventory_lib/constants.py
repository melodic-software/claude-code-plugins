"""Shared constants for the Claude Code inventory."""

from __future__ import annotations

MIN_PYTHON = (3, 11)

PLUGIN_COMPONENTS: dict[str, dict[str, str]] = {
    "skills": {"dir": "skills", "manifest": "skills", "kind": "dir-of-dirs"},
    "commands": {"dir": "commands", "manifest": "commands", "kind": "dir-of-files"},
    "agents": {"dir": "agents", "manifest": "agents", "kind": "dir-of-files"},
    "workflows": {"dir": "workflows", "manifest": "workflows", "kind": "dir-of-files"},
    "output-styles": {
        "dir": "output-styles",
        "manifest": "outputStyles",
        "kind": "dir-of-files",
    },
    "themes": {
        "dir": "themes",
        "manifest": "experimental.themes",
        "kind": "dir-of-files",
    },
    "monitors": {
        "dir": "monitors",
        "manifest": "experimental.monitors",
        "kind": "dir-of-files",
    },
    "hooks": {"dir": "hooks", "manifest": "hooks", "kind": "dir-of-files"},
    "bin": {"dir": "bin", "manifest": "", "kind": "dir-of-files"},
    "mcp-servers": {
        "dir": "",
        "manifest": "mcpServers",
        "kind": "file",
        "file": ".mcp.json",
    },
    "lsp-servers": {
        "dir": "",
        "manifest": "lspServers",
        "kind": "file",
        "file": ".lsp.json",
    },
    "settings": {"dir": "", "manifest": "", "kind": "file", "file": "settings.json"},
}

SKILL_STATES = ("enabled", "disabled", "not-installed")
