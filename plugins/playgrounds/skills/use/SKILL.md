---
description: "Invoke Anthropic's upstream playground plugin for interactive HTML explorers (controls balancing parameters, prompt to paste back), or emit install commands; this wrapper generates nothing. Use when: 'make me a playground', 'interactive explorer for X', 'install the playground plugin'. Not for UI mockups: /prototype:explore-directions. Not for conversation visuals: /visualization:visualize."
argument-hint: "[what to explore]"
user-invocable: true
disable-model-invocation: false
metadata:
  workflow-stage: anytime
  summary: Route playground requests to the first-party plugin and deliver the page
---

# Use playgrounds

Send a request for an interactive explorer to Anthropic's `playground` skill and get the page to the
user. Never build a playground here: templates, generation and the page's design belong to the
upstream skill.

1. **Invoke** `playground:playground` with the Skill tool and the user's brief as stated. Always use
   that namespaced form: a local skill can hold the bare name `playground`, so when the listing shows
   one that builds something else, tell the user and never invoke it. Put styles the user does not want
   (italic accent words, pill-shaped buttons) in the brief; a general "less generic" only swaps one
   default for another.
2. **When it is not installed**, print `/plugin install playground@claude-plugins-official` and stop.
   When organization policy blocks the install, say so; there is no workaround to offer.
3. **Deliver the page.** On a desktop with a local browser the upstream skill opens it. Elsewhere take
   the first that works:
   1. When the session can publish an Artifact, offer to publish the page, so the user gets a link. Say
      it runs in the artifact sandbox, and confirm its copy-prompt button works there.
   2. Send the HTML file with a file-sending tool.
   3. Report the file's absolute path and say how to open it.

The plugin's `medium` option is `${user_config.medium}`. `terminal` or `file`: never offer to publish.
`artifact` or `hosted`: make the publish offer first, even on a desktop. Anything else, or an
unexpanded token: the order above.

Before a playground takes input the user did not write, or is shared, read
[`context/consumer-notes.md`](context/consumer-notes.md) and pass on what applies: the template puts
highlighted text into `innerHTML` without escaping it.

## Boundary

- The best visual form for what is in the conversation: `/visualization:visualize` (if enabled).
- Throwaway variants of the project's own UI: `/prototype:explore-directions` (if enabled).
- A visual that prompting has missed and that must be saved in the project: `/prototype:build-generator`
  (if enabled), which the person runs.
