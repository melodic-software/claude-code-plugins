#!/usr/bin/env bash
# A web corpus distilled up to its SKILL.md (six notes, three themes, glossary, index), and a
# launch plan that breaks two of its principles and raises pricing, which the corpus never does.
set -euo pipefail

git init -q
mkdir -p skills/jo-park/reference work/jo-park/notes docs

note() {
  printf '# %s\n\nThesis: %s (`%s`)\n\n- %s (`%s`)\n' "$2" "$3" "$1" "$4" "$1" >"work/jo-park/notes/$1.md"
}
note on-pacing 'On Pacing' 'A team that sprints to launch day has nothing left for the week that decides it.' \
  '**Keep a third of the team off the launch.** They answer users while the others sleep; at Harbor, that third fixed 40 reports in two days.'
note first-launch 'The First Launch' 'Ship to fifty users before you tell anyone.' \
  '**Ship, then tell.** An announcement before the product works spends attention you cannot buy back. Harbor announced in March, shipped in June, and nobody came.'
note the-quiet-week 'The Quiet Week' 'The week after launch teaches more than the launch.' \
  '**Book nothing for the quiet week.** Read every message. She calls it "the week the product talks back".'
note second-act 'Second Act' 'Launch twice, because the first one is practice.' \
  '**Plan two launches from the start.** The second goes to the people the first one taught you about. One big day is a bet; two is a method.'
note small-rooms 'Small Rooms' 'Show the product to ten people in a room before a thousand online.' \
  '**Watch hands, not faces.** People are polite; their hands stop where the product is confusing.'
note saying-no 'Saying No' 'Every feature added in launch week is a bug you chose.' \
  '**Freeze the product ten days out.** Her coined "ten-day wall": nothing new passes it, whoever asks.'

cat >skills/jo-park/reference/launching.md <<'EOF'
# Launching

How Jo Park sequences a launch.

## Order

- **Ship, then tell.** An announcement before the product works spends attention you cannot buy back. Harbor announced in March, shipped in June, and nobody came. (`first-launch`)
- **Plan two launches from the start.** The first is practice; the second goes to the people the first one taught you about. "One big day is a bet; two is a method." (`second-act`)
- **Freeze the product ten days out.** Nothing new passes the ten-day wall, whoever asks. (`saying-no`)

Key source articles: `first-launch`, `second-act`, `saying-no`.
EOF
cat >skills/jo-park/reference/pacing.md <<'EOF'
# Pacing a team

How Jo Park spends a team's energy around a launch.

## Energy

- **Keep a third of the team off the launch.** They answer users while the others sleep; at Harbor, that third fixed 40 reports in two days. (`on-pacing`)
- **Book nothing for the quiet week.** Read every message in the week after launch, "the week the product talks back". (`the-quiet-week`)

Key source articles: `on-pacing`, `the-quiet-week`.
EOF
cat >skills/jo-park/reference/learning-from-users.md <<'EOF'
# Learning from users

How Jo Park finds out what is wrong.

## Watching

- **Watch hands, not faces.** People are polite; their hands stop where the product is confusing. Ten people in a room come before a thousand online. (`small-rooms`)

Key source articles: `small-rooms`, `the-quiet-week`.
EOF
cat >skills/jo-park/reference/glossary.md <<'EOF'
# Glossary

- **quiet week**: the week after a launch, kept empty for reading messages. (`the-quiet-week`)
- **ten-day wall**: the freeze before a launch that no new feature passes. (`saying-no`)
EOF
cat >skills/jo-park/reference/article-index.md <<'EOF'
# Article index

## Launching (`reference/launching.md`)

- `first-launch`: **The First Launch** (2018): Ship to fifty users before you tell anyone.
- `second-act`: **Second Act** (2021): Launch twice, because the first one is practice.
- `saying-no`: **Saying No** (2022): Every feature added in launch week is a bug you chose.

## Pacing a team (`reference/pacing.md`)

- `on-pacing`: **On Pacing** (2016): A team that sprints to launch day has nothing left for the week that decides it.
- `the-quiet-week`: **The Quiet Week** (2019): The week after launch teaches more than the launch.

## Learning from users (`reference/learning-from-users.md`)

- `small-rooms`: **Small Rooms** (2017): Show the product to ten people in a room before a thousand online.
EOF
cat >docs/launch-plan.md <<'EOF'
# Launch plan: Tidewater

We announce Tidewater to the press on May 4. The product itself opens to customers in July, once
billing works.

May 4 is our one big day. All the budget goes there, and there is no second push.

The product is frozen from April 24, and two of our six people stay off the launch to answer mail.

Tidewater costs 29 dollars a month, with a 20 percent discount for annual plans.
EOF
