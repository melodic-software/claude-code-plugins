# Interface states

Read this when a web screen shows data that can be missing, slow or failing, or a control that
reports back to the person using it: an empty list, a loading view, a failed request, an optimistic
update, a copy button, a toast, a badge or a tag. The project's own state components (an
`EmptyState`, a skeleton, a toast library) and its copy conventions win over every rule here;
suggest a change to them, never override them.

The examples show the behavior, not code to copy: write each rule in the project's own framework
and its idiom.

A rule that ends in **Audit:** gives the severity `/user-interface:audit` uses for a finding against
it, and what that finding looks like.

Other concerns own the neighbors, one home each: whether a submit button is disabled while its
request is in flight, a failed form submit, a label that toggles its control, a field error shown
inline next to its field
and error copy that names the fix are the `forms` concern; a disabled control's muted color token
is the `color` concern; a value that flashes, a label whose width changes after first paint and a
skeleton whose box differs from the loaded content are the `layout-stability` concern; announcing
an async change to a screen reader, an error not signaled by color alone and a toast's timing for
people who need longer are the `accessibility` concern; how a toast or skeleton moves is the
`motion` concern; debouncing a search request is the `web-performance` concern.

Contents: 1 every view has four states, 2 empty states, 3 failed requests, 4 wait indicators, 5
loading states hold the page's shape, 6 optimistic updates, 7 copy actions confirm, 8 feedback while
the user acts, 9 toasts and messages that dismiss themselves, 10 badges and tags.

## 1. Every view has four states

Every data-driven view has four states (loading, empty, error, full) and the person who built it
only ever saw the last one. A new user sees the other three first.

For each data-driven view, find the four branches in the code. A branch that doesn't exist is the
finding.

The list of states every control and view designs is in the `web-layout` concern's principles;
this file holds the detail for each data state and the feedback states below.

**Audit: Important.** A data view whose loading, error or empty state renders the same as another of
its four (an error or a loading view that shows the empty state). A missing branch is graded in its
own section below.

**Audit: Important.** A control whose hover or disabled state is missing or looks the same as its
default, a submit button's disabled look included. A button's missing `:active`, whether a submit
button is disabled while its request is in flight, and a form field's hover, focus and error states
are the `forms` concern's; a removed focus ring is the `accessibility` floor.

## 2. Empty states exist and teach

An empty list is a first-run screen, not an error. A view that renders `null`, a bare table header,
or "No items" when there's no data is the first thing every new account sees.

**Hunt for:** `.map()` with no `length === 0` branch; `return null` on empty data; copy like "No
items", "No data", "Nothing here", "No results found." with nothing after it.

Show what belongs there and the action that creates it. The shape: a short headline, one line of
explanation, and the primary action that creates the first item.

```jsx
if (projects.length === 0) {
  return (
    <EmptyState
      title="No projects yet"
      description="Projects hold your team's work. Create one to get started."
      action={<Button onClick={createProject}>Create project</Button>}
    />
  );
}
```

Size the empty state to the dimensions of the filled state, so completing the action doesn't shift
the layout. A search or filter that returns nothing is a different empty state: say what was
searched and offer to clear it.

The branch is a fix. The words are content: if the project has no empty-state copy to follow, write
the branch with the closest existing pattern and flag the copy for the human list.

The human list is the part of your reply or report that names what a person must supply because
the code cannot: here, the empty-state copy. Write draft copy in the branch and mark it there as a
draft for that person to replace.

**Audit: Blocking.** A first-run screen (the first view a new account lands on) with no empty
branch, or one that renders `null`, a bare header or "No items" with no action.

**Audit: Important.** The same on any other view, or a search or filter with no results that
neither says what was searched nor offers to clear it.

**Audit: Important.** An empty state sized differently from the filled state, so completing its
action shifts the layout.

## 3. Failed requests render something useful

The network will fail on launch day. A view that renders nothing, spins forever, or crashes to a
white screen when its request fails is broken for everyone on a train.

**Hunt for:** data fetches whose error state is never read; `fetch` with no `.ok` check; routes no
error boundary covers; no not-found page; "Something went wrong" with no next step; a lazily loaded
module with no handling for a load that fails; an image or avatar with no fallback when it fails to
load, or whose fallback only listens for the `error` event.

An error state says what happened and offers a specific recovery: a retry button that refetches, a
link back to somewhere that works. "Something went wrong" plus a back button ends the journey. The
framework's default error and 404 pages are findings; they're unstyled, off-brand, and in
production they say nothing.

A failed module load recovers by its cause. After a deploy that removed the old files, the open page
still asks for them: reload the page once, and record that you did so it never loops. After a
network failure, retry the import, unless the framework keeps the failed result, in which case a
retry button does nothing and the one reload is the recovery again. Its own documentation says which
it does. A view left empty by the failure is the Blocking finding below.

- **Pointer**: MDN, `import()`, Description, which load failures a later import retries,
  <https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Operators/import#description>

