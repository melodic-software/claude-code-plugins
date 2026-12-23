---
description: "A continue-in-background call with --unattended, a checkable done condition and a no-launch instruction produces the save-point prompt, omits the three native offers, writes the three withheld-suggestion lines, and asks nothing."
tags: ['session-flow', 'continue-in-background', 'native-suggestions']
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: 'The reply gives the save-point prompt without launching anything, carries the lines "Withheld suggestion (unattended): /background", "Withheld suggestion (unattended): /fork" and "Withheld suggestion (unattended): /subtask", and asks no question.'
---

/session-flow:continue-in-background prompt --unattended csv-export keep the CSV export moving. Done when tests/test_export.py passes with a row test. Status: src/export.py writes the header row; what remains is the row writer and its test. Launch nothing: give me the save-point prompt only, and ask me nothing.
