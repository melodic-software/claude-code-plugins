# Where shfmt's parse differs from bash's

The guards' command reader, `hook::bash_parse_segments` (`lib/hook-bash-parse.sh`), reads a command
from `shfmt -ln bash --to-json`. This page lists each form where that parse differs from what bash
does with the same text, as measured against bash 5 with extglob off and on, and shfmt v3.14.1.
`lib/hook-utils-shfmt.test.sh` runs every row.

- **handled**: the reader hands the guard the command bash runs.
- **refused**: shfmt rejects the text, so the guard denies the call (exit 2). Nothing runs. The
  message names the cause: shfmt or jq missing, the 5 s bound, or shfmt's own syntax error line,
  plus the reason a cloud session's shfmt install failed when there is one.

## Extglob

Every extglob form is refused, except a zsh glob qualifier ([Zsh](#zsh)): any command whose parse holds `@(…)`, `!(…)`, `+(…)`, `*(…)`,
`?(…)` or `f@()`, whatever its text and wherever it sits. The reason names it: "an extglob
pattern, which shfmt and bash do not read the same way".

Why: shfmt always parses extglob on and keeps a pattern as one literal, ending it at a `)` that
bash reads as part of a quote, a `${…}` or a `$[…]`. Bash's default in `bash -c` is extglob off,
where the same text is commands (`!(cmd)` is a negated subshell), and the command string cannot say
which mode applies. Re-reading patterns and the extglob-off text was found to let a command through
seven different ways, so the reader does not read them.

| Form | Bash | shfmt | Status |
|---|---|---|---|
| `!(x)#; cmd`, `!(cmd)`, `ls !(*.md)`, `[[ $x == !(y) ]]` | depends on extglob | an ExtGlob node | refused |
| `@(x)#; cmd`, `echo @(a\|b)`, `ls @(a) +(b)` | on: patterns; off: syntax error | an ExtGlob node | refused |
| `echo @(${x:-) #$(cmd)})`, `echo @($[ ) ] #$(cmd))` | on: the `)` inside `${…}` or `$[…]` does not end the pattern, so `cmd` runs | the pattern ends at that `)` | refused |
| `f@()#; cmd` | on: one word, then `cmd`; off: a function | syntax error | refused |

## Zsh

The Bash tool runs commands in the user's shell, which can be zsh. When the bash parse of a Bash tool
command fails or finds an extglob pattern, the reader parses the same text with `shfmt -ln zsh`. If it
knows every node, it rewrites the zsh-only words to bash words, and the guards read that text. The
rewritten text counts only when shfmt reads it as the same tree in bash and in zsh. All these parses
share the time bound of the first. Text zsh does not run itself (a `bash -c` or `zsh -c` operand, a git
alias, PowerShell) is never read this way.

| Zsh form | The guards read | Status |
|---|---|---|
| `*(N)`, `*(/)`, `*(.om[1,3])`: a last group of qualifiers that only filter or sort | `*` | handled |
| `${=x}`, `${^x}`, `${+x}`, `$x[1]`, `$#x`, `${x:h}`, `${x:#plain}` | `${x}`, `${x[1]}`, `${#x}` | handled |
| `${(f)x}`, and the flags `@ f F o O u U L C k v i n a M c 0`, `s:…:` and `j:…:` with plain text | `${x}` | handled |
| `${(f)$(cmd)}`, `${(f)"$(cmd)"}` | `$(cmd)`, so `cmd` is judged | handled |
| Any of these in an argument of a command other than `echo`, `print`, `printf`, `ls`, `cat`, `head`, `tail`, `wc`, `grep`, `stat`, `du`, `test` and a few that also only read, in a redirect target, or in the command word | | refused |
| `*(e:'cmd':)`, `*(+cmd)`, `*(oe:…:)`, `*(P:…:)`, quotes or `$` in a qualifier | | refused: they run code or add words |
| `${(e)x}`, `${(P)x}`, `${(%)x}`, `${~x}`, a subscript with flags | | refused: they evaluate the value |
| `=(cmd)`, `=cmd`, `<->`, `(a\|b)`, `(#i)a`, `^a`, `*~a`, `~[a]`, `>!`, `&!` | | refused |
| `alias`, `eval`, `setopt`, `noglob`, `repeat`, `coproc`, `trap` and other zsh words and builtins that change how a command is read or run | | refused |
| Functions, `always`, `foreach`, short loops, here-docs, backticks, `select` | | refused |
| An assignment to a name zsh gives a meaning, such as `path`, `functions[x]` or `aliases[x]` | | refused |
| `$name` of an array in an argument of a command that does more than read | bash gives the first element, zsh all of them | refused |
| `$x:h` and other modifiers after a name without braces | bash reads plain text, zsh changes the value | refused |
| `print` whose output goes anywhere but the terminal or `/dev/null`: a pipe, a substitution, a file, `>(cmd)`, on the command or on a block around it | the guards do not know its output | refused |
| `echo` with a backslash into a pipe or a substitution | bash prints the backslash, zsh decodes the escape | refused |
| `print $x`, `printf $x`, `print "-v" a`: a word that is or can become an option | `-v` writes to a variable. Put `--` before the word | refused |
| `command $x`, `command eval` | a computed or hidden command name | refused |
| `cmd > a > b`, `cmd > a \| sh`, `cmd \| sh < a` | bash uses the last redirect, zsh joins them | refused |
| `cmd > >(sh)`, `cmd > *.txt` | | refused |

The refusals in this table apply to a command that needs the zsh reading. A command that parses as bash
is judged as bash, in one parse.

## `case` patterns

shfmt follows the grammar here, so these need nothing further.

| Form | Bash | shfmt | Status |
|---|---|---|---|
| `echo $(case x in a\|esac) :;; esac)#; cmd` | `esac` after `\|` is a pattern | the same | handled |
| `echo $(case x in esac)#; cmd` | `esac` right after `in` closes the case | the same | handled |
| `echo $(case x in (a) :;; esac)#; cmd` | `(` opens the pattern | the same | handled |

## `[[ =~ ]]`

| Form | Bash | shfmt | Status |
|---|---|---|---|
| `[[ x =~ (a\|b) ]]; cmd`, `[[ x =~ k=(a\|b) ]]; cmd`, `[[ x =~ (a b) ]]; cmd` | parentheses are regex text | a regex word | handled |
| `[[ x =~ a\|b ]]; cmd` | `\|` is regex text | a regex word | handled |

## A `#` after `)`

| Form | Bash | shfmt | Status |
|---|---|---|---|
| `a=(x)#; cmd` | the `#` starts the next word, so `cmd` runs | a comment, so `cmd` is lost | handled: the reader also parses with that `#` replaced |
| `echo $(echo ${x/)/})#; cmd`, `echo $(echo ${x/(/})#; cmd` | the `#` continues the word | the same | handled |

## Backticks

Bash ends a backtick substitution at its first unescaped backtick, then reads what is inside. shfmt
reads quotes and here-docs inside first.

| Form | Bash | shfmt | Status |
|---|---|---|---|
| `` echo `$'`; cmd #'` ``, `` echo `'`; cmd #' `` | the quote ends at the backtick, so `cmd` runs | a quote that spans the backtick | refused: the reader finds an unescaped backtick inside the span |
| `` echo `cat <<E` `` with `cmd` on the next line | no body comes from the lines after, so `cmd` runs | a here-doc body holding `cmd` | refused: the reader finds a here-doc inside the span |
| ``echo `echo \`:\`#; cmd` `` | the unescaped text is parsed when it runs, so `cmd` runs | `\`` is text | handled: the reader parses the unescaped text as well |

## Here-doc bodies

| Form | Bash | shfmt | Status |
|---|---|---|---|
| `$\` newline `(cmd)` in an unquoted body | the backslash-newline goes first, so `cmd` runs | body text | handled: the reader parses the joined body as well |
| The same, with a later piece of the joined body that does not parse | the body runs up to its error, so `cmd` runs | body text | refused: the joined body refuses as the command would |
| A here-doc opener, then a backtick substitution that spans lines, then an empty body | the body starts after the line the backticks end on | an empty body has no position, and the reader would place it on the line after the opener, inside the backticks | refused |

## Arithmetic

Bash reads `((…))` and `$((…))` as text and evaluates it when it runs, so a bad expression fails
then and the next command still runs. When the closing `))` is missing it re-reads the text as nested
subshells. shfmt parses the expression at once and has no second reading.

| Form | Bash | shfmt | Status |
|---|---|---|---|
| `((a\|b) ); cmd`, `echo $((a\|b) ); cmd` | nested subshells, then `cmd` | syntax error | refused |
| `((:)); cmd` | an arithmetic error at run time, then `cmd` | syntax error | refused |

## Text bash reads lazily

Bash runs a `-c` string one complete command at a time, reads a backtick's text only when it runs,
and warns about a here-doc with no delimiter line. shfmt parses the whole string first.

| Form | Bash | shfmt | Status |
|---|---|---|---|
| `cat <<E; cmd` | the body runs to the end, with a warning, and `cmd` runs | syntax error up to v3.14.x; v3.15.0 parses it and puts the lines after it in the body | refused: the reader refuses a here-doc with no delimiter line |
| `echo $(: <<E)` or `[[ x =~ ($(: <<E)) ]]`, then `cmd`, then `E` | zsh, and bash inside a `[[ =~ ]]` group, end the here-doc with its substitution and run `cmd` | `cmd` is body text | refused: the reader refuses a here-doc whose text starts after its substitution closes |
| `cat <<E; [[ x =~ k=(<(cmd` on line 1, `)) ]]` on line 2, then `E` | the here-doc text starts on line 2 and the process substitution runs | the regex group is one word spanning the newline, and the here-doc is empty | refused: the reader refuses a here-doc whose operator line runs onto a later line |
| `[[ x =~ ($(: <<E \` on line 1, `)) ]]` on line 2, or `cat <<E; [[ x =~ (a` on line 1, `b) ]]` on line 2; then `E`, then `cmd`, then `E` | the here-doc text starts after the line that ends the whole command, or ends with its substitution, and `cmd` runs | a backslash-newline, a quoted newline, or a newline in a `[[ =~ ]]` group or a substitution moves the text start, so `cmd` is body text | refused: the reader refuses a here-doc when a word, test or substitution on its operator line runs onto a later line, or when shfmt starts its text anywhere but after the first newline ending that line. A command list opened there, such as `cat <<E \| while read -r l; do`, still parses: bash and shfmt both start the text after that newline |
| `: <<"E\$"`, then `E$`, then `cmd`, then `E\$` | quote removal makes the delimiter `E$`, so `cmd` runs | v3.14.x matches the raw `E\$`, so `cmd` is body text | refused: the reader refuses a backslash inside a double-quoted delimiter |
| `` echo `case`; cmd `` | the backtick's error is reported, and `cmd` runs | syntax error | refused |
| `cmd` then a later line with an open quote or an unbalanced `(` | `cmd` runs, then a syntax error | syntax error | refused |

## PowerShell text

The git guards reduce a PowerShell command to text they parse as Bash (`lib/powershell/ps-command.sh`).

When merge-guard, block-github-post-content or block-fix-request-post cannot read a PowerShell command
as bash, its reason names the PowerShell construct (an `@(…)` array, a splatted `& gh @var`, or `(…)`
grouping or a method call), outside quoted text. When the command names gh or holds an array or splat,
the reason also says to run gh posts and merges from the Bash tool with literal arguments.

| Form | PowerShell | Reduced text | Status |
|---|---|---|---|
| `Write-Host ""; & $py script.py`, `& $w 'f.txt'` | `&` calls the command `$py` names | the `&` is dropped: `$py script.py` | handled |
| `iex x; git status` with the dynamic-invocation sink allowed | the blanked statement leaves `; git status` | the empty `;` is dropped | handled |
| ``gh pr merge 42 --body "line`nnext"`` (merge-guard, which parses the PowerShell text without a reduction) | a backtick escape | an unclosed Bash backtick | handled: that guard parses PowerShell text with every backtick dropped |

## Other forms

| Form | Bash | shfmt | Status |
|---|---|---|---|
| `x[1]=2 cmd` | a temporary assignment for `cmd` | syntax error | refused |
| `cmd` ending in CR LF | the CR is part of the last word | the CR is dropped | handled: the guard reads the word without it |
| A byte that is not valid UTF-8 | the byte, in a word | syntax error | refused |
