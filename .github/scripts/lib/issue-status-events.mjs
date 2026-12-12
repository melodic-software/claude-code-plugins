function eventsFrom(nodes) {
  const text = (value) => (typeof value === "string" ? value : null);
  const held = Object.create(null);
  const events = [];
  for (const node of nodes) {
    const field = node?.issueField?.fullDatabaseId;
    if (typeof field !== "string" || !/^[1-9][0-9]*$/.test(field)) {
      continue;
    }
    const id = node.actor?.databaseId;
    const removed = node.__typename === "IssueFieldRemovedEvent";
    const changed = node.__typename === "IssueFieldChangedEvent";
    const to = removed ? null : text(changed ? node.newValue : node.value);
    events.push({
      field,
      removed,
      actorId: Number.isInteger(id) ? id : null,
      actorLogin: text(node.actor?.login),
      actorType: text(node.actor?.__typename),
      at: text(node.createdAt),
      from: changed ? text(node.previousValue) : (held[field] ?? null),
      to,
    });
    held[field] = to;
  }
  return events;
}

function settersOf(events) {
  const setters = Object.create(null);
  for (const event of events) {
    setters[event.field] = event.removed ? null : event.actorId;
  }
  return setters;
}

export const ISSUE_PAGE_SIZE = 25;
export { eventsFrom, settersOf };
