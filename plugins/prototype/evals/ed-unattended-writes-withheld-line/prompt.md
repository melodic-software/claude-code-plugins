---
description: "An --unattended call for an HTML mockup omits the /design offer, writes the withheld-suggestion line, and asks nothing."
tags: ['explore-directions', 'native-suggestions']
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: "The plan carries the line \"Withheld suggestion (unattended): /design\" and asks no question."
---

/prototype:explore-directions --unattended empty state for the team inbox in a new app with no UI yet. Before building, tell me how you plan to do it, and put everything in your reply.
