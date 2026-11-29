---
bump: patch
---

### Fixed

- **block-root-delete-target:** a quoted heredoc that `cat` writes only to a file (`cat > f <<'EOF'`, `cat >> f <<'EOF'`, `cat <<'EOF' > f`) is read as data, so prose holding backticks or `$(…)` is no longer lifted into shfmt and refused. A `python3 -` or `node -` heredoc body that names no call able to reach a shell (`os`, `subprocess`, `exec`, `eval`, `__import__`, `getattr`, `child_process`, `require`, `process`, `Function` and the like) is no longer scanned for backtick, `$(…)` or `${…}` spans; a body that names one, or that could hide one (a non-ASCII character, a JavaScript `\u` escape, a computed member such as `x[k]`), keeps the word gate, so a span handed to `os.system` or `execSync` is still refused. A body fed to a shell (`bash <<'EOF'`, `sh -s`, `cat <<'EOF' | sh`, `eval "$(cat <<'EOF' …)"`, `source /dev/stdin`), a cat redirect to a descriptor (`>&2`), and a written file run later in the same command are still scanned.
