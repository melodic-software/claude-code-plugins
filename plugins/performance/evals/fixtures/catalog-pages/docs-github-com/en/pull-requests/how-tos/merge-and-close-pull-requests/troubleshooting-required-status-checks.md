# Fixture page for https://docs.github.com/en/pull-requests/how-tos/merge-and-close-pull-requests/troubleshooting-required-status-checks

- Filter at job level: a detection job with no path filter, `if:` on downstream jobs (GitHub states a conditionally skipped job reports Success), and one aggregator as the required check with `if: ${{ !cancelled() }}` that fails on any needed job's `failure` or `cancelled` (example: the `ci-status` job in melodic-software/claude-code-plugins `.github/workflows/pr-require-checks.yml`)
