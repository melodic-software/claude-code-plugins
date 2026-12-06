"""Shared constants, regexes, and lane metadata for Claude Code inventory."""

from __future__ import annotations

import re

MIN_PYTHON = (3, 11)

VALIDATED_AGAINST = "2.1.333"

CANARY_COMMANDS = ("help", "clear", "config", "resume", "status")

KNOWN_REGISTRAR_EXPORTS = frozenset(
    {
        "registerApprovalsPolicySkill",
        "registerBundledSkill",
        "registerBundledSkillSessionReset",
        "registerClaudeApiSkill",
        "registerClaudeCodeSkill",
        "registerContinueInProjectsSkill",
        "registerCoworkSetupSkill",
        "registerLoopSkill",
        "registerMotionSkill",
        "registerRunSkill",
        "registerRunSkillGeneratorSkill",
        "registerScheduleRemoteAgentsSkill",
        "registerShipLocalSkill",
        "registerAgentProxyEnvFn",
        "registerDesignCanvasSkill",
        "registerSlidesSkill",
        "registerWhiteboardSkill",
        "registerWorkflowAuthoringSkill",
        "registerWorktreeHookCommand",
    }
)

MIN_COMMAND_YIELD = 0.40

PLUGIN_BACKED_CANARY = ("security-review",)

BUNDLE_MARKERS = (b"// @bun @bytecode @bun-cjs", b"// @bun @bun-cjs", b"// @bun")

MIN_RUN_BYTES = 256
RUN_RE = re.compile(rb"[\t\n\r\x20-\x7e]{%d,}" % MIN_RUN_BYTES)
MODULE_RUN_RE = re.compile(rb"(?<![\t\n\r\x20-\x7e])// @bun[\t\n\r\x20-\x7e]*")
REGISTRATION_TOKEN_RE = re.compile(rb"\(\{name:(?=[\"`A-Za-z_$])")

SHORT_IDENT_LOCALITY_BYTES = 65_536

LANES = ("builtin_commands", "bundled_skills", "plugin_backed")
WORKFLOW_LANE = "bundled_workflows"

WORKFLOW_CANARY = ("deep-research",)

AGENT_LANE = "builtin_agents"
TOOL_LANE = "builtin_tools"

AGENT_CANARY = ("general-purpose", "Explore", "Plan", "statusline-setup")
TOOL_CANARY = ("Bash", "Read", "Edit", "Write", "WebFetch")

PLUGIN_LANE = "builtin_plugins"
PLUGIN_CANARY = ("cc-plugin-sec-default", "cc-plugin-agents-md")

AGENT_NAME_RE = r"[A-Za-z][A-Za-z0-9]*(?:-[A-Za-z0-9]+)*"
TOOL_NAME_RE = (
    r"[A-Z][A-Za-z0-9]*|[a-z][a-z0-9]*(?:_[a-z0-9]+)+|[a-z]+__mcp__[A-Za-z0-9_-]+"
)

SHORT_VALUE_LOCALITY_BYTES = 4_096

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

INTERNAL_NAMES = frozenset(
    {
        "mcp__",
        "workflow-launch-exec",
        "pro-trial-expired",
        "rate-limit-options",
        "stub",
    }
)

MODS_ROLLOUT_FLAG = "tengu_plugin_hooks_modules"

BUILTIN_STATE_CAVEATS = (
    "`cached` is this account's flag value as last fetched into the global config; "
    "an absent key means the in-binary default applies.",
    "A gate read through the per-process pin (`pinnedFeatureValues`, as "
    "cc-plugin-diff's `isAvailable` reads `tengu_quiet_dolphin`) is fixed when the "
    "session starts. The cache can refresh later, so a running session may use a "
    "value other than `cached`.",
    "`enabled_setting` reads user, project and local settings only (local wins, "
    "then project, then user); managed settings and `--settings` are not read. A "
    "scope in `enabled_plugins_rejected` holds a non-Boolean value, so Claude Code "
    "ignores its whole `enabledPlugins` map and it contributes no override.",
)

SKILL_STATES = ("enabled", "disabled", "not-installed")

_BINARY_LANES = (
    ("builtin_commands", "command"),
    ("bundled_skills", "skill"),
    ("bundled_workflows", "workflow"),
    (AGENT_LANE, "agent"),
    (TOOL_LANE, "tool"),
)
