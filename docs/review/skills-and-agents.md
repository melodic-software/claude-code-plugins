# Skills and agents

- Never restate a volatile upstream specific (behavior, limit, default, version, error string, schema, or benchmark), quoted or paraphrased; state our decision in our own words and point at the exact upstream section per [upstream-drift](../contracts/upstream-drift/README.md#required-parts) (no as-of date or recheck trigger on a pointer; both only on a stored upstream number or string; blog posts appear only as a `correlate with` note beside a docs pointer).
- `## Next` sits before `## Gotchas` with either one `/plugin:skill` line or `<result>: <target>.` bullets (no chains); at run end, offer the single matching bullet without running it unasked.
- Cuts to existing skill text require eval evidence of no loss (except replacing a restated upstream fact with a pointer); release holds per [Cross-lane PR hold](../contracts/loop-lane/README.md#cross-lane-pr-hold).
- Generic skills name no `gh` commands or GitHub grammar outside declared-provider plugins/adapters; route forge work to `/source-control:pull-request` and tracker work to the work-item-tracker seam.
- Generic skills ship no language, framework, tool, library, or stack-specific examples outside named exceptions ([ADR 0101](../adr/0101-resolve-ecosystem-specifics-from-the-consumer-repository.md), [plugin philosophy](../plugin-philosophy.md#hardcoded-consumer-specifics)).
- Enforcement/instruction skills follow the [enforcement ladder](../contracts/enforcement-ladder/README.md) and [ecosystem resolution](../contracts/ecosystem-resolution/README.md).
- New standing instructions cite observed-stumble evidence ([instruction economy](../plugin-philosophy.md#instruction-economy)).
- New `user-interface` taste keys follow [`reference/values.md`](../../plugins/user-interface/reference/values.md).
