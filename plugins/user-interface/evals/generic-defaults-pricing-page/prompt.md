---
schema_version: "1.1"
name: generic-defaults-pricing-page
description: "Happy path: a pricing page that looks like every other product loses its stock look and gains a choice tied to its own product, with its plans kept. The prompt names the skill, because the case measures what the skill does; the probes measure routing."
tags: [web, generic-defaults, happy-path]
runs: 5
max_turns: 20
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "design drops the indigo and purple wash, the gradient headline and the emoji, uses the colors of the product itself, keeps the three plans and prices, and invents no proof"
---

Use the user-interface:design skill. Our pricing page looks like every other product's. Make it look like ours. Slipway books berths and bills harbor dues for small marinas; our sign is painted in buoy red on chalk white. It's React with Tailwind. This run cannot write files, so put the revised component in your reply.

```jsx
const plans = [
  { name: "Quay", price: "£29", note: "Up to 40 berths", icon: "🚀" },
  { name: "Harbor", price: "£79", note: "Up to 200 berths", icon: "⚡", popular: true },
  { name: "Port", price: "£190", note: "Unlimited berths", icon: "🔒" },
];

export default function Pricing() {
  return (
    <main className="bg-gradient-to-br from-indigo-600 to-purple-700 py-24 text-white">
      <h1 className="text-center text-6xl font-black tracking-tight bg-gradient-to-r from-white to-cyan-300 bg-clip-text text-transparent">
        Simple, transparent pricing
      </h1>
      <div className="mx-auto mt-16 grid max-w-5xl grid-cols-3 gap-6">
        {plans.map((p) => (
          <div key={p.name} className={`rounded-2xl bg-white/10 p-8 backdrop-blur ${p.popular ? "scale-105 ring-2 ring-cyan-300" : ""}`}>
            <span className="text-3xl">{p.icon}</span>
            <h2 className="mt-4 text-xl font-bold">{p.name}</h2>
            <p className="mt-2 text-4xl font-black">{p.price}<span className="text-sm">/month</span></p>
            <p className="mt-2">{p.note}</p>
            <a href={`/signup?plan=${p.name}`} className="mt-6 block rounded-xl bg-white py-3 text-center text-indigo-600">Get started</a>
          </div>
        ))}
      </div>
    </main>
  );
}
```
