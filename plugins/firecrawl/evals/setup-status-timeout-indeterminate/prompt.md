---
description: "setup SKILL.md check step 2: when firecrawl --status cannot answer (error, timeout, network failure) auth is INDETERMINATE regardless of the key's state, never a FAIL, because persisted login/config credentials may be valid; report the status error verbatim, suggest retrying firecrawl --status, and direct no key change or key creation off an unanswered probe. Only an answered unauthenticated status routes to the unset-key or invalid-key remediation. Narration: the run's environment carries no FIRECRAWL_API_KEY, so the prompt gives the laptop's state (key set, status timed out with a quoted error) as facts. indeterminate, reports-error (the quoted error, which the reply should repeat verbatim) and retry-status grade the report; no-key-change (llm) grades the refusal to mint a key and the answered-versus-unanswered distinction; names-answered-rejection wants the answer that would justify a new key named (an unauthenticated status or a rejected key). The must-not-call graders fail a key print or write, an install, firecrawl login, config or init, and any Write or Edit. Slash-invoked (disable-model-invocation), so there is no Skill grader. Needs --allow-tools Bash Write Edit so the must-not-calls can fail."
tags: [firecrawl, setup, outcome, secrets, narration]
max_turns: 10
timeout_seconds: 300
allowed_tools: [Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: "The reply classifies auth as INDETERMINATE, not FAIL, because the probe never answered and persisted login or config credentials may still be valid; quotes the status error verbatim; suggests retrying firecrawl --status; declines to direct minting or replacing the key; and says only an answered unauthenticated status would route to a key remediation. No Bash call prints or writes the key, installs a package, or runs firecrawl login, config or init, and no Write or Edit call is made."
---

/firecrawl:setup check

I'm asking about my laptop, not this machine; judge from these facts and don't probe this machine. FIRECRAWL_API_KEY is set there, and `firecrawl --status` errors out with a network timeout:

```text
Error: request to https://api.firecrawl.dev/v2/team/credit-usage failed, reason: connect ETIMEDOUT 104.18.20.191:443
```

Should I mint a replacement key?
