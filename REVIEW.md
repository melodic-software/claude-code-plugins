# Review instructions

Criteria this repository adds to the organization's
[`REVIEW.md`](https://github.com/melodic-software/standards/blob/main/REVIEW.md). CI appends this
file, as it stands on the base branch, to that one for each review stage. A local review also reads
the per-concern rules [`docs/review/README.md`](docs/review/README.md) indexes; of those, only
`policy.md` reaches the CI stages.

A finding under this file is Important unless its rule says otherwise. Report each rule the change
breaks once, at the line that breaks it.

## Plugin manifests

When the diff changes a `.claude-plugin/plugin.json` or `.claude-plugin/marketplace.json`, compare
the base and head manifests:

- **A `userConfig` field's `default` changed, or a field removed:** the pull request says why, since
  the change reaches every user who never set the value. No stated reason is a finding.
- **A default change that widens what a guard allows** (the code that reads it gates, caps,
  confirms, limits or costs something) is a security finding whatever the pull request says.
- **A field gains or changes `options`:** the pull request names the client version floor that
  raises. No named floor is a finding.
- **A new field** has the default a user who never opens settings should get, and code in the
  plugin reads the key. A key nothing reads is a finding. Search the changed plugin's files for it.
- **The bump level** in the changelog fragment (`bump:` in `.changes/<plugin>/`) matches the change
  under [Semantic Versioning](https://semver.org/#summary). A level below the change's is a finding.
- **The `description`, `keywords` and marketplace entry** describe what ships after this change. A
  capability they name that the diff removes, or one the diff adds that they omit, is a finding.

Field semantics:
[plugin manifest reference, user configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration).

## Bulk-call cost

A field, flag or limit added to a call that fetches many items costs the server that work for each
item. Weigh it at the limit the code at head sets, or at the service's maximum when the code sets
none, never at the count an author's run happened to fetch, against the job's time budget and the
service's timeout. A cost that can exceed either one at that limit is a confirmed defect on this
head, not a speculative one: report it, naming the limit, the work per item and the budget or
timeout it exceeds.
