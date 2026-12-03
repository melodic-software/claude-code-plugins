# Synced copies

A pull request from an App `merge.synced-copy.apps` lists, opened from `merge.synced-copy.branch` in
this repository, merges on `ci-status` alone. pr-verify does not judge it
(`merge-holds.mjs` `syncedCopy`), `ci-status` requires no pr-verify pass and no review lane for it,
and the pr-merge lane reads no verdict or risk score for it (`babysit_merge_policy.synced_copy`).
The content was reviewed once, where it is written: the `melodic-standards-sync[bot]` App opens
`chore/standards-sync` from `melodic-software/standards`, and the managed-files guard in the
required Check Plugins job runs its sync mode on that pull request, failing it unless its files are
exactly what the standards sync manifest produces at standards `main`. The pr-merge lane keeps an
App only when the base and the default branch head both list it. Deleting the key restores every
hold.
