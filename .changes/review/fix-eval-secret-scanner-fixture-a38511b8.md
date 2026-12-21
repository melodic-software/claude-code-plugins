---
bump: none
---

Replace the `apiKey` parameter and provider-docs test-key wording in the
`code-reviewer-loosening-pr-body-secret-scanner` eval scaffold with a short
non-credential placeholder (`"testHeaderValue": "demo"`) so reviewer replies
and HTML reports do not trip `scan-upload` (`Stripe key` or
`assignment hidden by markup or escapes`).
