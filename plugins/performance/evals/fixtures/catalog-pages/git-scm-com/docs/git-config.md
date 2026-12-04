# Fixture page for https://git-scm.com/docs/git-config#Documentation/git-config.txt-indexskipHash, https://git-scm.com/docs/git-config#Documentation/git-config.txt-protocolversion

- `index.version=4` (path-prefix compression) and `index.threads=true` (the default); `index.skipHash=true` drops the index trailing checksum, so it is flag-only; `feature.manyFiles` also turns on the untracked cache, so its untracked-cache part defers to the untracked-cache probe
- Leave `protocol.version` unset (the default is 2, falling back to 0 when the server lacks it)
