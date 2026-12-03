# The Merge-Risk line and dependency reviews: registry and classifier

A pull request whose every reason is a read failure (`unparsed-updates`, `sources-disagree`,
`dependabot-config-unreadable`, `dependabot-policy-unreadable`, `provenance-unreadable:<name>`)
is review tier because the classifier could not read it, not because it is risky. The
review-dependency select job writes a `::warning::classifier gap` naming those reasons, so a
parse bug shows in the run log instead of quietly spending AI reviews; fix the classifier.
