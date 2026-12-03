# Models: aliases and effort

`models.issue-dimensions` budgets a skill activity with input `issue` from its issue's Size,
Complexity and Uncertainty org issue fields. `fields` maps each field id and its single-select
option ids to the keys of `sizes`, `complexity` and `uncertainty`; ids, not names, so a renamed
option keeps its meaning. A field with no value, or whose latest setter (from the GraphQL field
events) is neither a listed human on the trusted-actor list nor the lanes App, reads as Size
`small`, Complexity `medium` or Uncertainty `known`, so the run goes ahead; the config must define
those keys, and `small` must run. An option no entry maps fails the resolve with
`unmapped-dimension`. Before any model turn the activity skips with its Uncertainty's
mode when that is not `run` (`research-first` or `probe-first`), then with `split-required` when
its Size is `split`, except a sub-issue intake's size split filed whose body counts as its parent's
text (`size-split.mjs` `trustedSplitChild`, the resolve's `splitChild` fact): admission takes such a
sub-issue whatever its Size, so when `split-child-size` names a size that runs, a split size reads
as that size and the pin carries it. Otherwise its `max-turns` is the size's `base-turns` times the complexity
factor, rounded up, replacing the profile's, and the size's `timeout-minutes` is the run job's
timeout; a skip takes the shortest size timeout. resolve-config outputs `issue-dimensions`
(`<size>/<complexity>/<uncertainty>`) and `timeout-minutes`;
work-resolve-issue.yml resolves them before its run job starts, since a job's timeout is fixed
then, and passes the dimensions on (`issue-dimensions`), so a field set while the run waits for
its slot cannot give it more turns than its timeout allows; without `issue-dimensions` the
timeout is 40 minutes. The launcher's leg gets the timeout less 15 minutes, for the steps around it. This repository's budgets are owner-approved starting values, tuned in
[`pr-pipeline.yaml`](../../pr-pipeline.yaml) (`models.issue-dimensions`) from per-run measures. Large
is `split`, and Uncertainty Known and Knowable map to `run` and Unknown to `probe-first`. `complexity-profiles` (optional) maps a complexity to the profile the run starts on,
in place of its route's; the dimensions' turn cap still replaces that profile's `max-turns`. A
complexity with no entry keeps the route's profile. The config
reader rejects a key that is not a complexity and a value that is not a profile, and a
`split-child-size` that names no size that runs.

`models.issue-status` names an issue's state as its Work status org issue field: `field-id`,
`options` mapping each single-select option id to a state (the option's name on GitHub), `labels`
listing the issue labels each state collapses from, and `order`. An issue's labels collapse,
without case, to the first state in `order` one of whose labels it carries, or the last state,
`needs-triage`, when it carries none. A field value counts under the issue-dimensions setter
rule, and also, for every state but `agent-ready`, when its latest setter is a bot setter. With
`bot-setters` set, the bot setters are its entries, each counting only while the trusted-actor list
holds it as a bot with the same id and login (github-actions[bot] needs no entry there); without
it, they are github-actions[bot] (the job token, 41898282) and every `kind: bot` entry of the
trusted-actor list whose login starts with `melodic-`, other than `melodic-automation-lanes[bot]`,
read from that list when the field is read. This repository sets no `bot-setters`. Third-party
bots never count, and `agent-ready` counts only from a listed human or the lanes App. A counted
option no entry maps fails the read with `unmapped-status`. The config reader rejects two options
for one state, a state with no label, a label listed twice, an `order` that does not list every
state once or does not end on `needs-triage`, a `field-id` that `models.issue-dimensions` uses,
and a `bot-setters` entry that is neither github-actions[bot] nor a `melodic-` bot other than the
lanes App, or repeats an id (`undefined-status`), and a `field-events-since` time that does not
parse. resolve-config's `issue-status.mjs` holds the collapse and the trust rule.
