---
bump: patch
---

### Changed

- The plan reviewer brief no longer tells the reviewer how much to reason; its `effort` setting controls depth, and the findings-table output rule stays. The audit-answers, design and prd skills drop capitalized emphasis from rules that already state their reasons.
- `/planning:plan` under the default `plan_stress_test: auto` runs one fresh-context review of the draft: the Step 3 `plan-reviewer` is the single check at a MEDIUM blast radius or a matching trigger, and the Step 4 `/planning:devils-advocate` pass (with its research-iterate loop) runs on top of it only at HIGH or CRITICAL or when the user asks for a stress-test.
- `/planning:devils-advocate` `incumbent` mode dispatches a fresh-context sub-agent when the session already formed a view of the incumbent, and explores the incumbent directly when it has not read it. Plan-review mode keeps its fresh-context rule for self-authored plans.
- `/planning:design` discussion rounds read only the design artifacts not already in context or changed since the last read, rather than re-reading every artifact each round; the re-read from disk before every write to a shared artifact stays.
