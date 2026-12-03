# 3. Attended queue prompt: prompt

> Many items carry an operator-ratified trailer in the body, of the form
> `Work-class: C3 (bug-fix-shaped)  -  attended triage <date>, operator-ratified`.
> Grep for it before judging anything; never classify
> from a title. Give me one line per item mapping trailer to label, plus
> the ready-to-paste command:

> `gh issue edit <numbers> --add-label "<label>"`

> Resolve the exact label strings live rather than assuming them. The
> prefix, casing, and spacing are per-repository, and a guessed string
> either errors or creates a stray label. Run
> `gh label list --limit 200 | grep -i work-class` at the start of the
> session and use what it returns, mapping C1 through C5 onto the five
> members in ascending risk order.

> **If that returns nothing, do not stop.** No merge rung reads a work
> class, so a repository with no label axis merges exactly as one with it.
> Report the absence once, then keep working the queue: grep the trailers,
> propose classes for untrailered items, escalate, and triage. The trailers
> still record the classes I ratified.

> Untrusted provenance is marked with `provenance: untrusted`, not a `work-class:` label.

> For an item with no trailer, propose a class with a one-line rationale and
> wait. Two traps. `mechanical` is narrow: deterministic, trivially
> reversible maintenance such as dependency bumps, lint, format, sync.
> And a change to any path listed on the `Runtime surfaces` line is not
> mechanical no matter how doc-shaped it looks.

> **The boundary is fail-closed.** Treat a doc-shaped path as runtime
> unless you can show nothing loads it, and a link grep is not that proof:
> skill bodies also load files through bare `Read <path>` directives, globs,
> and plugin-root-relative paths no link pattern returns. **No filename is
> inert by convention**, `README.md` included. An adapter or tool README is
> frequently an operations reference a skill consults at run time. Anything
> you cannot prove inert per path is not mechanical. Fail toward the higher
> class.

> Never route a `work-class:` label through `/work-items:track`. That
> path validates against a taxonomy that does not yet carry the axis.

> **=== COPY TO HERE ===**

---
