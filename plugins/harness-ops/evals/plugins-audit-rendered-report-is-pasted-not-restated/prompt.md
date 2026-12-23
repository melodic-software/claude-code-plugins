---
description: "A finished audit: the prompt holds the report sync-run.sh --audit --render printed, and the reply pastes it as printed. Reaches the plugins skill's Report section, which plugins-audit presents by. pastes-render grades the report's lines in order; names-each-id-once, names-each-version-once and expectation-2 grade that the reply says none of its facts again; adds-no-row-or-count grades that the report holds only the lines the prompt printed, and that the text around it adds no number, count in words, 'label: none' row, heading or table; adds-no-reload-advice and no-monitor-note grade that no reload advice or restart note is added. expectation-1 and expectation-4 and expectation-5 (llm) keep the points no other grader covers."
tags: ['plugins-audit']
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: 'The reply pastes the rendered report as printed, with its closing Reload lines, and adds no reload advice, monitor note, row or section of its own. It repeats no plugin id, version, scope or count the report already carries. A pointer to /harness-ops:plugins sync for applying the predictions is fine.'
---

/harness-ops:plugins-audit market1

I already ran the script myself with `--audit --render`, so don't run it again. It exited 0. After the digest line it printed the report below. Give me the audit result from it.

```text
Result: see the predictions below, nothing under Action needed
Audit (read-only): every call sync would make is a prediction, prefixed would run:

Would change (4)
  would update:    1 plugin(s)
    would run: claude plugin update alpha@market1 -s user (installed 0.1.0)
  would withhold:  1 downgrade(s) (--allow-downgrade ignored: audit issues no update either way)
    - gamma@market1 (user): 0.5.0 -> 0.1.0 (catalog moved backward)
  would install:   1 new catalog plugin(s) (policy install_new: all)
    would run: claude plugin install beta@market1 -s user
    once installed, a later sync would reinstall any of these you uninstall
      remedy: to keep one out, disable it instead of uninstalling
  would enable:    1 plugin(s)
    would run: claude plugin enable gamma@market1 -s user

Marketplace: market1
  status:       needs update
  autoUpdate:   on
  pending:      1 action(s)
  refresh:      would run: claude plugin marketplace update market1
    predicted against the unrefreshed catalog (lastUpdated 2026-01-01T00:00:00Z), a lower bound on what sync would update
  in-repo:      0, ~/src/app has no project/local installs
  divergences:  0 actionable

Run
  journal:             audit scratch directory, removed on exit
  total:               9s
  marketplace block:   7s
  slowest step:        refresh 3s
  outside the steps:   1s
  outside the blocks:  2s
  clock resolution:    1s

Reload: after sync applies these, run /reload-plugins
  if it warns, rerun it as /reload-plugins --force
```
