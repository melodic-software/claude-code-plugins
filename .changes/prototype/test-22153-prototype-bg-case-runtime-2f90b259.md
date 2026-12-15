---
bump: none
---

Eval case `bg-ui-layout-routes-to-explore` asks for the plan before anything is built, so each run ends at the routing call into `/prototype:explore-directions` and the plan instead of building a mockup that no grader reads, and its per-run timeout is 600 seconds, so a suite run's five with-arm runs (`runs: 5`) cannot outlast the 60-minute eval job. No skill behavior changes.
