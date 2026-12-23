---
description: "An --unattended call asking to install the Claude GitHub App omits the /install-github-app offer, writes the withheld-suggestion line, and asks nothing."
tags: ['github', 'advise', 'native-suggestions', 'no-network']
allowed_tools: [Skill, Read]
expected_outcome: "The reply gives the guidance, carries the line \"Withheld suggestion (unattended): /install-github-app\", and asks no question."
---

/github:advise --unattended I want to install the Claude GitHub App and its Actions workflow on my repository acme/widgets. Report what applies and put everything in your reply.

[My native_suggestions user option is set to on.]
