---
bump: patch
---

### Fixed

- Commands in zsh syntax are judged by the words zsh makes of them, not refused for their form. Split variables (`${=x}`), parameter flags, glob qualifiers and groups, `print`, here-documents beside zsh words, and decimal arithmetic no longer stop a command ([#23871](https://github.com/melodic-software/claude-code-plugins/issues/23871), [#23875](https://github.com/melodic-software/claude-code-plugins/issues/23875)).
- Every guard now sees the words of a split variable, an array, `$@`, a function's arguments, a loop item and the text of `eval` (standalone text without carrying outer variable bindings into single-quoted `eval`), `trap` or an alias, in bash and in zsh. `x='push --force'; git $x` is refused in bash, and `git ${=x}` in zsh.
- `xargs git push --force`, `noglob git …`, `repeat 3 git …` and `=git …` are judged as the git command they run.
- `$t --config …` is no longer read as git when the command sets `t` to another program ([#24037](https://github.com/melodic-software/claude-code-plugins/issues/24037)).
