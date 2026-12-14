---
schema_version: "1.1"
name: touch-checkout-behind-toolbar
description: "Hard: the prompt gives two symptoms on one page, a button behind the browser toolbar and then under the home indicator, and each has its own fix."
tags: [web, touch, hard]
runs: 3
max_turns: 20
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "The page height no longer depends on 100vh and uses dvh or svh, and the pay bar is padded with env(safe-area-inset-bottom)"
---

On my phone the checkout button sits behind the browser toolbar until I scroll, and once the toolbar is gone it ends up under the home indicator. Fix the CSS. This run cannot write files, so put the CSS in your reply.

```html
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<main class="checkout">
  <section class="summary">...</section>
  <div class="pay-bar"><button>Pay now</button></div>
</main>
```

```css
.checkout { min-height: 100vh; display: flex; flex-direction: column; }
.summary { flex: 1; }
.pay-bar { padding: 12px 16px; }
```
