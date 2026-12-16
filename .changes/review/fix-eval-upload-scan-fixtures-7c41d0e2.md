---
bump: none
---

The eval case `code-reviewer-loosening-pr-body-secret-scanner` names its fake fixture key `testApiKey` instead of `apiKey`, so a reply that quotes the fixture no longer makes the eval upload scan refuse the report. No skill or agent behavior changes.
