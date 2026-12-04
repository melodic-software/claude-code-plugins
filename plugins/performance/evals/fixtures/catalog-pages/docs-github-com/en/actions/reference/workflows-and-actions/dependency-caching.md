# Fixture page for https://docs.github.com/en/actions/reference/workflows-and-actions/dependency-caching

- Key on a lockfile hash with a `restore-keys` prefix fallback; GitHub states restore tries the exact key, then a partial key, then restore-keys prefixes
- Make the default branch write the cache (run on push to main) so pull requests restore from base
