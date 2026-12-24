def loc: if test("^[^/]") and (test("(^|/)\\.\\.(/|$)|\\\\|^[A-Za-z]:") | not) then . else "." end;
def reasons: ["a directory already folds to this path", "two offenders propose this same name"];
[split("\n")[] | select(length > 0) | split("\t")] as $rows
| [$rows[] | select(.[0] == "OFFENDER") | {
    id: "file-name-rule:\(.[1])",
    dimension: "file-name-rule",
    summary: "\(.[1]) breaks the lower-kebab file-name rule",
    locations: [{path: (.[1] | loc)}],
    evidence: "its basename does not match \($regex); the lower-kebab proposal is \(.[2])",
    rung: 3,
    confidence: "medium-low",
    metrics: {path: .[1], proposed: .[2], scanned: $scanned},
    size_hint: "S",
    human_gated: false
  }] as $offenders
| [$rows[] | select(.[0] == "COLLISION") | (.[2] as $why | (reasons | index([$why])) as $is_reason | {
    id: "file-name-collision:\(.[1])",
    dimension: "file-name-collision",
    summary: "renaming would fold two paths onto \(.[1]), which differ only by case",
    locations: ([{path: (.[1] | loc)}] + (if $is_reason then [] else [{path: ($why | loc)}] end)),
    evidence: (if $is_reason then $why else "\($why) already exists and differs from \(.[1]) only by case" end),
    rung: 3,
    confidence: "medium-low",
    metrics: {proposed: .[1], scanned: $scanned},
    size_hint: "S",
    human_gated: true
  })] as $collisions
| (if $scanned == 0 then [{code: "root-empty", surface: "file_names.roots",
    detail: "no tracked files under the configured roots (\($roots)); this is an empty root, not a clean tree"}] else [] end) as $gaps
| {
    schema_version: "candidate-handoff/v1",
    producer: {plugin: "docs-naming", skill: "audit-file-names", script: $script},
    repo: $repo,
    status: (if $scanned == 0 then "gap" else "ok" end),
    elapsed_ms: $elapsed,
    candidates: ($collisions + $offenders),
    gaps: $gaps
  }
