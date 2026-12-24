def is_bot: (.user.type? == "Bot") or ((.user.login? // "") | endswith("[bot]"));
def trusted: .user.id? as $id | .author_association? | IN("OWNER", "MEMBER")
  or (. == "COLLABORATOR" and ($collaborators == null or any($collaborators[]; . == $id)));
def login: .user.login? // null;
$prs[0][$i] as $entry
| ($entry.author.login? // null) as $author
| ($entry.mergedAt? // "") as $merged
| def counted($at): login != $author or ($merged != "" and ($at // "") > $merged);
def lane_post: (.user.id? == $actions_bot_id) and (login == "github-actions[bot]")
  and ((.body // "") | test("<summary>[[:space:]]*Uncovered rules \\("))
  and ((.body // "") | [splits("\r?\n")] | map(select(test("[^[:space:]]"))) | last // ""
    | test("^[[:space:]]*`?claude-lane: (claude-review|claude-security-review)`?[[:space:]]*$"));
([$threads[] | .data.repository.pullRequest.reviewThreads.nodes[]?
  | select(.isOutdated == true) | .comments.nodes[0].databaseId]) as $outdated
| ([$reviews[] | .[]?
    | select((.body // "") != "" and (is_bot | not) and trusted and counted(.submitted_at))
    | {pr: $pr, source: "human", author: login, kind: "review", path: null, line: null, body}]
  + [$comments[] | .[]?
    | select(.in_reply_to_id == null and counted(.created_at))
    | (if is_bot then (if (.id as $id | $outdated | index($id)) != null then "accepted-bot" else empty end)
      elif trusted then "human" else empty end) as $source
    | {pr: $pr, source: $source, author: login, kind: "inline", path,
      line: (.line // .original_line), body}]
  + [$reviews[] | .[]? | select(lane_post)
    | {pr: $pr, source: "lane-summary", author: login, kind: "review", path: null, line: null, body}]
  + [$issue_comments[] | .[]? | select(lane_post)
    | {pr: $pr, source: "lane-summary", author: login, kind: "comment", path: null, line: null, body}])
| .[]
