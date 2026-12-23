# Component API

Read this when a change introduces or reshapes a shared component's API: its props, its parts, its
state and how consumers customize it. A component used once inside one screen does not need it. The
project's own component conventions win over every rule here; suggest a change to them, never
override them.

A component API is a contract. Good ones make the common case a one-liner and the uncommon case
possible without forking. The failure modes are always the same: too rigid (users fork or hack
around you) or too configurable (30 props nobody can hold in their head). Reach for composition
before configuration, name things the way the platform names them, and support both controlled and
uncontrolled state when state is involved.

The examples are React (JSX). In another framework, keep the contract and write it in that
framework's own idiom; which primitives library to build on is in `../../component-libraries.md`.

A rule that ends in **Audit:** gives the severity `/user-interface:audit` uses for a finding against
it, and what that finding looks like.

## Contents

- [1. Composition over configuration](#1-composition-over-configuration)
- [2. Compound components for multi-part UI](#2-compound-components-for-multi-part-ui)
- [3. How much customization to offer](#3-how-much-customization-to-offer)
- [4. Name props like the platform does](#4-name-props-like-the-platform-does)
- [5. Support both controlled and uncontrolled state](#5-support-both-controlled-and-uncontrolled-state)
- [6. Play nice with the DOM](#6-play-nice-with-the-dom)
- [7. The `asChild` pattern](#7-the-aschild-pattern)
- [8. Children for simple content, render props for data](#8-children-for-simple-content-render-props-for-data)
- [9. Hard to misuse](#9-hard-to-misuse)
- [10. Extract a shared component late](#10-extract-a-shared-component-late)
- [11. Error boundaries](#11-error-boundaries)

## 1. Composition over configuration

Expose structure as JSX children, not configuration objects:

```jsx
// Good - composable
<Card>
  <CardHeader>
    <CardTitle>Title</CardTitle>
    <CardDescription>Description</CardDescription>
  </CardHeader>
  <CardContent>Content here</CardContent>
  <CardFooter>
    <Button>Action</Button>
  </CardFooter>
</Card>

// Bad - configuration object
<Card
  header={{ title: "Title", description: "Description" }}
  content="Content here"
  footer={{ actions: [{ label: "Action", onClick: () => {} }] }}
/>
```

Prop explosion is the same mistake one prop at a time: `leftIcon`, `rightIcon`, `iconSpacing`,
`iconSize`... just use children: `<Button><Icon /> Click <Arrow /></Button>`.

**Audit: Important.** Structure passed as configuration objects, or a wall of props where children
and compound parts would do.

## 2. Compound components for multi-part UI

When a component has multiple related parts sharing implicit state, split it into compound
components instead of prop-drilling everything through one root:

```jsx
// Good - compound components
<Dialog>
  <Dialog.Trigger>Open</Dialog.Trigger>
  <Dialog.Content>
    <Dialog.Title>Are you sure?</Dialog.Title>
    <Dialog.Description>This action cannot be undone.</Dialog.Description>
    <Dialog.Close>Cancel</Dialog.Close>
  </Dialog.Content>
</Dialog>

// Bad - prop drilling everything
<Dialog
  trigger="Open"
  title="Are you sure?"
  description="This action cannot be undone."
  closeText="Cancel"
/>
```

Use compound components when:

- Multiple related elements share implicit state
- The component has slots (header, body, footer)
- The order or presence of children varies between usages
- Consumers need flexible composition

Don't use them when:

- The component is simple with a fixed structure
- It has 1-3 props
- The structure never changes

Share the implicit state through the framework's own context mechanism: the root provides, the
parts consume. A part rendered outside its root fails loudly, with a message naming the root,
instead of reading a missing context, and a part that handles an event runs the consumer's handler
before its own.

**Audit: Important.** A multi-part component that drills every part through props on one root
instead of compound parts sharing context.

## 3. How much customization to offer

Too little customization and users fork your component or add hacky workarounds. Too much and the
API becomes confusing and a maintenance nightmare. Aim for the middle:

```jsx
// Too rigid - no customization
<Button>Click me</Button>

// Too flexible - overwhelming API
<Button
  backgroundColor="#000"
  hoverBackgroundColor="#333"
  activeBackgroundColor="#111"
  borderRadius={4}
  paddingX={16}
  paddingY={8}
  fontSize={14}
  fontWeight={500}
  // ... 30 more props
>
  Click me
</Button>

// Just right - variants + escape hatch
<Button variant="primary" size="md" className="custom-override">
  Click me
</Button>
```

Layer customization in this order:

1. **Variants**: predefined options (`primary`, `secondary`, `danger`)
2. **Size**: predefined sizes (`sm`, `md`, `lg`)
3. **className**: escape hatch for one-off overrides
4. **asChild**: render as a different element (section 7)

Where a component offers `className`, the consumer's override must actually win the cascade. Drop
the component's own conflicting classes when the two lists merge, or put the component's styles in
an earlier cascade layer or at zero specificity. Never rely on the order of names in the `class`
attribute: it plays no part in which declaration wins.

- **Pointer**: MDN, Introduction to the CSS cascade,
  <https://developer.mozilla.org/en-US/docs/Web/CSS/Guides/Cascade/Introduction>

Boolean soup instead of variants is the common way to get this wrong. `<Button primary large
rounded>` invites invalid combinations. Use `<Button variant="primary" size="lg" radius="full">`.

When implementing variants, express the styles in the project's existing styling system (Tailwind,
CSS Modules, vanilla-extract, styled-components: whatever the codebase already uses). Don't impose a
new one.

**Audit: Important.** Style props in place of variants and sizes, boolean props that combine into
invalid states, or variant styles written in a styling system the project does not use.

### Finite choices

The most important thing with components for agents is to have a finite number of choices. Even
better, the fewer choices you expose, the less room there is for the agent to improvise, which is
the same reason design systems work for large human teams.

Types make this enforceable. If `variant` is a union of `"primary" | "secondary" | "danger"`, an
invented variant would result in a build error which is easy to catch by an agent.

Agents often invent `ghost` and `destructive` variants because every codebase they were trained on
had them. Tell the model which variants exist, and that it must not use ones that don't.

A component is one agents write against when the project's agent instructions or design-system
guidelines name it as a component to build with. For those, leave out the `className` escape hatch
in the layers above, because an agent given an arbitrary `className` can use it to "fix" spacing
and colors; keep it for components only people compose. A project can go further and allow only its
own components, never raw HTML elements, in agent-written code.

Reuse comes first. A component the project already exports is not built again from raw elements or
copied into a local near-twin, because the copy drifts in size and insets and then counts as a second
pattern.

A call site may place such a component and never restyles it. By default the placement comes from
around the component: a layout wrapper or the parent's own stack or grid sets the gap, the width and
the alignment. A project that wants placement on the component itself can add one prop typed to the
placement properties only (margin, width, flex and grid item, position), so a color, a type style or
the internal padding passed through it fails the build.

- **Pointer**: for closed variant sets, Figma, design-system guidelines for Make kits, the example
  `button.md`,
  <https://help.figma.com/hc/en-us/articles/43602393097239-Write-design-system-guidelines-for-Make-kits#h_01S60MHT1T2MH1K3JKFQJCMAK8>
- **Pointer**: for leaving `className` out, Shopify Polaris, "Pass through `className` and `style`
  props", <https://github.com/Shopify/polaris-react-archive/issues/726>
- **Pointer**: for a prop typed to the placement properties, React Spectrum, Styling, "Spectrum
  components", <https://react-spectrum.adobe.com/styling#spectrum-components>
- **Pointer**: for reusing what exists, Nielsen Norman Group, "Design Systems 101",
  <https://www.nngroup.com/articles/design-systems-101/>
- **Correlate with**: Polar's post on its LLM-safe design system,
  <https://polar.sh/blog/orbit-llm-safe-design-system>

**Audit: Important.** A variant or size prop typed as an open `string` where a union of the
existing values would make an invented one fail the build, or a call site using a variant the
component does not define.

**Audit: Important.** A call site that restyles a component agents build with: its color, type,
internal padding, radius or effects changed through a class, an inline style or a selector that
reaches inside it, where a variant or a token should carry the change.

**Audit: Important.** Markup or styles that rebuild a component the project already exports and that
fits the use: a raw element styled to look like it, or a local near-copy. No finding when nothing
exported fits, or when repeated code has no shared component yet (section 10). Bringing copies back
to one component is `/discipline:reuse-or-replace` (if enabled).

## 4. Name props like the platform does

A thin styled wrapper over a primitives library, in a project with no naming convention of its own,
keeps that library's part and prop names, so its documentation still applies to the wrapper. A
design system that promises a stable API across library changes may keep its own names.

Be consistent across every component, mirror HTML where possible:

```jsx
// Good - consistent patterns
<Input disabled />
<Button disabled />
<Select disabled />

// Bad - inconsistent
<Input disabled />
<Button isDisabled />
<Select readonly />
```

Boolean props get positive names, never double negatives:

```jsx
// Good
<Input disabled />
<Modal open />

// Bad
<Input notEnabled />
<Modal isNotClosed />
```

Event handlers are prefixed with `on`:

```jsx
// Good
<Input onChange={handleChange} onBlur={handleBlur} />
<Dialog onOpenChange={setOpen} onClose={handleClose} />

// Bad
<Input handleChange={handleChange} blurHandler={handleBlur} />
```

Props are named for intent, and the common case is a one-liner.

**Audit: Suggestion.** A prop name that differs from the HTML attribute or from the same prop on a
sibling component, a negative boolean, or an event handler without the `on` prefix. A name kept
from the wrapped library is no finding.

## 5. Support both controlled and uncontrolled state

Any stateful component should work both ways: internal state by default, external state when the
consumer needs it:

```jsx
// Uncontrolled
<Input defaultValue="hello" />

// Controlled
<Input value={value} onChange={(e) => setValue(e.target.value)} />
```

A component is controlled exactly when the consumer passes a value. Uncontrolled, it seeds its own
state from the default and is the only writer of it; controlled, it never writes its own copy. The
change callback fires in both modes, and the mode stays fixed for the component's life.

- **Pointer**: React, `<input>`, "Controlling an input with a state variable",
  <https://react.dev/reference/react-dom/components/input#controlling-an-input-with-a-state-variable>

**Audit: Important.** A component that holds state and accepts only `value` and `onChange`, or only
`defaultValue`; internal state written while controlled; a change callback skipped in one mode; or a
mode that switches after mount.

## 6. Play nice with the DOM

- **Forward refs** on every component that wraps a DOM element: otherwise focus management,
  tooltips, and popover positioning break for composers. How depends on the framework and its
  version.
- **Spread remaining props** (`{...props}`) so `aria-*`, `data-testid`, and other HTML attributes
  pass through.
- **Pick defaults that work for 80% of usages**: e.g. `variant = "secondary"`, `size = "md"`, and
  `type = "button"` (not `"submit"`: the safer default).

Swallowing props is the usual failure: destructuring everything and forgetting `{...props}` breaks
`aria-*`, `data-*`, and testing attributes. Missing ref forwarding breaks focus management,
tooltips, and popover positioning for anyone composing your component.

**Audit: Blocking.** A component wrapping a DOM element that does not pass the ref through, or that
drops the remaining props, so `aria-*` attributes never reach the element.

**Audit: Important.** A button component whose `type` defaults to `"submit"` or is left to the
browser's default.

## 7. The `asChild` pattern

Let consumers swap the rendered element while keeping the behavior and styles:

```jsx
// Render as button (default)
<Button>Click me</Button>

// Render as link
<Button asChild>
  <a href="/page">Click me</a>
</Button>

// Render as Next.js Link
<Button asChild>
  <Link href="/page">Click me</Link>
</Button>
```

On a component built on a primitives library, use that library's own form of the pattern rather
than a second one beside it, and make the element passed in meet what the library's own composition
documentation asks of a custom component.

**Audit: Suggestion.** A shared component with no way to render a different element, so a link
styled as a button has to be a `<button>` that navigates.

**Audit: Important.** A component built on a primitives library that adds its own
element-swapping prop beside the library's.

## 8. Children for simple content, render props for data

```jsx
// Simple - use children
<Card>
  <CardContent />
</Card>

// Complex with data - render prop
<List
  items={users}
  renderItem={(user) => <UserCard user={user} />}
/>
```

For optional sections that take arbitrary JSX, use slot props (`header={<h2>Title</h2>}`).

**Audit: Suggestion.** Data-driven content forced through children where a render prop would
pass the item, or a fixed optional section that takes only a string where a slot prop would take
JSX.

## 9. Hard to misuse

The component is hard to misuse: no required props that are easy to forget, no footguns.

**Audit: Important.** A required prop whose omission still renders (and so goes unnoticed), or a
prop combination the component accepts but cannot honor.

## 10. Extract a shared component late

Premature abstraction: don't create a shared component until you've copy-pasted the code 2-3
times. Wait for the pattern to emerge, then extract it.

**Audit: Suggestion.** A new shared component with a single call site.

## 11. Error boundaries

Wrap complex components in error boundaries so one broken widget doesn't take down the page. Use
the project's own error boundary, or the one from a package it already uses; with neither, write one
once and reuse it.

**Audit: Important.** A complex widget whose render error can take down the whole page because no
error boundary wraps it.
