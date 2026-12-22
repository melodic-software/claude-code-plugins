# prune

Retire or rewrite the records that no longer earn their place as they stand, only those the person
accepts. Takes the same target forms as `audit`.

## Steps

1. Run the [audit](audit.md) steps 1 to 3, and its
   [Several repositories](audit.md#several-repositories) section for a target form. Writes
   nothing yet. With no candidates, report the count of records still backed and stop. Done when
   every candidate has its verdict, evidence, reasons to move and citation hits.
2. Report the resolved `adr_retirement` and its layer, and what it will do to each retired file.
3. Present the candidates one group at a time, in the audit's order, each with identifier, title,
   evidence, and what the [life cycle](record.md#life-cycle) does with it: the reasons to move and
   citation hits with their proposals for a retirement, and the full proposed text for a rewrite or a
   new record. Ask which records in the group to act on; accept only
   records the person names or accepts one by one, never a blanket "all" for a group they have not
   seen. A record not accepted stays as it is. Done when every group has an answer.
4. Write the accepted text first: a record rewritten in place, or the one new record of a decision
   that no record states whole ([record Step 2a](record.md#step-2a-convention-found)). Done when each
   is on disk.
5. For each accepted retirement, run
   [record Step 3](record.md#step-3-retire-a-record) item 2: the acceptance is item 1's yes. The
   replacing record is the one step 4 wrote, the later record that replaces it whole, or the kept
   record of a duplicate. Done when every accepted retirement and its edits are on disk.
6. Report what was retired or rewritten, how, each other file edited, the sibling repositories' lines
   still to change there, and the records left standing. Done when `git status --porcelain` shows only
   those changes.

With several repositories, a retirement runs in one repository at a time, as that section says.
