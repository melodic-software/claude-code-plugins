export const COMMENT_EDITED_QUERY =
  "query($id: ID!) { node(id: $id) { ... on IssueComment { lastEditedAt } } }";

export const unedited = (node) =>
  Boolean(node) && "lastEditedAt" in node && node.lastEditedAt === null;
