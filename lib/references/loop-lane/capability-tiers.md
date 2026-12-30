# Capability tiers

Model selection is expressed as **capability tiers defined by order, never by family name**.
Capability does not track family across generations (a current mid-tier model can equal a prior
top-tier one), so a tier named for a family goes wrong without anyone editing it.

The tiers are the organization's model levels.
[`levels.json`](https://github.com/melodic-software/ci-workflows/blob/main/.github/actions/run-automation-core/levels.json)
in `melodic-software/ci-workflows` names the Claude Code alias of each one, and
[its glossary](https://github.com/melodic-software/ci-workflows/blob/main/GLOSSARY.md#model-level)
says what each one trades. Read the alias there; this page says only what the lanes use a tier for.
How a lane passes an alias is in [capability-aliases-tiers.md](capability-aliases-tiers.md).

| Tier | Role |
|---|---|
| frontier | Complex-stamped items; all security-surface work, always; orchestrator where the organization chooses it |
| strong | Orchestrator by default ([`defaults.yaml`](../../../plugins/multi-agent/reference/defaults.yaml) orchestrator row); default implementer / worker for unrouted or complex work |
| balanced | Mechanical items an objective check backs (a build, a test run, a schema or exit-code check), and phases a plan routes `sonnet` as well-scoped |

No lane uses the `fast` level; [the exclusions](capability-aliases-gaps.md) give the grounds.

**Security-surface work** is work that changes authentication, authorization, the handling of
tokens or secrets, permissions, or a network boundary. It is a property of the work, judged beside
its work class, not one of the work classes. This is the one statement of its scope; other
surfaces point here.

Fixed rules: the orchestrator runs at the strong or frontier tier, in the coordinator shape where
the larger model plans and coordinates and the workers execute; workers stay strong, and a
mechanical item drops to the balanced tier only when an objective check decides whether its output is
correct; a reviewer or verifier is never on a weaker model than the implementer it checks (equal
pairings are valid); security-surface work routes to the frontier tier unconditionally.

- **Pointer:** for the coordinator shape and when delegation pays, see
  [optimizing for cost and intelligence: orchestrator strategy](https://platform.claude.com/docs/en/about-claude/models/optimizing-for-cost-and-intelligence#orchestrator-strategy-delegate-bulk-work);
  for the reviewer rule, the advisor capability rule in
  [advisor tool: model compatibility](https://platform.claude.com/docs/en/agents-and-tools/tool-use/advisor-tool#model-compatibility)
  and the warning about a checker that passes bad work in
  [re-run failures at higher effort](https://platform.claude.com/docs/en/about-claude/models/optimizing-for-cost-and-intelligence#re-run-failures-at-higher-effort).
- **Judgment:** the sources state a model-capability rule only. That a reviewer or verifier also
  runs at an effort level no lower than the implementer's is our judgment, as is reading the
  advisor pairing rule onto a reviewer subagent.
