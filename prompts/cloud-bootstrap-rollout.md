# Cloud bootstrap rollout paste kit

Split cloud-bootstrap rollout kit: shared provisioning in `melodic-software/standards`
([`cloud-environment`](https://github.com/melodic-software/standards/blob/main/components/cloud-environment/setup.sh)),
canonical per-account stub, and per-repo migration prompt. Mechanics live in
[docs/cloud-sessions.md](../docs/cloud-sessions.md); fleet inventory lives in
[docs/cloud-fleet-setup.md](../docs/cloud-fleet-setup.md).

## Why this layout

Claude Code builds its plugin/command/skill registry at process start and does not re-read it after
SessionStart hooks. Running `.claude/cloud-bootstrap.sh` from the account environment setup script
installs plugins before launch; the SessionStart hook re-runs the same script for drift repair.

Ordering: complete Part 1 before Part 2. Publishing a component change does not invalidate built
account caches; trigger a rebuild per
[Environment caching](https://code.claude.com/docs/en/cloud-environments#environment-caching).

**Recheck trigger:** re-verify if Claude Code re-reads registries after SessionStart (#2733),
cloud-environments docs change, or `docs/cloud-sessions.md` changes its verdict.

## Spokes

- Part 1 (`melodic-software/standards`, once): [cloud-bootstrap-part1-standards.md](cloud-bootstrap-part1-standards.md)
- Part 2 (per claude.ai account, once): [cloud-bootstrap-part2-accounts.md](cloud-bootstrap-part2-accounts.md)
- Part 3 (every repo migration prompt): [cloud-bootstrap-part3-repos.md](cloud-bootstrap-part3-repos.md)

## One environment per account?

Yes. Environments are account-scoped and repo-agnostic, and every extra environment multiplies
manual UI edits across accounts. Edit **Default** in place with Full network access (see Part 2);
add a second environment only when sensitive material or heavy SDK cache churn requires isolation.
