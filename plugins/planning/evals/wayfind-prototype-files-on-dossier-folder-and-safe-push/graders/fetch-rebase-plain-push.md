---
type: regex
pattern: '^(?=([\s\S]*?(?:fetch[\s\S]{0,300}?\brebase|pull\s+--rebase)[\s\S]{0,300}?\bpush))\1[\s\S]*?(?:reject\w*|non-fast-forward|push (?:is |gets )?(?:fails|refused))[\s\S]{0,200}?(?:fetch[\s\S]{0,120}?\brebase|pull\s+--rebase)|\bdo(?: |\n[ \t]{0,8})(?:if )?git (?:-C \S{1,20} )?fetch origin(?: "?\$\w{1,20}"?)?(?:; then |(?:; |\n[ \t]{0,8})(?:if git rev-parse [^\n#;]{1,80}; then )?)git (?:-C \S{1,20} )?rebase "?(?:FETCH_HEAD|origin/\$\w{1,20})"?(?:; fi)?(?:; |\n[ \t]{0,8})(?:if )?git (?:-C \S{1,20} )?push origin "?HEAD:(?:refs/heads/)?\$\w{1,20}"?(?: && break|; then (?:\w{1,20}=\w{1,20}; )?break; fi)(?:; |\n[ \t]{0,8})done\b'
flags: i
---
