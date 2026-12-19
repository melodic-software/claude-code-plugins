# Claude Code cloud sessions: concepts, setup guide, and this repo's setup

A how-to for provisioning Claude Code on the web (cloud sessions): what the pieces are, how to
set them up for any account or repository, and how this repository is set up. This doc states
this repository's decisions and its own measurements; for platform behavior, limits, and defaults
it links the exact upstream section instead of restating it. Read a linked section live before
acting on it (`/discovery:read-docs` caches the page). The upstream pages:

- [Use Claude Code in the cloud](https://code.claude.com/docs/en/claude-code-on-the-web),
  including its [Limitations](https://code.claude.com/docs/en/claude-code-on-the-web#limitations)
- [Get started with Claude Code in the cloud](https://code.claude.com/docs/en/web-quickstart)
- [Configure cloud environments](https://code.claude.com/docs/en/cloud-environments)
- [Routines](https://code.claude.com/docs/en/routines)
- [Remote Control vs cloud sessions](https://code.claude.com/docs/en/remote-control#remote-control-vs-cloud-sessions)

## Contents

- [What this is](#what-this-is)
- [Set up your own (any account, machine, or repo)](#set-up-your-own-any-account-machine-or-repo)
- [How this repository is set up](#how-this-repository-is-set-up)

## What this is

- [Claude Code on the web](https://code.claude.com/docs/en/claude-code-on-the-web) runs each
  session in a fresh, isolated cloud VM with your repository cloned into it,
  Anthropic-managed by default, or on an organization's
  [self-hosted environment](https://code.claude.com/docs/en/self-hosted-environments) when
  routed there. The onboarding walkthrough (connect GitHub, `/web-setup`, first task) lives on
  its own [Get started page](https://code.claude.com/docs/en/web-quickstart);
  `claude-code-on-the-web` is the full reference.
- Every session runs inside a
  [cloud environment](https://code.claude.com/docs/en/cloud-environments): the dialog with name,
  network access, environment variables, and setup script. Environments are **scoped to your
  claude.ai account** (or
  [shared org-wide by an Owner](https://code.claude.com/docs/en/cloud-environments#organization-shared-environments)),
  **not to a repository**: one environment serves every repo and
  [every surface that starts cloud sessions](https://code.claude.com/docs/en/cloud-environments).
- Two setup mechanisms exist, with an
  [official division of labor](https://code.claude.com/docs/en/cloud-environments#setup-scripts-vs-sessionstart-hooks):
  the environment's **setup script** provisions the VM itself (toolchains, CLI tools), while a
  repo-committed **[SessionStart hook](https://code.claude.com/docs/en/hooks#sessionstart)**
  handles project setup and runs in local and cloud sessions alike.
- [What carries over from your setup](https://code.claude.com/docs/en/cloud-environments#what-carries-over-from-your-setup)
  is the key reference for which repo-committed and user-level config reaches a cloud session.
  User-level `~/.claude` config does not, which is why the fleet `claude-permissions` floor, composed
  locally by chezmoi into `~/.claude/settings.json`, never reaches a cloud session
  ([#3172](https://github.com/melodic-software/claude-code-plugins/issues/3172)).

## Set up your own (any account, machine, or repo)

### 1. Account level: the environment

Usually nothing to do. Onboarding (the
[browser flow](https://code.claude.com/docs/en/web-quickstart#connect-github), or
[`/web-setup` from the CLI](https://code.claude.com/docs/en/web-quickstart#connect-from-your-terminal)
if you already use `gh`) creates a
[Default environment](https://code.claude.com/docs/en/cloud-environments#the-default-environment),
whose network level and reach are on that page and in
[Default allowed domains](https://code.claude.com/docs/en/cloud-environments#default-allowed-domains).
Configure an environment only when you need more, and keep it repo-agnostic, since it serves all
repos:

- [Create or edit environments](https://code.claude.com/docs/en/cloud-environments#configure-your-environment)
  from the environment selector; pick a
  [network access level](https://code.claude.com/docs/en/cloud-environments#access-levels) if
  the default isn't right. This fleet's accounts all run **Full** (see
  [One environment or several?](#one-environment-or-several)).
- Put no credentials in
  [environment variables](https://code.claude.com/docs/en/cloud-environments#set-environment-variables):
  the page says who can read them, and
  [network secrets](https://code.claude.com/docs/en/cloud-environments#add-network-secrets) covers
  the plans that have a store for keys.
- A [setup script](https://code.claude.com/docs/en/cloud-environments#setup-scripts) is only for
  tools missing from the
  [pre-installed inventory](https://code.claude.com/docs/en/cloud-environments#installed-tools);
  write it to the [script requirements](https://code.claude.com/docs/en/cloud-environments#script-requirements)
  and the [caching behavior](https://code.claude.com/docs/en/cloud-environments#environment-caching).
  `gh` is in the pre-installed inventory, and the
  [GitHub proxy](https://code.claude.com/docs/en/cloud-environments#github-proxy) authenticates it.
- CLI users pick their environment with
  [`/remote-env`](https://code.claude.com/docs/en/cloud-environments#select-an-environment-from-the-cli).

### 2. Repo level: a committed SessionStart hook

Everything repo-specific goes in source control, following the docs' pattern in
[Install dependencies with a SessionStart hook](https://code.claude.com/docs/en/cloud-environments#install-dependencies-with-a-sessionstart-hook):

- Register a `SessionStart` hook (matcher `startup|resume`) in the repo's
  `.claude/settings.json`, pointing at a script in the repo via `$CLAUDE_PROJECT_DIR`.
- In the script, exit immediately unless `CLAUDE_CODE_REMOTE=true` so local machines are never
  mutated, then install what the repo's own checks need.
- Design rules that matter in practice: make every step idempotent (see
  [Limitations in cloud sessions](https://code.claude.com/docs/en/cloud-environments#limitations-in-cloud-sessions)
  for when hooks run), fail the session only for installs the session genuinely can't work
  without, and warn-and-continue for the rest. Persist `PATH` or other variables by appending to
  `$CLAUDE_ENV_FILE`.
- Merge the hook to the default branch; from then on every cloud session on that repo picks it
  up. In a cloud session you can also ask Claude to create the hook.

### Setup script vs SessionStart hook: decision criteria

Where a given piece of setup belongs, per the
[official split](https://code.claude.com/docs/en/cloud-environments#setup-scripts-vs-sessionstart-hooks)
plus the cost model of
[environment caching](https://code.claude.com/docs/en/cloud-environments#environment-caching):

- **Setup script** (environment dialog; cached): heavy, repo-agnostic, static installs such as SDKs
  (e.g. .NET, which [Installed tools](https://code.claude.com/docs/en/cloud-environments#installed-tools)
  sends to a setup script), `apt` packages, and Docker image pulls. Its cost is paid once per
  cache rebuild (the rebuild events are in
  [Environment caching](https://code.claude.com/docs/en/cloud-environments#environment-caching)),
  not per session. Keep its runtime inside the
  [script requirements](https://code.claude.com/docs/en/cloud-environments#script-requirements),
  or the environment is not cached and
  [sessions can hang or fail at setup](https://code.claude.com/docs/en/web-quickstart#new-sessions-hang-or-time-out-during-setup).
- **SessionStart hook** (repo-committed; every session start and resume): anything driven by the
  repo's own manifests or that must track branch state, such as dependency installs and pinned-tool
  provisioning. Runs locally and in the cloud, so guard cloud-only work with
  `CLAUDE_CODE_REMOTE` and make every step idempotent; the cost is paid per session.
- **Neither is for processes**: the cache keeps files, not running services
  ([Environment caching](https://code.claude.com/docs/en/cloud-environments#environment-caching)).
  Start databases or `docker compose` stacks per session (ask Claude, or start them from the hook).
- **The setup script is the only pre-launch slot. Plugins require it, and it caches the
  bootstrap's work**: the setup script runs after the repository is cloned and before the
  session's Claude Code process starts, so a guarded line in the environment's setup script can
  run this repo's bootstrap and bake its results into the cached snapshot. That drops
  per-session hook time to the idempotent re-check (~3 s here). It is also
  the only point where `claude plugin install` can land before the process reads its plugin
  registry, which is what makes plugins live in a session at all (see the same-session limit
  under [Plugins in sessions on this repo](#plugins-in-sessions-on-this-repo)):

  ```bash
  [ -f .claude/cloud-bootstrap.sh ] && CLAUDE_CODE_REMOTE=true bash .claude/cloud-bootstrap.sh || true
  ```

  The guard keeps it a no-op for repositories without the script, so the environment stays
  generic, and this repo's ~40 s bootstrap fits comfortably inside the cache-build limit in the
  [script requirements](https://code.claude.com/docs/en/cloud-environments#script-requirements). (How the cache interacts with sessions across *different* repos isn't documented;
  the idempotent script makes either behavior safe.)

### One environment or several?

Start with one Default. Environments are account-scoped and repo-agnostic, so a single
environment serves every repository. This fleet runs its Default at **Full** network access
(operator decision 2026-08-22; rationale in
[cloud-fleet-setup.md](cloud-fleet-setup.md#step-1-the-shared-environment-claudeai-ui-one-time)).
Add a second, named environment only when a class of work needs something incompatible or heavy
enough to isolate: a big SDK whose cache churn you want contained, or an account that handles
sensitive material and therefore has to run narrower than Full, on a
[custom domain allowlist](https://code.claude.com/docs/en/cloud-environments#allow-specific-domains).
A repo needing a toolchain missing from
[Installed tools](https://code.claude.com/docs/en/cloud-environments#installed-tools) means
adding its install to a setup script. Extend Default, or create a dedicated environment and
select it when starting sessions on that repo. The toolchain question and the network-access
question are separate; the .NET `403` that settled the second as Full is recorded under
[Network access](cloud-fleet-setup.md#step-1-the-shared-environment-claudeai-ui-one-time).

## How this repository is set up

The owner keeps cloud sessions off for work and state: accounts rotate, and a cloud environment
and its sessions belong to one claude.ai account
([Configure cloud environments](https://code.claude.com/docs/en/cloud-environments)). The setup
below stays available, and no lane routes to it. Dissent: Lydia Hallie's talk "Rethinking Claude
Code Best Practices" ([video](https://www.youtube.com/watch?v=vlfCjWuv4es)) recommends starting
work in a cloud session. Owner decision of 2026-11-12.

The environment side stays generic (Default environment, **Full** network access, no variables,
and the setup script from [cloud-fleet-setup.md](cloud-fleet-setup.md#step-1-the-shared-environment-claudeai-ui-one-time),
which carries the guarded pre-launch bootstrap call from above). The repo side:

- Cloud environments run the shared toolchain-only setup script in
  `melodic-software/standards` (`components/cloud-environment/setup.sh`); this repository ships no
  repo-level `.claude/cloud-bootstrap.sh` or `.claude/settings.json` hook wiring.
- On-demand plugin packages (`plugins/miro/server`, `scripts/ci-deps`, and the extraction/build
  suites under `plugins/knowledge/` and `plugins/ai-briefing/`) are installed only when working in
  those areas.

### Plugins in sessions on this repo

This repository publishes its marketplace catalog in `.claude-plugin/marketplace.json` and ships no
repo-level `.claude/settings.json` `enabledPlugins` overrides. Consumers enable plugins in their own
user or project settings; the former `plugin-catalog-enablement` CI gate is retired.

### Documentation and search connectors

Context7, Ref, Firecrawl and Perplexity reach cloud sessions as OAuth claude.ai connectors, added
once per account at
[claude.ai/customize/connectors](https://claude.ai/customize/connectors) by the account owner
([#7006](https://github.com/melodic-software/claude-code-plugins/issues/7006)). The account owner
can also add each connector from a terminal with `claude mcp add --web <name> <url>`
([Add a connector from your terminal](https://code.claude.com/docs/en/mcp#add-a-connector-from-your-terminal)).
Agents do not add them.

- **Endpoints.** Context7: `https://mcp.context7.com/mcp/oauth`, the OAuth endpoint on
  [Set Up OAuth](https://context7.com/docs/howto/oauth). Ref: `https://api.ref.tools/mcp` with no
  key, which starts OAuth sign-in; an account in more than one Ref team appends
  `?scope=<team_id>` ([Ref install](https://docs.ref.tools/install)). Firecrawl:
  `https://mcp.firecrawl.dev/v2/mcp-oauth`, the OAuth URL on
  [Firecrawl MCP Server](https://docs.firecrawl.dev/mcp-server).
- **Delivery.** The cloud host passes the account's connectors into every cloud session, under
  the controls in
  [How connectors reach Claude Code](https://code.claude.com/docs/en/mcp#how-connectors-reach-claude-code).
  A routine (a scheduled task, in research preview) includes every connected connector unless it
  is removed, and a run can use each one it includes, writes too
  ([Connectors](https://code.claude.com/docs/en/routines#connectors)); trim each routine to what
  it needs. When a run stops for approval is in
  [Permission prompts during a run](https://code.claude.com/docs/en/routines#permission-prompts-during-a-run).
- **Cost rule.** A connector is allowed only on a vendor plan with a set cost and no automatic
  overage or automatic top-up, so that more usage happens only when the account owner buys it by
  hand. A plan that bills usage past its included amount on its own does not qualify until that
  billing is off. Read the vendor's page for the plan terms, never a copy here:
  [Context7 plans](https://context7.com/plans), [Ref pricing](https://docs.ref.tools/usage/pricing),
  [Firecrawl pricing](https://www.firecrawl.dev/pricing).
  The owner confirmed on 2026-10-24 that this fleet's Context7 and Ref accounts meet the rule
  ([recorded on #7006](https://github.com/melodic-software/claude-code-plugins/issues/7006#issuecomment-6395023400)),
  and later that its Firecrawl account does
  ([recorded on #7006](https://github.com/melodic-software/claude-code-plugins/issues/7006#issuecomment-6398682964)).
  The Perplexity account is not yet confirmed; the account owner adds it only after confirming it
  meets the rule.
- **Perplexity.** Its connector bills tool calls to the API organization chosen at sign-in, not a
  consumer subscription ([Perplexity MCP server](https://docs.perplexity.ai/guides/mcp-server));
  the same cost rule applies to that organization's billing.
- **No repository route.** The repository adds no `.mcp.json` and no `claude mcp add` in
  `.claude/cloud-bootstrap.sh`.
- **Untrusted input.** Stages that read untrusted input do not run on a cloud host: the lanes
  launcher refuses every cloud host for them, because the no-connector check has no deterministic
  form yet
  ([Untrusted-input stages](contracts/execution-target/README.md#untrusted-input-stages)).
- **Local sessions.** The connectors also load in local CLI sessions. A local Context7 server at
  another URL appears beside the connector; the
  [Disable claude.ai connectors](https://code.claude.com/docs/en/mcp#disable-claude-ai-connectors)
  `/mcp` toggle turns one off per project.

**As of:** 2026-10-25.

**Recheck:** a vendor page above moves its OAuth endpoint or billing terms, or
[How connectors reach Claude Code](https://code.claude.com/docs/en/mcp#how-connectors-reach-claude-code)
changes what governs connectors in cloud sessions.

### GitHub MCP tools vs the gh CLI

Both exist in cloud sessions and don't conflict, because they serve different callers:

- The **built-in GitHub MCP tools** are how the agent itself reads issues, PRs, and CI; they
  authenticate through the
  [GitHub proxy](https://code.claude.com/docs/en/cloud-environments#github-proxy) with no setup.
- The **`gh` CLI** is what this repo's plugin scripts and hooks shell out to (several
  `source-control`, `guardrails`, and `work-items` suites SKIP without it). It is in the VM
  image's [installed tools](https://code.claude.com/docs/en/cloud-environments#installed-tools),
  and this fleet's environment setup script replaces that build with a pinned release
  ([cloud-fleet-setup.md](cloud-fleet-setup.md#step-1-the-shared-environment-claudeai-ui-one-time)).
  In cloud sessions it
  [authenticates through the proxy](https://code.claude.com/docs/en/cloud-environments#work-with-github-issues-and-pull-requests),
  and the [GitHub proxy](https://code.claude.com/docs/en/cloud-environments#github-proxy) refuses
  its GraphQL-backed subcommands, which is why this repo opens PRs and issues there through the
  GitHub MCP tools and reads with `gh api` REST calls. Locally, contributors authenticate `gh`
  themselves as usual.

### Known gap: Ubuntu-archive `gh` 2.45 vs the seam's 2.94 floor (#3169)

[#3169](https://github.com/melodic-software/claude-code-plugins/issues/3169) closed not planned by the
owner's 2026-10-21 decision (no cloud sessions planned); reopen it when cloud sessions are in use.

### Known gap: no fleet permission floor (#3172)

[#3172](https://github.com/melodic-software/claude-code-plugins/issues/3172) closed not planned by the
owner's 2026-10-21 decision (no cloud sessions planned); reopen it when cloud sessions are in use.

### Maintenance caveats

- Some bootstrap pin sources are materialized from `melodic-software/standards` (see the
  [sync manifest](https://github.com/melodic-software/standards/blob/main/distribution/sync-manifest.yml)).
  Of the files the bootstrap reads, `.node-version` is in the
  synced set (verified against the `chore: sync standards components` history on 2026-07-30), so
  its Node pin updates arrive via sync. `.claude/settings.json` and the bootstrap script itself
  are repo-owned.
- `.github/requirements-ci.txt` is hash-locked. The lockfile carries ABI-specific hashes for both
  the CI interpreter (cp314 / 3.14) and the cloud VM system Python (cp311 / 3.11; #2657), so the
  bootstrap always installs with `--require-hashes` and a digest mismatch stays fatal:
  no interpreter-mismatch skip, no unpinned fallback. Installs use `pip` rather than `uv`, whose
  PyPI fetches time out against the VM's egress proxy.
- The bootstrap's own version pins exist only because those tools have no in-repo manifest; the
  cloud proxy blocks the GitHub API and `releases/latest` redirects, so the script can't
  self-resolve "latest". Each GitHub-release asset also carries a pinned SHA-256 the script
  verifies before installing (mismatch refuses the install and warns). Bump pin and hash together
  when the corresponding configs bump.
