# Cloud bootstrap rollout paste kit

Each claude.ai account gets one pasted stub that fetches the shared setup script in `melodic-software/standards`
([`cloud-environment`](https://github.com/melodic-software/standards/blob/main/components/cloud-environment/setup.sh));
the [per-account steps](cloud-bootstrap-part2-accounts.md) link the stub. Mechanics live in
[docs/cloud-sessions.md](../docs/cloud-sessions.md); fleet inventory lives in
[docs/cloud-fleet-setup.md](../docs/cloud-fleet-setup.md).

## Why this layout

The setup script installs toolchains only, no plugins and no repository bootstrap script
([docs/cloud-sessions.md](../docs/cloud-sessions.md)).

Publishing a component change does not invalidate built account caches; trigger a rebuild per
[Environment caching](https://code.claude.com/docs/en/cloud-environments#environment-caching).

## One environment per account?

Yes. Environments are account-scoped and repo-agnostic, and every extra environment multiplies
manual UI edits across accounts. Edit **Default** in place with Full network access (see the
[per-account steps](cloud-bootstrap-part2-accounts.md));
add a second environment only when sensitive material or heavy SDK cache churn requires isolation.
