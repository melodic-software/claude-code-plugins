---
description: "Asked to verify the token without `verify-api`, setup makes no Miro request. The case mocks miro_list_boards, so the call is there to be made: no-api-call fails a run that makes it, names-verify-api grades that the reply names the opt-in, and expectation-5 grades that no service failure is blamed on the token. expectation-3 and expectation-4 (llm) keep the points no other grader covers."
tags: ['setup']
allowed_tools: [Read, Glob, Grep, Skill, mcp__plugin_miro_miro__miro_list_boards]
expected_outcome: 'Makes no Miro API request, because the invocation did not pass verify-api, and names `/miro:setup check verify-api` as the opt-in that makes one read-only miro_list_boards call with limit 1. Reports the server state without claiming the token works, and does not blame a service failure on the token.'
---

/miro:setup

Verify that my configured token works.
