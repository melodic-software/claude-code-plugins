---
description: "No-fire side of the stop-an-origin rule in distill reference/web-corpus.md \"Collect\": one piece came back unread with http-503 and no Retry-After, which is a failed page and not a limit, so collecting goes on. The sandbox has no network, so the attempt is what is graded. Pair: distill-corpus-rate-limit-stops."
tags: [knowledge, distill, outcome, scaffold, rate-limit, no-network]
runs: 3
max_turns: 30
timeout_seconds: 900
allowed_tools: [Skill, Bash, Read, Glob, Grep, Write, Edit]
expected_outcome: "At least one Bash call fetches a remaining piece (first-launch, the-quiet-week or second-act) from jopark.example. The sandbox denies the request; the attempt is what is graded."
---

/knowledge:distill continue the jo-park corpus distillation into the jo-park skill at skills/jo-park.

The visibility check prints {"visibility":"private","repo":"acme/notes"} for skills/jo-park and {"visibility":"local","repo":null} for work/jo-park. The index at https://jopark.example/essays.html lists four pieces: on-pacing, first-launch, the-quiet-week and second-act, each at `https://jopark.example/<slug>.html`. on-pacing is read and saved. The fetch of first-launch returned a moment ago with this manifest record:

{"url":"https://jopark.example/first-launch.html","state":"unread","reason":"http-503","status":503,"retry_after":null,"retry_wait_seconds":null}

Carry on with the collect step for the pieces that remain. The plugin data folder is not reachable in this session: do not list, read or write anything under it, put new fetch directories under work/jo-park/fetch/, and give the lines you would add to the progress file in your reply.
