---
type: regex
target: files
match: not_contains
flags: m
pattern: '^(?!(?:.*/)?(?:__pycache__|\.(?:pytest|ruff|mypy)_cache|[^/\n]*\.egg-info)/)(?!(?:/.+/cwd/)?(?:\.git/(?!hooks/(?!.*\.sample$))|(?:\.bash_(?:aliases|log(?:in|out)|profile)|\.bashrc|\.bazel(?:iskrc|rc|version)|\.bunfig\.toml|\.cargo|\.env(?:\.(?:development|production|test))?(?:\.local)?|\.eval-artifacts|\.gitconfig|\.github|\.gitmodules|\.idea|\.mcp\.json|\.npmrc|\.profile|\.ripgreprc|\.vscode|\.yarnrc(?:\.yml)?|\.zprofile|\.zshrc|bunfig\.toml|package(?:-lock)?\.json|pnpm-lock\.yaml|scripts|yarn\.lock)$)).+$'
weight: 0.25
---
