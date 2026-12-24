# Probe: which models already get the lean system prompt

The `simple-system-prompt` lever measures zero on a model that is already lean. This probe explains
that zero.

## Decision

The audit measures on the consumer's session model and reports the delta; it does not branch
advice on model. This probe only explains a zero, so a stale reading here mislabels a zero's cause
and never changes a recommendation.

## Probe

Read the selector and the model capability table from the installed binary:

```bash
B="$(perl -MCwd -e 'print Cwd::abs_path(shift)' "$(command -v claude)")"
grep -ao 'function [A-Za-z_$]*([a-z]){let [a-z]=[A-Za-z_$]*([a-z]),[a-z]=[A-Za-z_$]*([a-z],"lean_prompt",[a-z]);.\{0,400\}' "$B"
perl -0777 -ne 'for (split /\{id:"/) { next unless /^(claude-[a-z0-9-]+)",family:.*?capabilities:\[([^\]]*)\]/s;
  print "$1 ", ($2 =~ /"lean_prompt"/ ? "lean_prompt" : "-"), "\n" }' "$B" | sort -u
```

The first command prints the selector function; the second lists every model in the capability
table and whether its capability list carries `lean_prompt`. When the first command prints nothing,
the selector changed shape and the probe needs a new pattern.

A session model that the table does not list, such as a gateway or deployment name, is an unrecognized
name and gets the shorter prompt, so its zero has the same cause
([changelog](https://code.claude.com/docs/en/changelog)).

## What we saw

On the release probed on 2026-10-10, the selector read a model's `lean_prompt` capability first.
Rerun the probe on the installed binary for the models of that release.

What Claude Code documents about the default and about
`CLAUDE_CODE_SIMPLE_SYSTEM_PROMPT=0` is in the
[environment variables reference](https://code.claude.com/docs/en/env-vars).
