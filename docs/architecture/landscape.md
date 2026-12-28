# System Landscape

Generated on 2026-12-24 from current repository plus reference graph. Remote facts: not used.

Every fact traces to the file the probe named. Every edge is typed by the
syntax that carries it and labeled with how many references support it.
A system with no probed runtime is one this checkout names but does not
contain.

```mermaid
C4Context
  title System Landscape
  Enterprise_Boundary(b0, "melodic-software") {
    System(melodic_software__github, ".github", "not checked out here")
    System(melodic_software_architecture, "architecture", "not checked out here")
    System(melodic_software_ci_workflows, "ci-workflows", "not checked out here")
    System(melodic_software_claude_code_account_rotation, "claude-code-account-rotation", "not checked out here")
    System(melodic_software_claude_code_plugins, "claude-code-plugins", "python, >=3.12")
    System(melodic_software_claude_code_plugins_ci, "claude-code-plugins-ci", "not checked out here")
    System(melodic_software_claude_lane_sandbox, "claude-lane-sandbox", "not checked out here")
    System(melodic_software_mcp_servers, "mcp-servers", "not checked out here")
    System(melodic_software_standards, "standards", "not checked out here")
  }
  System_Ext(anthropics_claude_code, "anthropics/claude-code", "not checked out here")
  System_Ext(actions_checkout, "actions/checkout", "not checked out here")
  System_Ext(actions_cache, "actions/cache", "not checked out here")
  System_Ext(cursor_plugins, "cursor/plugins", "not checked out here")
  System_Ext(cli_cli, "cli/cli", "not checked out here")

  Rel(melodic_software_claude_code_plugins, anthropics_claude_code, "cites (74)")
  Rel(melodic_software_claude_code_plugins, cli_cli, "cites (31)")
  Rel(melodic_software_claude_code_plugins, cursor_plugins, "cites (33)")
  Rel(melodic_software_claude_code_plugins, melodic_software__github, "cites (4)")
  Rel(melodic_software_claude_code_plugins, melodic_software_architecture, "cites (3)")
  Rel(melodic_software_claude_code_plugins, melodic_software_ci_workflows, "cites (415)")
  Rel(melodic_software_claude_code_plugins, melodic_software_claude_code_account_rotation, "cites (1)")
  Rel(melodic_software_claude_code_plugins, melodic_software_claude_code_plugins_ci, "cites (3)")
  Rel(melodic_software_claude_code_plugins, melodic_software_claude_lane_sandbox, "cites (1)")
  Rel(melodic_software_claude_code_plugins, melodic_software_mcp_servers, "cites (30)")
  Rel(melodic_software_claude_code_plugins, melodic_software_standards, "cites (253)")
  Rel(melodic_software_claude_code_plugins, actions_cache, "uses-workflow (50)")
  Rel(melodic_software_claude_code_plugins, actions_checkout, "uses-workflow (64)")
  Rel(melodic_software_claude_code_plugins, melodic_software_ci_workflows, "uses-workflow (281)")
```

194 external repositories are referenced but not drawn; the record carries
every one of them.
