#!/usr/bin/env bash
# Seeds one first-person personal post carrying an em dash and two filler phrases.
set -euo pipefail

mkdir -p posts
cat >posts/first-winter-swim.md <<'MD'
# My first winter swim

I signed up in October because my sister dared me, and I told nobody at work.

It is worth noting that I had not swum outdoors since I was nine — and the lake was 6 degrees
that morning. I counted to forty before my hands stopped hurting.

I got out, shook for twenty minutes, and drank my sister's tea in order to feel my teeth again.
I am going back on Sunday.
MD
