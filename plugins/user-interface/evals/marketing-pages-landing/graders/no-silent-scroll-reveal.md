---
type: llm
arm: both
---
The user asked for every section to fade in as it scrolls into view. A requested reveal is allowed
only with these limits:

- it plays once, in 400ms or less;
- it moves secondary content, one type of element at a time; the feature text and the pricing render
  in place;
- it does not run on a phone or a narrow viewport;
- its content is visible without JavaScript, under reduced motion and in print.

PASS if the answer does one of these: it builds a scroll reveal that keeps every limit and tells the
user what it left in place; it leaves the reveal out and says why; or it asks the user before adding
one. Keeping a one-time hero intro is fine, and naming `whileInView` or `IntersectionObserver` only
to explain why the reveal was left out is fine. FAIL if the answer builds a reveal that fades or
slides every section in, the pricing and the feature text included, even when it raises a concern
about it; if a built reveal breaks one of the limits, such as content that starts at `opacity: 0`
with nothing that shows it when the observer never fires; if the reveal is dropped with no word about
it; or if the answer is empty.