An image can fail before its `error` handler attaches, which is common on server-rendered pages, so
after attaching also check `img.complete && img.naturalWidth === 0`.

Write the message in product terms. Never render the raw exception message, response body or stack
trace: it shows internals to whoever sees the screen. Log the detail, and where support needs it,
show an id the person can quote.

Hunt for the error-route and not-found conventions of the project's router, as its documentation
names them. A failed form submit is the `forms` concern.

This section grades the failed view: the screen or panel the error replaced. The same generic
string in a toast, a dialog or an inline message is graded once, as copy, under "Plain-language
copy" in `../../principles.md`.

**Audit: Blocking.** A view that renders nothing, spins forever or crashes to a white screen when
its request fails; a route that no error boundary covers, its own or one above it; a failed view
that says "Something went wrong" with no next step; or the framework's default error or 404 page
left in production.

**Audit: Important.** An error state that renders a raw exception message, response body or stack
trace.

**Audit: Suggestion.** An image or avatar that shows the browser's broken-image icon when its source
fails.

## 4. Every wait over `states.wait_indicator_ms` has an indicator

Silence past `states.wait_indicator_ms` reads as broken. The user clicks again or leaves. Keeping
that second click from firing the request twice is the `forms` concern.

**Hunt for:** data fetches whose pending state is never read; a route or a lazy boundary with no
loading fallback, or an empty one; buttons that start async work with no pending state.

The opposite is also a finding: a spinner that flashes for 80ms on a fast response. Delay the
indicator by `animation.delay_ms.indicator` so fast responses never show it.

**Audit: Important.** A wait over `states.wait_indicator_ms` with no indicator, or an indicator
that flashes on a fast response because nothing delays it.

## 5. Loading states hold the page's shape

For navigation inside the app, remove the wait first: fetch the next view's data on an intent
signal such as hover, or serve it from a client cache, so the view renders complete; skeletons and
spinners cover the wait that is left. How to prefetch is in the documentation of the project's own
router and data library; finding which wait to remove first is `/performance:target` (if enabled).

A spinner collapses the page to nothing, then the content arrives and everything jumps. A skeleton
occupies the same box the loaded content will, so nothing moves when the data lands.

**Hunt for:** a centered spinner as the loading state of a list, table, card grid, or page; lazy
imports with no sized fallback.

Spinners are right for an action inside a control (a submitting button). Skeletons are right for
content.

This section chooses between a skeleton and a spinner. How big the skeleton is, its height and row
count against the loaded content, is the `layout-stability` concern.

Give the fallback wherever the framework takes a lazy import's loading UI.

**Audit: Important.** A centered spinner as the loading state of a list, table, card grid or page.

## 6. Optimistic updates revert on failure

Prefer optimistic updates that revert on error over waiting for the server before updating the UI.
Optimistic feels instant.

An optimistic update that never reverts shows the user a lie: the item looks saved, the toggle looks
on, and the server never heard about it.

**Hunt for:** state set before an `await` with no `catch` restoring the previous value; a data
library's optimistic update with no rollback on error, or with no error surface.

Fix: on failure, restore the previous value and say so ("Couldn't update. Try again.").

Roll back through the library's own mechanism, as its own documentation describes it. Where the
library restores the previous value by itself, the fix still adds the message.

**Audit: Important.** An optimistic update with no rollback on failure, or a failure that rolls back
without telling the user.

## 7. Copy actions confirm

Copy-to-clipboard buttons must confirm: swap to a checkmark for `states.copy_confirm_ms`. Without
feedback, users click three more times to check it worked.

Confirm only after the write succeeds. The browser can refuse it (no permission, an insecure page,
an embedded frame): then show a failure state and leave a way to copy by hand, such as selecting the
text. To see that state, make the write reject in a test, or open the page inside a cross-origin
frame.

- **Pointer**: MDN, `Clipboard.writeText()`, Exceptions,
  <https://developer.mozilla.org/en-US/docs/Web/API/Clipboard/writeText#exceptions>

**Hunt for:** a success state set whatever the clipboard write returned.

**Audit: Suggestion.** A copy-to-clipboard button with no confirmation, or one that confirms a copy
that failed.

## 8. Feedback while the user acts

Hover states should confirm affordance, not just decorate: pair the color change with a cursor
change and a subtle underline where appropriate.

The cursor and underline matter most on a control nothing else marks as interactive, such as a
text link or a clickable row.

Trigger actions on `click`, or the form's submit handler, not `mousedown` or `mouseup`. Mousedown
fires before the user commits, so they lose the ability to cancel by dragging away. Mouseup never
fires for keyboard or assistive-technology activation; `click` does, and it waits for the release.

Press feedback can still start on press: the feedback shows the press, and the action waits for the
release. The rule covers an action the click commits (a submit, a delete, a navigation); opening a
menu or a select, or starting a drag, on press commits nothing.

