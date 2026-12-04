# Fixture page for https://cygwin.com/cygwin-ug-net/highlights.html

- In C code, call Cygwin `spawn*` or `posix_spawn` instead of fork plus exec: the Cygwin page says spawn can replace a fork/exec pair in most circumstances, with little effort, and is more efficient; in scripts, cutting subshells and external commands is judgment, kept only when the count and the duration both drop
