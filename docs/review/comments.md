# Code comments

- A comment a change adds to code is one the [comment rule](../contracts/comment-keep-list/README.md)
  or the floor (`/code-tidying:remove-comments`, "Postures") keeps.
- When a change deletes a comment that held a rule, and breaking that rule could do harm, a test, a
  type or a lint check in the same change holds it.
- The comment lint (`comment_lint` in `docs/conventions/comment-policy.yaml`) judges each comment line
  a change adds by shape. It cannot tell whether a link says what forces the code: open the link.
- A comment the change moved in from another file counts as added; one it only re-indented or moved
  within its own file does not.
- A lint finding in a workflow file or a hook manager's config is fixed by hand:
  `/code-tidying:remove-comments` skips those paths unless given its `override` argument.
- `remove-comments-ignore` on a comment is judged at review like any other added comment.
