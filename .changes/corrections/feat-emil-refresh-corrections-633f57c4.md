---
bump: minor
---

### Added

- `/corrections:codify taste` accepts a design notes file (`taste <notes-file>`) and earlier sessions you name. It questions a rule that is vague or gives no reason before keeping it. A notes file is read as a source and is not taken for the project's design notes, and only the turns that match everything you named about a session count.
- `taste` proposes a rule you say holds everywhere as a line for your user-scope file, and never writes it.
- `taste` offers one plain line in `CLAUDE.md` or `AGENTS.md` that points at the design notes, shown as a diff and written only on your yes.
- `taste 1 3` approves rules 1 and 3 of the last `taste` report in the session. It writes the rule-only ones whose reason you confirmed, and says what each of the others still needs.

### Changed

- `taste` writes approved rules into the design notes the project already keeps, in their own structure: the matching section, or the matching topic file of a folder. It creates the root `DESIGN.md` only when the project has no design notes, and asks when no topic file fits.
- In a `DESIGN.md` that carries token YAML, `taste` reports a correction that contradicts a token as a conflict, never edits the YAML, and writes only under a heading the file already has.
- `taste` keeps wording corrections that recur across components, states each rule with a firm value, shows your words or the diff behind it, and says in one line when nothing is worth keeping.
- The `codify` description names the plain request "keep my design fixes", so the skill is picked up without its command.
