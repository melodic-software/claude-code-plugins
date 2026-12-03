# Patch rules: refusals

[`patch-rules.json`](../../../../.github/actions/resolve-config/patch-rules.json) is the registry
of what one `prepare: apply-patch` script is to admit from a producer's patch, read from the
trusted base: one row per prepare mode a patch-producing skill uses (`ci-context`,
`review-threads`, `dependency-review`, `merge-base`), `install-script-pin` for the pin patch
and `dependency-relock` for the group relock patch `review-dependency-relock-patch` writes with
no model, `docs` for a push job that passes
`patch-prepare: docs` to hold a patch to markdown (fix-docs's `apply-docs-patch`), `default` for
one with no prepare mode, and
`issue` for a patch that goes to a new issue-lane branch made at the run's base or resume tip.
[`apply-patch.mjs`](../../../../.github/scripts/apply-patch/apply-patch.mjs) reads it for fix-ci's,
fix-docs's, resolve-conflicts's, address-feedback's, review-dependency's and resolve-issue's patches ([`prepare: apply-patch`](../pr-run-activity.md#prepare-apply-patch)).
[`patch-rules.schema.json`](../../../../.github/actions/resolve-config/patch-rules.schema.json) closes
each row to these keys:
