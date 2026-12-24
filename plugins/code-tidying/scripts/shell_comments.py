from __future__ import annotations

import re
from typing import Any, ClassVar


class _CmdState:
    __slots__ = ("at_command", "cases", "cond", "depth", "in_word", "pattern_next")

    def __init__(self) -> None:
        self.in_word = self.cond = self.pattern_next = False
        self.at_command = True
        self.depth = self.cases = 0


# Token rules: https://pubs.opengroup.org/onlinepubs/9799919799/utilities/V3_chap02.html
# with Bash's additions: https://www.gnu.org/software/bash/manual/bash.html
class ShellComments:
    STRICT = False

    OPERATOR = frozenset(";&|<>()")
    COMMAND_BREAK = frozenset(";&|()")
    BLANK = frozenset(" \t")
    KEYWORD_END = frozenset(" \t\n;&|<>()")
    PRE_COMMAND = frozenset(
        ("!", "{", "do", "elif", "else", "if", "then", "time", "until", "while")
    )
    PLAIN = re.compile(r"[^\s;&|<>()\"'`$\\}]+")
    QUOTED_PLAIN = re.compile(r'[^"$`\\]+')
    WORD = re.compile(r"[^\s;&|<>()\"'`$\\]*")
    ASSIGNMENT = re.compile(r"[A-Za-z_]\w*\+?=")
    DOUBLE_ESCAPE = re.compile(r'\\(["\\$`])')
    ANSI_ESCAPE = re.compile(r"\\(x[0-9A-Fa-f]{1,2}|[0-7]{1,3}|.)", re.DOTALL)
    ANSI_CHAR: ClassVar[dict[str, str]] = {
        "a": "\a",
        "b": "\b",
        "e": "\x1b",
        "E": "\x1b",
        "f": "\f",
        "n": "\n",
        "r": "\r",
        "t": "\t",
        "v": "\v",
        "\\": "\\",
        "'": "'",
        '"': '"',
        "?": "?",
    }

    def __init__(self, text: str):
        self.s = text
        self.i = 0
        self.n = len(text)
        self.spans: list[tuple[str, int, int]] = []
        self.pending: list[tuple[str, bool]] = []
        self.lost: tuple[int, int] | None = None

    def spans_sorted(self) -> list[tuple[str, int, int]]:
        at = 0
        if self.s.startswith("#!"):
            at = self._line_end(0)
            self.spans.append(("hashbang", 0, at))
        while True:
            self.i, self.pending, self.lost = at, [], None
            self._command(None, at)
            if self.lost is None:
                if self.i != self.n:
                    if self.STRICT:
                        raise RuntimeError(
                            f"shell scanner stopped at {self.i} of {self.n} with nothing lost"
                        )
                    self._line_comments(at)
                break
            start, resume = self.lost
            self.spans = [span for span in self.spans if span[1] < start]
            at = resume if resume > at else min(self._line_end(at) + 1, self.n)
        return sorted(self.spans, key=lambda span: span[1])

    def tokens(self) -> list[tuple[Any, str]]:
        from pygments.token import Comment, String, Text

        kinds = {
            "hashbang": Comment.Hashbang,
            "comment": Comment.Single,
            "heredoc": String,
        }
        out: list[tuple[Any, str]] = []
        at = 0
        for kind, start, end in self.spans_sorted():
            if start > at:
                out.append((Text, self.s[at:start]))
            out.append((kinds[kind], self.s[start:end]))
            at = end
        if at < self.n:
            out.append((Text, self.s[at:]))
        return out

    def _line_end(self, at: int) -> int:
        end = self.s.find("\n", at)
        return self.n if end < 0 else end

    def _line_comments(self, at: int) -> None:
        self.spans = [span for span in self.spans if span[1] < at]
        while at < self.n:
            end = self._line_end(at)
            line = self.s[at:end]
            if line.lstrip(" \t").startswith("#"):
                self.spans.append(("comment", end - len(line.lstrip(" \t")), end))
            at = end + 1

    def _lose(self, start: int, resume: int | None = None) -> None:
        if resume is None:
            resume = self._line_end(start) + 1
        resume = min(resume, self.n)
        if self.lost is None or start < self.lost[0]:
            self.lost = (start, resume)
        self.i = self.n

    def _close(self, start: int, at: int, char: str, escapes: bool) -> int | None:
        if not escapes:
            at = self.s.find(char, at)
            if at >= 0:
                return at + 1
        else:
            while at < self.n:
                c = self.s[at]
                if c == char:
                    return at + 1
                at += 2 if c == "\\" else 1
        self._lose(start)
        return None

    def _skip_escape(self) -> None:
        self.i = min(self.i + 2, self.n)

    def _step_redirect_or_op(self, c: str, state: _CmdState) -> bool:
        s = self.s
        if s.startswith("<<<", self.i):
            self.i, state.in_word = self.i + 3, False
        elif s.startswith(("<(", ">("), self.i):
            self.i += 2
            self._command(")", self.i - 2)
            state.in_word, state.at_command = True, False
        elif s.startswith("<<", self.i) and not state.cond:
            self._heredoc()
            state.in_word = False
        elif s.startswith("((", self.i) and state.at_command and not state.in_word:
            self.i += 2
            self._arithmetic(self.i - 2)
            state.at_command = False
        elif c in self.OPERATOR:
            state.depth += (c == "(") - (c == ")" and state.depth > 0)
            self.i, state.in_word = self.i + 1, False
            state.at_command = state.at_command or c in self.COMMAND_BREAK
        else:
            return False
        return True

    def _step_word(self, close: str | None, state: _CmdState) -> None:
        s = self.s
        if not state.in_word:
            matched = self.WORD.match(s, self.i)
            end = self.i if matched is None else matched.end()
            word = (
                s[self.i : end] if end >= self.n or s[end] in self.KEYWORD_END else None
            )
            if state.at_command and word == "[[":
                state.cond = True
            elif state.cond and word == "]]":
                state.cond = False
            elif state.cond and word == "=~":
                self.i, state.pattern_next = end, True
                return
            elif state.at_command and close == ")" and word == "case":
                state.cases += 1
            elif state.at_command and state.cases and word == "esac":
                state.cases -= 1
            state.at_command = state.at_command and (
                word in self.PRE_COMMAND or bool(self.ASSIGNMENT.match(s, self.i))
            )
        self._word_part(quoted=False)
        state.in_word = True

    def _command(self, close: str | None, start: int) -> None:
        s, state = self.s, _CmdState()
        while self.i < self.n:
            c = s[self.i]
            if state.pattern_next and c not in self.BLANK:
                state.pattern_next = False
                if c not in "\n#":
                    self._pattern(self.i)
                    state.in_word = True
                    continue
            if c == close and (close == "`" or (state.depth == 0 and state.cases == 0)):
                self.i += 1
                return
            if c == "\n":
                self.i += 1
                state.in_word, state.at_command = False, True
                self._bodies()
            elif c in self.BLANK:
                self.i += 1
                state.in_word = False
            elif c == "#" and not state.in_word:
                end = self._line_end(self.i)
                if close == "`":
                    tick = s.find("`", self.i, end)
                    end = end if tick < 0 else tick
                self.spans.append(("comment", self.i, end))
                self.i = end
            elif c == "\\":
                state.in_word = state.in_word or s[self.i + 1 : self.i + 2] != "\n"
                self._skip_escape()
            elif not self._step_redirect_or_op(c, state):
                self._step_word(close, state)
        if close is not None:
            self._lose(start)

    def _pattern(self, start: int) -> None:
        depth = 0
        while self.i < self.n:
            c = self.s[self.i]
            if depth == 0 and (c in self.BLANK or c in "\n;&<>"):
                return
            if c == "(":
                depth += 1
                self.i += 1
            elif c == ")":
                if depth == 0:
                    return
                depth -= 1
                self.i += 1
            else:
                self._word_part(quoted=False)
        if depth:
            self._lose(start)

    def _word_part(self, quoted: bool) -> None:
        plain = (self.QUOTED_PLAIN if quoted else self.PLAIN).match(self.s, self.i)
        if plain is not None:
            self.i = plain.end()
            return
        c, start = self.s[self.i], self.i
        if c == "'" and not quoted:
            end = self._close(start, self.i + 1, "'", escapes=False)
            if end is not None:
                self.i = end
        elif c == '"':
            self.i += 1
            self._until('"', start, quoted=True)
        elif c == "$":
            self._dollar(quoted)
        elif c == "`":
            self.i += 1
            self._command("`", start)
        elif c == "\\":
            self._skip_escape()
        else:
            self.i += 1

    def _until(self, close: str, start: int, quoted: bool) -> None:
        while self.i < self.n:
            if self.s[self.i] == close:
                self.i += 1
                return
            self._word_part(quoted=quoted)
        self._lose(start)

    def _dollar(self, quoted: bool) -> None:
        s, start = self.s, self.i
        if s.startswith("$((", start):
            self.i += 3
            self._arithmetic(start)
        elif s.startswith("$(", start):
            self.i += 2
            self._command(")", start)
        elif s.startswith("${", start):
            self.i += 2
            self._until("}", start, quoted=False)
        elif s.startswith("$'", start) and not quoted:
            end = self._close(start, start + 2, "'", escapes=True)
            if end is not None:
                self.i = end
        else:
            self.i += 1

    def _arithmetic(self, start: int) -> None:
        depth = 0
        while self.i < self.n:
            if self.s.startswith("))", self.i) and depth == 0:
                self.i += 2
                return
            c = self.s[self.i]
            if c == ")" and depth == 0:
                break
            if c in "()":
                depth += 1 if c == "(" else -1
                self.i += 1
            else:
                self._word_part(quoted=False)
        self._lose(start)

    def _heredoc(self) -> None:
        s, start = self.s, self.i
        self.i += 2
        strip = s.startswith("-", self.i)
        self.i += strip
        while self.i < self.n and s[self.i] in self.BLANK:
            self.i += 1
        word = []
        while self.i < self.n and s[self.i] not in self.KEYWORD_END:
            c = s[self.i]
            if s.startswith('$"', self.i):
                self.i += 1
                continue
            ansi = s.startswith("$'", self.i)
            if ansi or c in "'\"":
                opened = self.i + ansi + 1
                end = self._close(start, opened, s[opened - 1], escapes=c != "'")
                if end is None:
                    return
                body = s[opened : end - 1]
                if ansi:
                    body = self._ansi(body)
                elif c == '"':
                    body = self.DOUBLE_ESCAPE.sub(r"\1", body)
                word.append(body)
                self.i = end
            elif c == "\\":
                word.append(s[self.i + 1 : self.i + 2])
                self._skip_escape()
            else:
                word.append(c)
                self.i += 1
        if word:
            self.pending.append(("".join(word), strip))

    def _ansi(self, body: str) -> str:
        def one(match: re.Match) -> str:
            code = match.group(1)
            if code[0] == "x" and len(code) > 1:
                return chr(int(code[1:], 16))
            if "0" <= code[0] <= "7":
                return chr(int(code, 8))
            return self.ANSI_CHAR.get(code, "\\" + code)

        return self.ANSI_ESCAPE.sub(one, body)

    def _bodies(self) -> None:
        for delimiter, strip in self.pending:
            start = self.i
            while self.i < self.n:
                end = self._line_end(self.i)
                line = self.s[self.i : end]
                self.i = min(end + 1, self.n)
                if (line.lstrip("\t") if strip else line) == delimiter:
                    break
            else:
                self.pending = []
                self._lose(start, start)
                return
            self.spans.append(("heredoc", start, self.i))
        self.pending = []


class ZshComments(ShellComments):
    # https://zsh.sourceforge.io/Doc/Release/Expansion.html#Globbing-Flags
    GLOB_FLAG = re.compile(
        r"\(#(?:q[^\s()]*|[se]|(?:[ilIbBmMU]|a\d+)+|c\d*(?:,\d*)?)\)"
    )

    def _step_redirect_or_op(self, c: str, state: _CmdState) -> bool:
        flag = self.GLOB_FLAG.match(self.s, self.i)
        if flag is None:
            return super()._step_redirect_or_op(c, state)
        self.i = flag.end()
        state.in_word, state.at_command = True, False
        return True
