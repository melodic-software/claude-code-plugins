# What the reject list lets through

The [reject list](../README.md#the-reject-list) is a heuristic over the query text, so these reads
pass it.

- **Linked servers behind a synonym or a view.** The list refuses a four-part name in the query
  text, but it does not look up what a one-, two- or three-part name points at. A synonym or a view
  over a linked server's table therefore reads the remote server, under the linked server's login
  mapping, which can be more privileged than your read-only principal. That principal bounds the
  read only when no linked server maps it to a remote login.
- **Unreserved statement starters.** The list stops a second statement only at a reserved keyword.
  A statement led by an unreserved word, such as `RECEIVE` (a Service Broker dequeue, a destructive
  read) or `ENABLE TRIGGER`, passes when it follows a complete `SELECT` with no semicolon, as in
  `SELECT 1 AS a RECEIVE TOP(1) * FROM q`. The read-only principal, which holds no `RECEIVE` or
  `ALTER` permission, is what refuses it.
