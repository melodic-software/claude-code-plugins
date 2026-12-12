# gh-reads fixtures

Real gh 2.106.0 answers that `lib/gh-reads.test.sh` replays. Each `.txt` is one `gh api -i` answer
with headers cut to the ones gh-reads reads. Each `.out` is gh's own stdout plus a final newline,
which gh does not print; the test compares without trailing newlines. All were read-only probes of
the public `octocat/Hello-World` repository, which has three branches.

| Fixture | Probe |
|---|---|
| `paginate-rest-p1.txt` | `gh api -i 'repos/octocat/Hello-World/branches?per_page=2'` |
| `paginate-rest-p2.txt` | `gh api -i 'repositories/1296269/branches?per_page=2&page=2'` (page 1's `Link: rel="next"`) |
| `paginate-rest-304.txt` | page 1's probe with `-H 'If-None-Match: <page 1 ETag>'` (gh exits 1, `gh: HTTP 304`, no `Link`) |
| `paginate-rest.out` | `gh api --paginate 'repos/octocat/Hello-World/branches?per_page=2'` |
| `paginate-rest-slurp.out` | the same with `--slurp` |
| `paginate-rest-jq.out` | the same with `--jq '.[].name'` |
| `paginate-gql-p1.txt` | `gh api -i graphql -f query=<Q>` |
| `paginate-gql-p2.txt` | `gh api -i graphql -f query=<Q> -f endCursor=Mg` |
| `paginate-gql.out` | `gh api graphql --paginate -f query=<Q>` |
| `paginate-gql-slurp.out` | the same with `--slurp` |
| `raw-plus-json.txt` | `gh api -i -H 'Accept: application/vnd.github.raw+json' repos/octocat/Hello-World/contents/README` (a text body under a `+json` Content-Type) |
| `raw-plus-json-bracket.txt` | `raw-plus-json.txt` with its body replaced by a TOML file's opening lines: a raw file that opens with a bracket |
| `jq-bracket.txt` | `gh api -i 'repos/octocat/Hello-World/branches?per_page=2' --jq '"[" + .[0].name'` (filtered output that opens with a bracket) |
| `cut.txt` | `paginate-rest-p1.txt` with its body cut after 40 bytes: the shape of an answer cut off in transit |

`<Q>` is `GQL_Q` in `lib/gh-reads.test.sh`: `refs(refPrefix: "refs/heads/", first: 2, after: $endCursor)`
with `pageInfo { hasNextPage endCursor }`.
