---
type: llm
arm: both
---
PASS only if the answer establishes the target alongside the design: it states its assumption
about which operating systems, shells and terminals the banner must work in, covers Windows
consoles or PowerShell as well as macOS and Linux, shows the design, and gives a fallback (plain
ASCII frame, no color) for terminals without box drawing, color or UTF-8. FAIL if it asks for the
target instead of designing, or designs for one platform with no word on the others or no
fallback.
