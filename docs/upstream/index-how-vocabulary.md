# Upstream source: index-how/vocabulary

Record of [index-how/vocabulary](https://github.com/index-how/vocabulary), the public repository
behind <https://index.how/to/articulate>, a list of design and interface terms. The terms in
[`/user-interface:glossary`](../../plugins/user-interface/skills/glossary/SKILL.md) are recorded in
[`aiforui-course.md`](aiforui-course.md), "Vocabulary". This repository is a second place to
recheck part of them without a login. Provenance lives here and in plugin changelog fragments, never
in skill files.

**Last audited upstream state:** `index-how/vocabulary@b2d53205a03a6538c394b22f28ea175fdbfb97e3` under `skills/` (committed 2026-06-09T21:07:25Z, the repository's only commit; no license file, tags or releases).

**Coverage.** At the pin, the index file lists 188 entries in 12 categories, 187 of them different
("Empty state" appears twice), and the definitions file holds 161 entries for 160 different terms.
Only those 160 can be rechecked here: 28 names in the index have no definition, and one defined term
is missing from the index. The page at index.how shows 188 terms, part of the 244 the course page
holds, so the course page stays the source for the rest.

- **Pointer**: when re-auditing a row, fetch the compare view of upstream against the pin live:
  <https://github.com/index-how/vocabulary/compare/b2d53205a03a6538c394b22f28ea175fdbfb97e3...main>.
- **As of**: the 40-hex pin above stands in for the as-of date. The commit fixes exactly what
  was read, and this page's git history records when.
- **Recheck trigger**: a change, between the pinned commit and upstream HEAD, to a path a row we
  took or rejected something from links, a unit removed or added under the scope: re-audit the
  affected rows. `scripts/check-upstream-drift.sh` detects these, and the weekly drift issue for
  this upstream lists them
  ([upstream-drift convention, "Pinned git upstreams"](../contracts/upstream-drift/README.md#pinned-git-upstreams)).
- **Re-pin procedure**: re-auditing the affected rows moves the pin and records the outcome per row,
  as [When a trigger fires](../contracts/upstream-drift/README.md#when-a-trigger-fires) requires:
  diff each flagged path against the pin, update the rows below and the shipped text they name,
  move the pin on the marker line and in every upstream link, and run
  `scripts/check-upstream-drift.sh --links` on this page.

## Attribution table

Each upstream link is at the pin.

| Upstream path | Ours | Relation | Taken / rejected |
|---|---|---|---|
| [`skills/vocabulary/vocabulary.md`](https://github.com/index-how/vocabulary/blob/b2d53205a03a6538c394b22f28ea175fdbfb97e3/skills/vocabulary/vocabulary.md) | `user-interface` `skills/glossary/reference/` | Recheck source | **Taken:** nothing directly; a changed definition here prompts a look at the matching glossary entry. **Rejected:** the page's tagline, which promotes the list and defines no term. |
| [`skills/vocabulary/terms-index.md`](https://github.com/index-how/vocabulary/blob/b2d53205a03a6538c394b22f28ea175fdbfb97e3/skills/vocabulary/terms-index.md) | `user-interface` `skills/glossary/reference/` | Recheck source | **Taken:** nothing directly; a name added or removed here prompts a check for a missing glossary entry. |
| [`skills/vocabulary/SKILL.md`](https://github.com/index-how/vocabulary/blob/b2d53205a03a6538c394b22f28ea175fdbfb97e3/skills/vocabulary/SKILL.md) | `/user-interface:glossary` | Already covered | **Already covered:** finding a word from a loose description, and the line between near-synonyms. **Rejected:** a second glossary skill, and its instruction to quote its definitions: our glossary quotes its own entries, which are edited where research disagrees. |
