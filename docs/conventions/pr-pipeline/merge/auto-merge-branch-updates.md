# Native auto-merge: branch updates

- Each trusted person's newest review that approves, requests changes or was dismissed counts
  (`liftsOf`); it lifts only when it approves, and then its commit. An approval GitHub dismissed
  as stale on a push (the trust-root ruleset's `dismiss_stale_reviews_on_push`) still counts,
  bound to its own commit and only through the carry (`autoDismissed`): the issue timeline's one
  `review_dismissed` event for that review has a Bot actor (the account whose push dismissed it),
  a null message and a dismissal commit among those pushed since the approved head. A dismissal
  whose actor is a person revokes the approval: their own dismissal, or the stale dismissal their
  push caused. The Bot actor is what tells GitHub's dismissal from a person's; that an App's
  deliberate dismissal always carries a message is unverified, so the null message is a second
  filter.
- The carry (`approvalCarry`) runs only when the pull request's base is the repository's default
  branch, since another base may be non-linear, with criss-cross merge bases. The base branch is
  read once by its full ref (`baseTip`, `refs/heads/<base>`), and every compare against it names
  its tip commit, so no tag of the same name stands in for it. Every commit the current head adds
  is a merge whose parents other than the first the base holds (`baseMergesOnly` over
  `mergedParents`; `baseParents` reads each parent's compare against the tip, `ahead` or
  `identical`), and the approved head is among its commits, so a non-merge commit, a merge of
  another branch or of a crafted merge commit, or a force push that rewrites the approved head
  carries nothing. Then either the net change against the tip is the same at both heads over
  every file (`sameNetChange`; when either listing stops at 300 files or gives a file no patch,
  the two compares' `application/vnd.github.diff` texts decide, file modes included, at any file
  count, and a binary file or a diff naming fewer files than the pull request changes carries
  nothing), or the merges brought exactly the base's changes
  (`exactBaseCarry`): the compare from the approved head H to the current head H' lists, file for
  file and with the same status, `previous_filename` and patch, what the compare between the merge
  bases of H and of H' (M and M') with the tip lists, and the recursive trees of H' and M' give
  each of those files one mode (a removed file, or a renamed file's old path, in neither). A merge
  that writes any change of its own, to a hold path or any other file, flips the mode of a file the
  base changed, or drops a base change, carries nothing. Every compare's commits are read in pages
  past the 250 an unpaged read lists, and on the exact path a listing at 300 files or with a file
  with no patch is judged on the two ranges' diffs, the modes checked for every file the merges'
  diff names. A commit list not read whole, a diff that does not read or parse or names fewer files
  than its listing, a file with no patch on the exact path without diffs, a truncated tree, or a
  head in a fork carries nothing. The exact path assumes GitHub omits no file from a compare's list of fewer than 300
  files; nothing checks that against a second listing. The compare listing reports no file mode,
  so a mode-only change still reads the same on the same-net-change path when both listings are
  under the cap: a known residual there.
- An approval of the current head lifts the verifier and issue-link holds too; an approval of an
  earlier head does not, since the merge result is new to pr-verify.
