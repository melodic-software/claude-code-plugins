# dlss5: the refetch action

1. Run `-Verb refetch`, without `-StaleDays`. It checks both forks' releases, the `renodx-dlss5`
   releases, upstream OptiScaler's latest release, Neural Rendering pull requests #1116 and #1158,
   the local driver, the published driver, and the runtime DLL's version, then prints JSON and
   merges it into `cache\upstream.json` in the data directory. An item with `error` set was not
   checked this run: its `found` is the previous value, so report it as unchecked, never as
   unchanged. `pinAdvice` names each fork whose newest stable release is newer than its pin; a
   prerelease never produces advice. Relay it: a new pin is a plugin release. `gh` is the only tool
   it needs that setup does not.
2. Read the page-backed item `refetch` cannot: NVIDIA's GeForce news for new native DLSS 5 titles
   (the command is in `reference/upstream-watch.md`). For each game row in the ledger, rerun `assess`
   on its exe dir, because a publisher can add anti-cheat after an apply, and compare the
   anti-cheat status and signals with the row. Check the row's preset `recheck` trigger against
   what changed.
3. Diff everything against the ledger's Upstream watch table. Edit only the rows that changed and
   their Checked dates. A run where nothing changed is reported as a no-change run.
4. For each change, say what it means using the "What a change means" table in
   `reference/upstream-watch.md`. A new pin is a plugin release, never an edit to the installed
   script. A game with an anti-cheat signal its ledger row does not record: show it and
   recommend `remove`. A preset whose
   `recheck` trigger fired: re-read its sources, then update the local preset, or suggest an issue
   for a shipped one.
5. Done when every changed row carries today's Checked date and each change has its meaning
   stated, or the run is reported as a no-change run.
