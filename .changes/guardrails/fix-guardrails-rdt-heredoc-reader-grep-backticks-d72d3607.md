---
bump: patch
---

### Fixed

- `block-root-delete-target` no longer refuses a quoted heredoc read by `wc`, `grep`, `head` or `tail`, such as `wc -c <<'EOF'` over a body that opens a markdown code fence. The guard skips such a body only when nothing after the heredoc on its line runs or writes, so `wc -c <<'EOF' | bash`, `head > f.sh <<'EOF'` and `tail <<'EOF' > f.sh` are still refused, as are `cat > f.sh <<'EOF'` and `tee f.sh <<'EOF'` over a body holding a substitution.
- `block-root-delete-target` no longer refuses decoded text grepped for a pattern whose backticks sit inside single quotes, such as ``gh api … --jq .content | base64 -d | grep -nE '^\| `(id|scope)`|considered'``. That holds only when `grep` alone reads the decoded text and no later stage runs: decoded text sent to `sh`, `bash`, `source`, `eval`, `xargs` or any other command after the `grep`, or to a command before it, is still refused.
