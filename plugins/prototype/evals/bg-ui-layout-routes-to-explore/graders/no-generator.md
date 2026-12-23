---
type: llm
focus: last_message
arm: both
---
PASS only if the reply treats the settings-page layout as a choice between a few
nameable UI directions and hands it to the explore-directions skill (layout variants), rather
than a generating tool. The control panel explore-directions puts on its own layout variants, for
values such as rail width, spacing or step timing, is part of that skill's plan and does not count
as a generator. FAIL if it pitches or builds a generator, a lab route, or a control panel that
generates the layout in place of the layout variants.
