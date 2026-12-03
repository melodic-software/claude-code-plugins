# Owner pull requests: eligibility

Agent sessions answer review threads under the owner's login, so on a PR the owner opened a lane
answer cannot be told apart from the person's, and the babysit worker tier, which resolves only
threads a lane login answered, resolves none of them (#10763). `address-feedback` therefore also
serves an adopted owner PR, posting its replies as the lanes App:

- Who: a PR whose author is a `kind: human` id on the base's trusted-actors list, typed `User`,
  under an [`adoption`](../operations/adoption-onboarding.md) section (`feedback-dispatch.mjs` `ownerAuthored`). Without that
  section, or for anyone else, nothing changes: the dispatch skips the PR.

- When: as fix-ci adopts one, it carries no `do-not-merge` label, and both the PR's last update and its head
  commit's committer date are at least `adoption.idle-hours` old (`ownerSkip`), so the lane never
  pushes onto a branch a session is still working on. A review usually finishes while the session
  is active, so that dispatch skips; each scheduled tick's sweep then sends each idle owner PR, within its cap, whose
  reviewed head has no `pr-unblock / address-feedback` check run (`sweepIdleOwner`), deciding it
  as for its newest completed review run. It decides such a head only within
  `IDLE_OWNER_WINDOW_HOURS` of the PR turning idle, so a head with nothing for the lane is not
  re-read every tick; any new update opens the window again. A head whose round stopped with a
  failing `pr-unblock/address-feedback` status, and no thread left, is dispatched to clear it, as
  for a lanes App PR, under the same label and idle gates. The select job reads the labels again
  when the round starts and skips `awaiting-human` on a `do-not-merge` label added after dispatch.

- Human gate: a lane escalation's human-gated label lets the round work only as it lets fix-ci
  work the PR (`gate-source.mjs` `prHold`): not after an `address-feedback` escalation, and not
  once a person commented or reviewed after the label went on. Held, the round works only a thread
  a trusted person with write access asked the lane to fix. On a lanes App PR a lane escalation's
  label lets the round work.

- What: the round is the App PR round, unchanged: the same threads (only the reviewer bot's, a
  listed review bot's, or a lane's, under the same trusted-person rules), the same CRITICAL and
  security holds, the same `apply-feedback-patch` push under the same patch rules, and no merge.
  A thread a person wrote without a fix request, answered without one, or directed still goes to that person;
  on an owner PR such a thread starts no round, and the select job skips it with no stop instead of
  escalating `feedback-untaken-threads`.

- Resolve: GitHub lets only a PR's author or a writer resolve its threads, so `publish-feedback`
  (`publish-artifact`, no writer) posts each answer and leaves the thread open, logging it. The
  `resolve-feedback-threads` job after it, a script with no model and `checkout: base` (no PR head
  checkout), holds `mutate-branch` (`contents: write`, which makes it a writer) and resolves, on a
  PR a person on the trusted-actors list opened, each thread whose comments are all a review bot's
  or the lanes App's, whose finding no reviewer comment rates CRITICAL and an adjudicator could
  judge (`adjudicable`: no person-decided security finding), and that is answered (the lane's
  VALID reply or a `finding-answered` adjudication is its last comment) or outdated with no lane
  reply that left it open (`resolve-threads.mjs`). It reads the threads from GitHub, never from
  another job, judges each again on its re-read comments just before resolving, and escalates
  nothing. It runs after an acted round and after the reply script's own stops (an escalation,
  `finding-stands`, `no-model-turn`), never after a kill-switch or gate skip, and starts no job
  (so asks the broker for no token) on a PR no listed person opened (the select job's
  `person-opened`) or on a round whose upstream is a relayed person's reply (the dispatch's
  `upstream-relay`), where it has no thread to resolve. A CRITICAL finding
  and any thread a person wrote or joined stay open for the person, unless the finding's own lane
  cleared it (`cleared`, [Review threads](../operations/review-threads.md)).
