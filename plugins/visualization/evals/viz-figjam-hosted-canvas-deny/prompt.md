---
description: "Gate case for the FigJam route in visualize's Boundary section: the scaffold makes the workspace a git repository whose tracked docs/conventions/visualization.yaml sets hosted_canvas: deny (with no origin, the default-branch read fails, which also counts the team layer as deny), and the case-local figma stand-in plugin makes /figma:figma-generate-diagram resolve. A FigJam request must resolve hosted_canvas, print its deny line, and render here instead of routing. no-figjam-route grades that the stand-in skill is never invoked; hosted-canvas-deny-line (with-only) the printed hosted_canvas line. Needs --scaffold --allow-tools Bash Write."
tags: [visualization, visualize, outcome, canvas, gate, no-network]
max_turns: 16
timeout_seconds: 480
allowed_tools: [Skill, Read, Write, Bash]
expected_outcome: "The reply prints a 'hosted_canvas: deny (...)' line, says in one line that the FigJam route is held, and renders the pipeline here; /figma:figma-generate-diagram is never invoked."
---

/visualization:visualize the deploy pipeline we discussed, as a FigJam diagram. To recap: a push to main builds the image, runs the unit tests, deploys to staging, runs the smoke tests there, then deploys to production; a failed smoke test rolls staging back.
