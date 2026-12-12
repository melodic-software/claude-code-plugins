# Skills and agents

- Never restate a volatile upstream specific (behavior, limit, default, version); point at the exact section ([rule](../../.claude/rules/skill-bodies-state-current-rules.md)).
- Cuts to existing skill text require eval evidence of no loss (except replacing a restated upstream fact with a pointer); release holds per [Cross-lane PR hold](../contracts/loop-lane/README.md#cross-lane-pr-hold).
- Generic skills name no `gh` commands or GitHub grammar outside declared-provider plugins/adapters; route forge work to `/source-control:pull-request` and tracker work to the work-item-tracker seam.
- Generic skills ship no language, framework, tool, library, or stack-specific examples outside named exceptions ([ADR 0101](../adr/0101-resolve-ecosystem-specifics-from-the-consumer-repository.md), [plugin philosophy](../plugin-philosophy.md#hardcoded-consumer-specifics)).
- Enforcement/instruction skills follow the [enforcement ladder](../contracts/enforcement-ladder/README.md) and [ecosystem resolution](../contracts/ecosystem-resolution/README.md).
- New standing instructions cite observed-stumble evidence ([instruction economy](../plugin-philosophy.md#instruction-economy)).
- New `user-interface` taste keys follow [`reference/values.md`](../../plugins/user-interface/reference/values.md).
