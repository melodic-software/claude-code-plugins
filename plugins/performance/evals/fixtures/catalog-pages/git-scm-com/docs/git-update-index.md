# Fixture page for https://git-scm.com/docs/git-update-index#_untracked_cache

- Defer to the untracked-cache probe result (`scripts/untracked-cache-probe.sh`), never a blanket setting: Git's sources disagree (scalar sets `core.untrackedCache=false` on Windows, citing unreliable directory mtime; `feature.manyFiles` sets it true on every platform), so `core.untrackedCache=true` is a candidate only where the probe passes
