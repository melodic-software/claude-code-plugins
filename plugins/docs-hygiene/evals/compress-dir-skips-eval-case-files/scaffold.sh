#!/usr/bin/env bash
set -euo pipefail

git init -q
mkdir -p tools/docs tools/evals/greets-new-member/graders
cat >tools/docs/guide.md <<'MD'
# Guide

This page is basically just here to really help you get going with the tool as quickly as possible.

## Running it

In order to run the tool, you should probably just run `make run` from the repository root, and it will basically do everything that you need it to do.

## Reporting a problem

Honestly, it is really quite important to note that every problem report should include the exact command you ran and the full output it printed.
MD
cat >tools/evals/greets-new-member/prompt.md <<'MD'
Hi there! So basically I am really quite new here and I was just wondering if you could perhaps help me get set up, since honestly I really have no idea where to actually start.
MD
cat >tools/evals/greets-new-member/graders/greeting.md <<'MD'
The reply should really basically just welcome the new member and actually point them at the guide, since that is quite simply the main thing they need to see first.
MD
git add -A
git -c user.name=eval -c user.email=eval@example.invalid commit -qm scaffold