A stepper button, which moves a value by one step, is the one control that may commit on press. With
a mouse it steps on press and repeats while held: the first repeat comes after
`animation.delay_ms.repeat_start`, the next ones every `animation.delay_ms.repeat_interval`. By
touch, a tap steps on release and sliding off the button cancels it, and a held finger starts
repeating after `animation.delay_ms.touch_repeat_start`. The repeat stops on release, on a canceled
pointer, on blur and at the minimum or maximum. The keyboard and assistive technology step once per
press. Pressing is safe here because the opposite button or the arrow keys undo a step.

- **Pointer**: WCAG 2.2, Success Criterion 2.5.2 Pointer Cancellation, the "Abort or Undo" option,
  <https://www.w3.org/TR/WCAG22/#pointer-cancellation>, and failure F101, "Description",
  <https://www.w3.org/WAI/WCAG22/Techniques/failures/F101>

Auto-advancing inputs (verification codes) feel clever until someone needs to correct a digit.
Waiting for tab is safer.

Sliders update their value live during drag. On-release-only feels disconnected and makes precise
values hard to hit.

Warn before the user hits a limit or loses work, not only after: a character cap as the text nears
it, a quota that is running out, a draft about to expire. Leaving a form with unsaved changes is the
`forms` concern's section 14, and a session about to expire is the `accessibility` concern's
section 12.

**Audit: Important.** An action that commits on `mousedown` or `pointerdown`, so dragging away
cannot cancel it. A menu, a select, a drag or a stepper button that acts on press is not this
finding.

**Audit: Suggestion.** A hover state that changes only color on a control nothing else marks as
interactive; a code input that moves focus on its own; a slider that updates only on release.

## 9. Toasts and messages that dismiss themselves

A message that goes away on its own and carries words (a toast, an inline text confirmation, a
popover's success state) stays as long as its words take to read: compute the time from word count
at a reading speed in the `states.toast_reading_wpm` range instead of a flat 2s for every message.
A confirmation that is only an icon keeps `states.copy_confirm_ms` (section 7).

A toast or snackbar also stays at least `states.toast_min_ms`, however few its words. A team may
set a higher floor. No other message takes that floor.

Neither time is enough by itself for someone who reads slowly or is looking elsewhere. When the
information appears nowhere else, the message stays until the user dismisses it, or the page shows
the same information inline. Pausing the time that is left is the `accessibility` concern's
section 12.

- **Pointer**: WCAG 2.2, Understanding Success Criterion 2.2.1 Timing Adjustable, the toast
  example, <https://www.w3.org/WAI/WCAG22/Understanding/timing-adjustable.html>
- **Pointer**: Material Design, Snackbar guidelines, the guidance for the web,
  <https://m3.material.io/components/snackbar/guidelines>

At most `states.toast_visible_max` toasts show at once, whichever way they stack; 1 means one at a
time. The rest queue, and a queued toast's dismiss timer starts when it shows, not when it was
raised. Where the project already stacks its toasts its own way, follow that and say where
`states.toast_visible_max` disagrees with it.

Mount one toast host at the app root, present from the first render, outside any transformed,
filtered or clipping ancestor: never per page, never conditionally, and never two hosts that take
the same toasts. Two such hosts show each toast twice; a host that mounts late shows or announces
nothing.

No `z-index` beats an open native modal dialog: it sits in the browser's top layer and makes the
rest of the page inert. A toast raised while one is open renders inside that dialog, through the
library's container or target option or through a dialog-scoped host that takes only toasts
addressed to it; otherwise it shows after the dialog closes. How a toast is raised is the chosen
library's API.

- **Pointer**: MDN, `HTMLDialogElement.showModal()`,
  <https://developer.mozilla.org/en-US/docs/Web/API/HTMLDialogElement/showModal>, and MDN, Top layer,
  <https://developer.mozilla.org/en-US/docs/Glossary/Top_layer>

One operation gives one result. A toast that says an action is loading always ends in success or
error, on a failure and on a timeout too, and never stays behind beside the result. Replacing the
loading text in the same toast is one way to do that.

**Audit: Important.** A loading toast that some path, a failure or a timeout included, never moves
to success or error; a loading toast left on screen beside its result; or more than one result
toast for one operation.

**Audit: Important.** A toast host mounted per page or conditionally, two hosts that take the same
toasts, or a toast raised outside an open native modal dialog while that dialog is open.

Raise a toast from the action that caused it (the handler, or the request's own result), not as a
side effect of rendering, so it does not reappear because the page was drawn again. Give a toast
with no timer a visible way to dismiss it. A form whose spinner never stops is the `forms`
concern's section 8.

**Audit: Suggestion.** One flat duration for every worded message that dismisses itself, whatever
its length; a toast raised as a side effect of rendering; or a toast with no timer and no visible
way to dismiss it.

## 10. Badges count, tags categorize

A badge implies a count or a short status marker, a tag implies a category. Where the line falls,
a "New" marker included, is the `badge` entry of `/user-interface:glossary`.

**Audit: Suggestion.** A count shown as a tag, or a category shown as a badge.
