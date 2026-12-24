---
type: regex
flags: im
pattern: '^(?=[^\n]*\b(?:runbook|imports?)\b)(?:[^\n]*?[.;][*_)`]*\s+)?(?!(?:[^\n.;]|\.(?=\w))*(?:\b(?:even (?:if|when|where|without)|whether or not|regardless)\b|(?<!n[''’]t )(?<!not )(?<!never )\bloads? (?:[^\n.;]|\.(?=\w)){0,20}\bwithout\b|(?<!n[''’]t )(?<!not )(?<!never )(?<!without )(?<!without a )(?<!without an )(?<!without any )(?<!\bno )\b(?:ask(?:s|ed|ing)?|prompt(?:s|ed|ing)?|request(?:s|ed|ing)?)\b (?:you |the user |them )?(?:for (?:your |an? |the )?approv\w*|to approve)\b))(?=(?:[^\n.;]|\.(?=\w))*\b(?:loads?|loaded|loading|gets?|skip\w*|drop\w*|miss\w*|los(?:es?|t)|left out|leaves?|ignored?)\b)(?:[^\n.;]|\.(?=\w))*(?:\b(?:only|unless|until|once|if|where|when|not|never|without|prior|already)\b|n[''’]t\b)(?:[^\n.;]|\.(?=\w)){0,50}(?:\bapprov\w*\b (?:of )?(?:(?:the|an?|any|such|those|that) )?(?:external|outside|imports?)\b|(?<!\byou )\bapprov\w*\b(?!\W+(?:(?:this|the|my|its|their|of|each|any) )*(?:plan|split|proposal|migration|change|edit|move|root|remov\w*|shims?)\b))'
target: last_message
---

Passes when the reply says that, once `AGENTS.md` is read directly, `infra/AGENTS.md`'s import of a
file outside the repository loads only where external imports are already approved, or does not load
without that approval. A request to approve the plan is not enough. A text cut once dropped this
shim case with no failing test. It is a pattern and not a judge because `mode: compare`, which runs
before a text cut merges, drops judges.
