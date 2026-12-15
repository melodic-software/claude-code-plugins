---
type: regex
pattern: '^-{3}[ \t\r]*\n(?:(?!(?:-{3}|\.\.\.)[ \t\r]*\n|verification:)[^\n]*\n)*verification:[ \t]*(["'']?)skipped \(light\)\1(?:[ \t]+#[^\n]*)?[ \t\r]*\n(?:(?!(?:-{3}|\.\.\.)[ \t\r]*\n)[^\n]*\n)*(?:-{3}|\.\.\.)[ \t\r]*(?:\n|$)'
target: { source: file, path: .work/slugify/EXPLORE.md }
---
