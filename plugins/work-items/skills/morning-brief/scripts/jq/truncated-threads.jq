[ .. | objects | select(has("data")) | .data.repository.pullRequests.nodes[]?
  | select(.reviewThreads.pageInfo.hasNextPage == true) | .number ]
| unique | map("#\(.)") | join(", ")
