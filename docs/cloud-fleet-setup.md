# Cloud fleet setup: one shared environment for every melodic-software repo

The goal-oriented companion to [cloud-sessions.md](cloud-sessions.md): that doc explains the
mechanics and this repo's own setup; this one gets **the whole fleet** runnable in Claude Code
cloud sessions (web, `claude --cloud`, mobile, desktop, and routines) with warm-boot startup.
Account context this plan is built for: a personal (Max) claude.ai account. Organization-shared
and self-hosted environments are Team/Enterprise features and deliberately out of scope.

Basis and freshness: the toolchain inventory below was re-verified on 2026-09-14 by reading
`global.json`, `.node-version`, `.python-version`, `pyproject.toml`, `go.mod` and
`PSScriptAnalyzerSettings.psd1` at every non-archived fleet repo's default branch (`gh api
repos/melodic-software/<repo>/contents/<path>`), together with `DOTNET_FALLBACK_VERSIONS` and
`NODE_FALLBACK_VERSION` in standards `components/cloud-environment/setup.sh` at its default
branch. Platform behavior is not restated here: each
platform point links the upstream section, listed in
[cloud-sessions.md](cloud-sessions.md), to read live. The environment itself was verified live
on 2026-08-14 from a cloud session inside it. Results are in
[#2654](https://github.com/melodic-software/claude-code-plugins/issues/2654), folded in below.
Recheck trigger, per the [upstream-drift convention](contracts/upstream-drift/README.md): a
repo changes its toolchain pins (`global.json`, `.node-version`, `.python-version`, lockfiles);
or `melodic-software/standards`
`components/cloud-environment/setup.sh` changes (that file owns
`DOTNET_FALLBACK_VERSIONS` and `NODE_FALLBACK_VERSION`, the numbers copied into the
inventory below); or a verification session (see [checklist](#verification-checklist))
contradicts a claim here.

## The design in one paragraph

Cloud environments are account-scoped and repo-agnostic, and each environment's setup script
result is cached as a filesystem snapshot (the "warm boot": later sessions boot from the
snapshot; when it rebuilds is in
[Environment caching](https://code.claude.com/docs/en/cloud-environments#environment-caching)).
So the fleet uses **one shared environment** whose toolchain-only setup script in
`melodic-software/standards` (`components/cloud-environment/setup.sh`) installs the static
toolchains the repos pin, inside the cache-build limit in the
[script requirements](https://code.claude.com/docs/en/cloud-environments#script-requirements):
.NET SDK and Node at whatever the checked-out repo pins, with fleet fallbacks for whichever of
those two lanes the repo does not pin, plus `gh`, `shfmt`, PowerShell, `vault-exec`, and
`pages-publish`. Repositories ship no `.claude/settings.json` or `.claude/cloud-bootstrap.sh`
and carry `AGENTS.md` plus a 1-line `@AGENTS.md` `CLAUDE.md` shim.

## Fleet toolchain inventory (2026-09-14)

The pins found across the fleet, the one input to
[Step 1](#step-1-the-shared-environment-claudeai-ui-one-time) that lives nowhere else. The .NET
and Node numbers below are fleet *fallbacks* owned by `DOTNET_FALLBACK_VERSIONS` and
`NODE_FALLBACK_VERSION` in standards `components/cloud-environment/setup.sh` (values as read
2026-09-14, and that script, not this list, is the source of truth); a checked-out repo
that pins a version in `global.json` or `.node-version` replaces that lane's fallback for the
cache build rather than adding to it, so a snapshot need not hold all of them at once.

Pinned toolchains found:

- **.NET SDK 11.0.100**, pinned by medley, which sets `rollForward: disable`, so the exact patch
  is required, and by ci-workflows without a `rollForward`. github-iac and
  claude-code-account-rotation pin **11.0.101** with `rollForward: latestPatch`. The fallback list
  is `11.0.100` (`DOTNET_FALLBACK_VERSIONS` in `components/cloud-environment/setup.sh` in
  standards, verified 2026-12-13).
- **Node 24.21.0**, the fleet fallback the setup script installs when the checked-out repo pins no
  `.node-version` (`NODE_FALLBACK_VERSION` in `components/cloud-environment/setup.sh` in
  standards, verified 2026-11-06); this repository pins the same version. Compare it
  with the Node versions in
  [Installed tools](https://code.claude.com/docs/en/cloud-environments#installed-tools); the
  setup script installs it when the image lacks it.
- **Python 3.14**: medley and claude-code-plugins pin it in `.python-version`, and
  claude-code-proxy and dotfiles declare `requires-python = ">=3.14"` in `pyproject.toml`. See
  the caveat below.
- **Go 1.27.1** (ci-runner). The image's Go plus the module `toolchain` mechanism covers this.
- **PowerShell** (`pwsh`), installed by the setup script when
  [Installed tools](https://code.claude.com/docs/en/cloud-environments#installed-tools) lacks it.
  Six repos carry `PSScriptAnalyzerSettings.psd1`
  (provisioning, dotfiles, medley, standards, claude-code-proxy, ci-workflows), and medley also
  runs Pester.

## Bootstrap adoption

Per-repo `.claude/cloud-bootstrap.sh` and `.claude/settings.json` wiring is retired fleet-wide.
All active `melodic-software` repositories rely on the single toolchain-only shared environment
script in `melodic-software/standards` (`components/cloud-environment/setup.sh`) and keep
`AGENTS.md` plus a 1-line `@AGENTS.md` `CLAUDE.md` shim as their instruction surface.

Out of scope: archived repos, and personal `kyle-sexton/*` repositories (a session can
attach repos from only one owner; audit those from a session started on a `kyle-sexton` repo if
they ever matter).

## Step 1: the shared environment (claude.ai UI, one time)

> **Rollout:** the paste kit for this step lives in
> [prompts/cloud-bootstrap-rollout.md](../prompts/cloud-bootstrap-rollout.md). One environment per
> account, the **Default** one, edited in place. The standards `cloud-environment` component is
> strictly toolchain-only and invokes no per-repo bootstrap script (see
> [cloud-sessions.md](cloud-sessions.md)).

Create and edit environments from the environment selector
([Configure your environment](https://code.claude.com/docs/en/cloud-environments#configure-your-environment));
`/remote-env` only picks the CLI default
([Select an environment from the CLI](https://code.claude.com/docs/en/cloud-environments#select-an-environment-from-the-cli)),
so this step is manual. Edit **Default** in place. The paste-once rollout settles on one account-wide Default rather
than a separate named environment (see
[One environment per account?](../prompts/cloud-bootstrap-rollout.md#one-environment-per-account)):

- **Network access**: **Full**, by operator decision 2026-08-22. The access level is an
  exfiltration control, but the
  default allowlist already opens publish-capable package registries
  ([Default allowed domains](https://code.claude.com/docs/en/cloud-environments#default-allowed-domains)),
  several paths bypass the level at every setting
  ([Access levels](https://code.claude.com/docs/en/cloud-environments#access-levels)), and a
  blocked host stops the work until someone edits the environment
  ([Network access](https://code.claude.com/docs/en/cloud-environments#network-access) covers how
  an edit reaches running sessions). **Full** removes that failure class outright, the .NET case
  included: the 2026-08-14 verification run
  ([#2654](https://github.com/melodic-software/claude-code-plugins/issues/2654), Blocker 1)
  reproduced the .NET installer's redirect chain being `403`-blocked under *Trusted* even with
  NuGet and dotnet.microsoft.com reachable, and that
  blocker is moot under Full: no host list to keep current, and no narrower level left to choose
  between. The one exception that still
  needs a recipe: an account handling sensitive material drops back to **Custom**, and only a
  complete Custom is safe. That means **Also include default list of common package managers**
  checked, plus `dot.net`, `aka.ms`, `builds.dotnet.microsoft.com`, and
  `download.visualstudio.microsoft.com`; a Custom missing any of it leaves the .NET installer's
  redirect chain exposed to the same `403` block Blocker 1 demonstrated under Trusted.
- **Environment variables**: none. Who can read them, and the plans that have a store for keys
  instead, are in
  [Set environment variables](https://code.claude.com/docs/en/cloud-environments#set-environment-variables)
  and [network secrets](https://code.claude.com/docs/en/cloud-environments#add-network-secrets).
  `gh`/git auth comes from the
  [GitHub proxy](https://code.claude.com/docs/en/cloud-environments#github-proxy).
- **Setup script**: paste only the three-line bootstrap below. The real script is the
  [`cloud-environment` component in standards](https://github.com/melodic-software/standards/blob/main/components/cloud-environment/setup.sh)
  (standards is the org baseline SSOT and is public, so the raw fetch needs no credentials and
  `raw.githubusercontent.com` is on the default allowlist). Edits to what environments install
  land there by reviewed PR, never by hand-editing this account-scoped UI field.

```bash
#!/bin/bash
curl -fsSL https://raw.githubusercontent.com/melodic-software/standards/main/components/cloud-environment/setup.sh \
  -o /tmp/melodic-env-setup.sh && bash /tmp/melodic-env-setup.sh
exit 0
```

What the canonical script does (details and lifecycle in the
[component README](https://github.com/melodic-software/standards/blob/main/components/cloud-environment/README.md)):
parallel tracks install `gh` (the pinned, checksum-verified `linux_amd64` release tarball from
`github.com/cli/cli`, at the same version and SHA-256 the CI runner image and dotfiles' mise pin
carry, because Ubuntu's archive `gh` is years stale), `shfmt`, PowerShell (apt), the .NET SDK into
`/opt/dotnet`, Node via the VM's nvm, `vault-exec`, and `pages-publish`. When the checked-out repo
pins a version in `global.json` or `.node-version`, that pin replaces the matching fleet fallback
for this cache build rather than unioning with it, so a repo that pins one .NET SDK does not also
receive the other fallback SDK. The fleet pins cover whichever of those two the repo does not pin.
The script installs zero marketplace plugins, writes no `~/.claude/settings.json`, and calls no
per-repo bootstrap script.
Every step logs with a timestamp to
`/var/log/melodic-env-setup.log`, and `/opt/melodic-env-setup.done` (version + timestamp) is
written strictly last, so a missing stamp is the signature of an interrupted cache build
([#2654](https://github.com/melodic-software/claude-code-plugins/issues/2654) Blocker 2), fixed
by forcing a rebuild.

Lifecycle caveat: a merged component change does **not** reach existing environments on its own:
the snapshot rebuilds only on the events in
[Environment caching](https://code.claude.com/docs/en/cloud-environments#environment-caching), so
after a standards bump, force a rebuild with any trivial edit to the script field.

**Connectors** (account owner, once per account): add Context7, Ref, Firecrawl and Perplexity
as OAuth claude.ai connectors at [claude.ai/customize/connectors](https://claude.ai/customize/connectors);
the owner can also add each connector with `claude mcp add --web <name> <url>`
([Add a connector from your terminal](https://code.claude.com/docs/en/mcp#add-a-connector-from-your-terminal)).
The cloud host passes them into every cloud session on the account. Add one only on a vendor plan with a
set cost and no automatic overage or automatic top-up, so more usage happens only when the
account owner buys it by hand. Context7, Ref and Firecrawl are confirmed; Perplexity waits
until the owner confirms its plan. The endpoints, the vendors' plan pages, and how Miro
behaves in cloud sessions are in
[cloud-sessions.md](cloud-sessions.md#documentation-and-search-connectors). No repository
adds an MCP route for them: no `.mcp.json` and no repo-level `claude mcp add` hooks.

## Step 2: per-repo wiring

Active `melodic-software` repositories require no `.claude/settings.json` or
`.claude/cloud-bootstrap.sh`. Keep `AGENTS.md` as the harness-agnostic instruction source of truth
with a 1-line `@AGENTS.md` `CLAUDE.md` shim.

## Step 3: routines

The owner keeps cloud sessions, routines included, off for work and state, because accounts
rotate and a routine belongs to one claude.ai account
([How this repository is set up](cloud-sessions.md#how-this-repository-is-set-up)). No lane runs
the starters below; they stay here for when that decision changes.

Prereqs and constraints, then starters. Routines run as autonomous cloud sessions that belong
to the account; how they run, their usage and run limits, and which triggers each surface can
add are on the [Routines](https://code.claude.com/docs/en/routines) page
([Usage and limits](https://code.claude.com/docs/en/routines#usage-and-limits),
[Add a GitHub trigger](https://code.claude.com/docs/en/routines#add-a-github-trigger)). Two
fleet rules apply every time: trim each routine's connectors to what it needs
([Connectors](https://code.claude.com/docs/en/routines#connectors) covers what a new routine
includes), and install the Claude GitHub App on any repository a GitHub trigger watches. Create
via `/schedule` in a local CLI session or at
[claude.ai/code/routines](https://claude.ai/code/routines).

Starters matched to this fleet, cheapest first:

1. **Weekly upstream-drift re-verification** (this repo; schedule, weekly): re-fetch the pages
   behind `docs/official-docs.md` and `docs/cloud-sessions.md` per the upstream-drift
   convention's fetch route, and open a PR when a stamp no longer matches. Connectors: none.
2. **Nightly backlog groom** (this repo; schedule, weeknights): triage new issues, label, link
   PRs per the repo's conventions. Connectors: none (built-in GitHub tools suffice).
3. **PR review on open** (medley; GitHub trigger `pull_request.opened`, filter `is draft:
   false`): apply the repo's review checklist as inline comments. Requires the GitHub App on
   medley.
4. **Standards-sync watchdog** (standards + consumers; schedule, daily): check
   `chore: sync standards components` PRs stuck unmerged and summarize. Connectors: none.

Write every routine prompt as a complete standalone instruction (each run is a fresh session with
no memory), and remember a green run status only means the session exited cleanly. Read the
transcript to confirm the task itself succeeded.

## Verification checklist

Run once after creating the environment (and after any setup-script edit, since each edit
rebuilds the cache). Executed live on 2026-08-14; results and forensics in
[#2654](https://github.com/melodic-software/claude-code-plugins/issues/2654). Start a cloud
session on this repo in the new environment and ask Claude to verify:

0. **The completion stamp first**: `cat /opt/melodic-env-setup.done` (version + timestamp). A
   missing stamp means the cache build was interrupted before the script finished, the exact
   #2654 Blocker 2 failure, where dpkg logs showed the build stopping ~13 s in with PowerShell
   and the baked-in bootstrap never run. Force a rebuild (any trivial script-field edit) before
   debugging anything else; `/var/log/melodic-env-setup.log` shows how far the build got.
1. `gh --version`: read the number, don't just confirm the binary exists. Expect **2.98.0 or
   newer**, the version the CI runner image and dotfiles' mise pin both carry. A `2.45.x` here
   has two possible causes, and step 0's completion stamp tells them apart before you dig
   further: if the stamp predates this pin (check its timestamp against when the pinned-tarball
   change landed in `components/cloud-environment/setup.sh`), the session simply cached an
   older script version. Force a rebuild (any trivial script-field edit) rather than treating
   this as a failure. Only once the stamp is current does a `2.45.x` reading mean the setup
   script's pinned-tarball step actually failed (`grep gh /var/log/melodic-env-setup.log` for
   its `WARN`), leaving scripts that shell out to `gh` running against a CLI 53 minor versions
   behind the other two lanes.
   Then `pwsh --version`, `dotnet --list-sdks` (expect the repo's `global.json` pin, or the SDKs
   `DOTNET_FALLBACK_VERSIONS` lists when the repo declares none, as this repo does), `node
   --version` (expect the `.node-version` pin, or `NODE_FALLBACK_VERSION` when the repo declares
   none). Read both variables from standards `components/cloud-environment/setup.sh` at check
   time rather than expecting the numbers recorded above. Then `check-tools` for the VM
   inventory.
2. Confirm clean stock session state: no `~/.claude/settings.json` written by `setup.sh`, no
   custom plugins or hooks installed.
3. `echo $GH_TOKEN` prints `proxy-injected` (GitHub proxy is authenticating).
4. `shfmt --version`, `vault-exec --help`, and `pages-publish --help` resolve on `PATH`.
5. If the .NET setup-script step failed (`dotnet` missing), confirm the environment's network
   access is **Full** per [Step 1](#step-1-the-shared-environment-claudeai-ui-one-time), since a
   narrower level can `403`-block the installer's redirect chain (#2654 Blocker 1), which Full
   moots. Then rebuild and re-verify. If it is already Full, the cause is not network access:
   read `/var/log/melodic-env-setup.log` for what the .NET track actually hit.
6. Python: in a claude-code-proxy or medley session, run `uv python install 3.14`. If the
   download is `403`-blocked (release assets ride the GitHub proxy's repository scope, which
   applies at every network access level), fall back to the VM's system Python for tooling.
   `.github/requirements-ci.txt` is hash-locked with cp311 wheels so the cloud VM's system Python
   3.11 can satisfy `pyyaml` (CI itself uses 3.14).

## Findings

- **Toolchain-only shared environment**: `melodic-software/standards`
  `components/cloud-environment/setup.sh` installs dev toolchains only (no plugin installs, no
  `~/.claude/settings.json` writes, no `.claude/cloud-bootstrap.sh` call). An environment short of
  the expected toolchains needs its network access set to **Full**
  ([Step 1](#step-1-the-shared-environment-claudeai-ui-one-time)) and its cache rebuilt, then the
  [checklist](#verification-checklist) re-run.
- **`dotfiles` cannot deliver user config to the cloud.** By platform design nothing from
  `~/.claude` reaches cloud sessions; repos stay editable in the cloud using `AGENTS.md` and the
  shared toolchain-only environment.
- **Windows-shaped work stays local.** `provisioning` runbooks and `dotfiles` Windows content
  can be authored and linted in cloud sessions (Ubuntu VMs) but never executed.
- **Ubuntu-archive `gh` 2.45 (#3169)** is closed not planned; its status and reopen condition are in
  [cloud-sessions.md](cloud-sessions.md#known-gap-ubuntu-archive-gh-245-vs-the-seams-294-floor-3169).
