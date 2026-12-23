# System Landscape

Generated on 2026-12-23 from current repository plus reference graph. Remote facts: not used.

Every fact traces to the file the probe named. Every edge is typed by the
syntax that carries it and labeled with how many references support it.
A system with no probed runtime is one this checkout names but does not
contain.

```mermaid
C4Context
  title System Landscape
  Enterprise_Boundary(b0, "melodic-software") {
    System(melodic_software__github, ".github", "not checked out here")
    System(melodic_software_agent_prompts, "agent-prompts", "not checked out here")
    System(melodic_software_architecture, "architecture", "not checked out here")
    System(melodic_software_automation_core, "automation-core", "not checked out here")
    System(melodic_software_azure_iac, "azure-iac", "not checked out here")
    System(melodic_software_ci_runner, "ci-runner", "not checked out here")
    System(melodic_software_ci_workflows, "ci-workflows", "not checked out here")
    System(melodic_software_claude_code_account_rotation, "claude-code-account-rotation", "not checked out here")
    System(melodic_software_claude_code_plugins, "claude-code-plugins", "python, >=3.12")
    System(melodic_software_claude_code_plugins_ci, "claude-code-plugins-ci", "not checked out here")
    System(melodic_software_claude_lane_sandbox, "claude-lane-sandbox", "not checked out here")
    System(melodic_software_control_hub, "control-hub", "not checked out here")
    System(melodic_software_dotfiles, "dotfiles", "not checked out here")
    System(melodic_software_github_iac, "github-iac", "not checked out here")
    System(melodic_software_knowledge_corpus, "knowledge-corpus", "not checked out here")
    System(melodic_software_medley, "medley", "not checked out here")
    System(melodic_software_miro_mcp, "miro-mcp", "not checked out here")
    System(melodic_software_pr_pipeline_sandbox, "pr-pipeline-sandbox", "not checked out here")
    System(melodic_software_provisioning, "provisioning", "not checked out here")
    System(melodic_software_standards, "standards", "not checked out here")
  }
  System_Ext(addyosmani_agent_skills, "addyosmani/agent-skills", "not checked out here")
  System_Ext(cursor_plugins, "cursor/plugins", "not checked out here")
  System_Ext(mattpocock_skills, "mattpocock/skills", "not checked out here")
  System_Ext(anthropics_claude_code, "anthropics/claude-code", "not checked out here")
  System_Ext(actions_checkout, "actions/checkout", "not checked out here")

  Rel(melodic_software_claude_code_plugins, addyosmani_agent_skills, "cites (261)")
  Rel(melodic_software_claude_code_plugins, anthropics_claude_code, "cites (132)")
  Rel(melodic_software_claude_code_plugins, cursor_plugins, "cites (241)")
  Rel(melodic_software_claude_code_plugins, mattpocock_skills, "cites (180)")
  Rel(melodic_software_claude_code_plugins, melodic_software__github, "cites (4)")
  Rel(melodic_software_claude_code_plugins, melodic_software_agent_prompts, "cites (1)")
  Rel(melodic_software_claude_code_plugins, melodic_software_architecture, "cites (7)")
  Rel(melodic_software_claude_code_plugins, melodic_software_automation_core, "cites (1)")
  Rel(melodic_software_claude_code_plugins, melodic_software_azure_iac, "cites (2)")
  Rel(melodic_software_claude_code_plugins, melodic_software_ci_runner, "cites (2)")
  Rel(melodic_software_claude_code_plugins, melodic_software_ci_workflows, "cites (452)")
  Rel(melodic_software_claude_code_plugins, melodic_software_claude_code_account_rotation, "cites (2)")
  Rel(melodic_software_claude_code_plugins, melodic_software_claude_code_plugins_ci, "cites (3)")
  Rel(melodic_software_claude_code_plugins, melodic_software_claude_lane_sandbox, "cites (1)")
  Rel(melodic_software_claude_code_plugins, melodic_software_control_hub, "cites (1)")
  Rel(melodic_software_claude_code_plugins, melodic_software_dotfiles, "cites (14)")
  Rel(melodic_software_claude_code_plugins, melodic_software_github_iac, "cites (13)")
  Rel(melodic_software_claude_code_plugins, melodic_software_knowledge_corpus, "cites (7)")
  Rel(melodic_software_claude_code_plugins, melodic_software_medley, "cites (2)")
  Rel(melodic_software_claude_code_plugins, melodic_software_miro_mcp, "cites (5)")
  Rel(melodic_software_claude_code_plugins, melodic_software_pr_pipeline_sandbox, "cites (1)")
  Rel(melodic_software_claude_code_plugins, melodic_software_provisioning, "cites (8)")
  Rel(melodic_software_claude_code_plugins, melodic_software_standards, "cites (184)")
  Rel(melodic_software_claude_code_plugins, actions_checkout, "uses-workflow (71)")
  Rel(melodic_software_claude_code_plugins, melodic_software_ci_workflows, "uses-workflow (271)")
```

219 external repositories are referenced but not drawn; the record carries
every one of them.

## Annotations

Everything above is extracted. Everything here is annotation: the extractor reports
that a repository is referenced and how, never what it is for. Edit this file
freely; the renderer appends it and never overwrites it.

| System | What it is for |
|---|---|
| `claude-code-plugins` | This repository. The plugin marketplace and its skills. |
| `ci-workflows` | The reusable workflows and composite actions every lane here calls. |
| `standards` | The engineering conventions this repository restates and defers to. |
| `github-iac` | GitHub organization and repository configuration as code. |
| `provisioning` | Machine provisioning. |
| `dotfiles` | Developer environment setup. |
| `knowledge-corpus` | Source material the writing and research skills draw on. |
| `anthropics/claude-code` | The CLI these plugins target. External, read-only. |
| `actions/checkout` | The GitHub Action every workflow here starts with. External, read-only. |

The `cites` counts dwarf every other edge type because this repository is mostly
prose about tooling. A high `cites` count means the two repositories talk about
each other, not that one runs on the other. `uses-workflow` is the edge that
carries a real runtime dependency.
