# Isolation ladder

Normative leaf of the [guardrail contract](../guardrails.md): the tool-agnostic isolation
ladder the matrix's min-isolation column keys on. Levels are contract vocabulary. Substrate
instances are org-supplied through the security binding per the guided-setup pattern. This
document names substrate classes as marked examples only, never an instance list.

## Levels

- **`L0`: worktree + VCS permissions only.** No OS boundary: the working tree and
  version-control permissions are the only containment. Attended interactive use only.
- **`L1`: per-command OS sandbox.** The sandbox wraps shell-command execution only; file
  tools, hooks, and protocol-connected tool surfaces still execute on the host. An attended
  ergonomics tier, not an autonomy tier. Which level a harness's own sandbox reaches is read live:
  see the guardrail slice's
  [sandbox rating record](../../skills/setup/context/guardrail-slice.md), "Harness records for the vendor-neutral leaves".
- **`L2`: whole-process OS-enforced boundary with default-deny egress, credential
  protection, contained workspace host-writes, and policy nothing the run can install may
  widen.** The minimum for any unattended run, except on the
  [CI-lane surface](#ci-lanes-on-provider-hosted-runners) and on a local path a dated
  [owner exemption](#local-lanes) covers while it holds.
  Free-path substrate classes (marked examples, not an instance list): a whole-process
  OS-sandbox wrap; a container with a default-deny egress firewall.

  The levels above describe the process boundary; the workspace mount is a deliberate hole
  through it, which is why containment of writes that reach the host is named here rather than
  assumed. A boundary can deny egress and hide every credential while still accepting writes the
  host later executes. A version-control config file can define commands, and one of them runs
  on a status call that looks read-only. Scope is deliberately write containment: read
  exposure is not covered at this level, and a copy-on-read workspace leaves reads fully open.

  The widening clause names a direction, because that is what generalizes. An additive policy
  layer, one whose installed components carry rules of their own, in the sense of extension
  permissions, admission control, or any engine that composes its rules from parts, meets `L2`
  only where a component's rules can subtract reachability and never add it. A surface where an
  installed component can add an allow rule the base policy denies is not `L2` however strict that
  base policy reads, because the install itself adds the exception: a component
  installed while the environment is being created can carry egress past a global default-deny.
  Until governance is configured so component rules can only narrow, the surface is not
  `L2`-capable.
- **`L3`: kernel-separated ephemeral environment.** Substrate classes (marked examples): a
  VM or microVM; a hosted ephemeral executor surface. Required where policy demands kernel
  separation. Two demands do: untrusted-provenance (`C5`) work, per the matrix's min-isolation
  column; and unattended GUI actuation, per the [routine catalog](../routines.md)'s access mapping
  rule. Synthetic input actuation drives the host's own input surface, which no process boundary
  contains. The second reaches classes that derive no work class at all, so it cannot be expressed
  through the min-isolation column.

  A boundary contains only what runs inside it. A protocol-connected tool surface the substrate
  brokers from the host, rather than one the contained process launches itself, keeps executing
  on the host at `L2` and `L3` alike.

## Axes

Two axes place a run on the ladder: **attendance** (whether a human is watching and able to
intervene) and **input provenance** (who can write to what the agent reads). Attendance
decides whether the `L2` unattended floor applies; input provenance decides whether the `L3`
kernel-separation bar applies.

## Rejected axis: trigger source

A trigger-source axis (externally signaled versus agent-internal) is recorded as rejected and
falsified: untrusted content reaches agent-internal runs through repository files,
dependencies, and fetched web content, not only through external signals, so a trusted
trigger source cannot lower the required isolation level.

## Unattended floor

`L2` is the uniform floor for any unattended run, regardless of work class, on every surface
except the [CI-lane surface](#ci-lanes-on-provider-hosted-runners) and a local path a dated
[owner exemption](#local-lanes) covers while it holds; the matrix's
min-isolation column sets per-class floors at or above it. Per-command sandboxing (`L1`) is
not sufficient for unattended runs. It is an attended ergonomics tier, and treating it as an
autonomy tier is non-conforming.

## CI lanes on provider-hosted runners

A CI lane on a runner the CI provider hosts may run unattended without default-deny egress while
all five of these conditions hold:

1. **Trusted actors only.** Only text from the operator and trusted bots reaches the lane prompt,
   checked per item against one centrally managed trusted-actor list.
2. **Same-repository change requests only.** No lane acts on a change request from a fork.
3. **Short-lived, scoped credentials.** Each job gets its own token, valid for at most one hour and
   scoped to what that job needs. The job revokes it at the end where it can; the one-hour expiry is
   the bound. No long-lived write token reaches a model step, and no model step can write the
   required status check or change a workflow.
4. **A kill switch.** One org-level switch stops every lane without a code change; a switch the
   lane cannot read counts as off.
5. **Fresh runner per job.** No state carries from one job to the next.

**Accepted risks and reconsideration trigger.** Filtering text by its author does not cover web
pages, CI logs, or untrusted text quoted by a trusted bot; lanes accept that risk and treat such
text as data. A steered lane can still send out whatever it can read because provider-hosted
runners do not enforce default-deny outbound egress. Reconsider the CI provider's native Layer 7
egress firewall for hosted runners at general availability, since it removes the reason for this
exception.

A lane that fails any one condition is held to `L2`. A self-operated runner, a local lane and
every other surface keep `L2`, except a local path a dated [owner exemption](#local-lanes) covers
while it holds, and `C5` work keeps `L3` on every surface.

## Local lanes

A lane on a local machine runs unattended, so the `L2` floor applies to it. No standing exemption
like the [CI-lane one](#ci-lanes-on-provider-hosted-runners) exists for local lanes. A local lane
that runs unattended below `L2` is non-conforming until its substrate reaches `L2` or an owner
exemption covers it.

An owner exemption is recorded where the adopting repository's lane convention lives, and names
the paths it covers, the date the owner granted it, the condition that ends it, and what stays
required while it holds. When it ends, the `L2` floor applies to those paths again. This
marketplace's exemption, granted by the owner on 2026-11-18, covers four local paths and ends when
the repository has no open issues and no open pull requests; the loop-lane convention's
"Permission modes" section (`lib/references/loop-lane/consumers-permissions.md`) names the paths and what stays
required.

A second marketplace exemption, granted by the owner on 2026-12-10, covers the session-flow
hop-chain harness's live runs. Each live hop is a headless agent-CLI print-mode launch under the
per-command OS sandbox, so the harness reaches `L1` and not `L2`:

- **Paths:** the live hops of `plugins/session-flow/scripts/harness/hop_chain.py`, the runs that
  launch the agent CLI. `--dry-run` and `--budget` launch nothing and need no exemption.
- **Scope:** operator-started test runs of a plugin under test against the harness's own
  throwaway fixture repository. No lane, schedule or queue dispatches it, and it acts on no
  issue, pull request or other repository content.
- **Risk boundary:** every shell command runs in the OS sandbox with no network host allowed and
  no unsandboxed retry, and a hop refuses to start where the sandbox should exist but does not.
  The sandbox and the file tools may not write the plugin under test or read stored credentials.
  The hop runs `--permission-mode auto` with a fixed tool list, project setting sources only and
  no MCP servers. Native Windows runs using `--allow-unsandboxed-windows` are excluded from this
  exemption. File tools still execute on the host, which is the gap below `L2`.
- **Still required:** no hop uses bypass mode or `--dangerously-skip-permissions`, and the hop
  settings keep every control named in the risk boundary.
- **Review trigger:** any change that loosens the hop settings or the launch arguments, or that
  points live hops at content other than the harness fixture. The owner re-reviews the exemption
  before such a change merges.
- **Ends:** when live hops launch inside an `L2` boundary, or when the 2026-11-18 exemption ends.
  The `L2` floor then applies to these runs again.

## Host platform surfaces

A virtualization layer that by default can read, write and execute on its host adds no isolation
level: it rates the same level as that host. Settings inside the layer that narrow its host reach
shrink what a boundary has to deny but raise no level, and a run with root inside the layer can
change them; the level comes from the boundary and its probe. On a host where the harness sandbox
does not run, attended use is `L0`, and an unattended run needs an org-supplied boundary that
passes the probe, in practice a VM or microVM created and removed per run, which can reach `L3`.
Without one the surface stays human-gated under the fail-closed rule below. Step 1 of the
[guardrail slice](../../skills/setup/context/guardrail-slice.md) names the host platforms that
have records of how these rules apply there and the instance facts a binding depends on.

## Fail-closed where L2 is unavailable

Where no `L2`-capable substrate exists on an execution surface, autonomous dispatch is
blocked for that surface and guided setup names the compliant paths. The
[CI-lane surface](#ci-lanes-on-provider-hosted-runners) is exempt only while all five of its
conditions hold, and a local path an owner exemption covers is exempt only while that
[exemption](#local-lanes) holds. This rule is fail-closed: silently degrading to a lower level is never conforming, because a silent degrade
runs the work under weaker containment than the policy requires, with nobody told.

## Permission posture

`L1` is the attended ergonomics tier where per-action permission prompts remain the control;
at `L2` and above the whole-process boundary is the control and replaces per-action prompts.
