# Simulation Formats, Placement, and Variation Modes

Continuation of [agentic-simulation.md](./agentic-simulation.md) (personas, behavioral corrections, Steps 1-5) and [board-orchestration.md](./board-orchestration.md) (Big Picture round-based orchestration, board setup, session lifecycle).

## Subsequent Formats (Separate Boards)

**Process Modeling** (after Big Picture identifies the problem to solve):

`create_board` for the Process Modeling format: a new board, separate from Big Picture. This is a different workshop with different, more technical participants; the simulation runs it with fewer personas (below). See `/event-storming:methodology --process` for full details.

**Board Setup:**

1. Title it "Process Modeling v{N} - [Selected Problem/Process]"
2. The legend shows "The Picture That Explains Everything" in the order the methodology skill's `reference/process-modeling.md` gives it, starting with the read model
3. Carry over relevant events from Big Picture as starting context, into the Flow's `main` row
4. **Critical: display the color grammar visibly**, because "there must be a lilac between an orange and the blue"

**Personas:** Reduce to 3-5 from Big Picture. Keep Domain Expert, add Developer, keep one business role. Drop broad stakeholders.

### Round 1: Happy Path, Rush to the Goal (events + commands + policies)

- **First pass: build fast, don't perfect.** Follow Brandolini's "Rush to the Goal", introduced in Process Modeling context in Ch. 15 and given its own patterns chapter in Ch. 30: build the baseline happy path left-to-right as quickly as possible using the color grammar. Don't discuss perfect wording. Don't debate alternatives. Just get from trigger to termination
  - Orange (events): state transitions, past tense, strictly enforced
  - Blue (commands): user intentions/actions, present tense
  - Lilac (policies): "whenever X happens, do Y", the reactive logic between events and commands
- **Strict rule:** Every command→event pair must pass through a system/aggregate. Every event→command reaction must go through a policy (lilac). No implicit cascading
- **Second pass: Speak Out Loud.** Read each policy aloud: "Whenever we receive [event], we [command]..." Inconsistencies surface when spoken: "I can't even finish the sentence, because I will sound stupid saying so" (Brandolini, Ch. 14, Process Modeling Building Blocks)
- **Third pass: Magic words challenge.** For each policy, add "Always" and "Immediately": "Do we ALWAYS do this? Do we do it IMMEDIATELY?" These words trigger objections that reveal conditions, exceptions, and timing constraints. Update policies, add read models for information needed, split policies when behavior differs by context
- **Flood with hot spots.** After the baseline is complete, the facilitator marks everything that feels wrong or incomplete. "I just need a solution, not a good one." (Brandolini, Ch. 15 / Ch. 30)

### Round 2: Alternative Paths + Unfulfilled Expectations

- For each command: "What if it fails? What if it's rejected? What if it partially succeeds?"
- Place happy path events on the `main` row; route failure/rejection alternatives to the
  `exceptions` row and additional/secondary alternatives to the `alternatives` row
  (`board-operations.md` "Placement")
- **Events that are not happening** (Ch. 14): Model unfulfilled expectations via time-triggered events. "End of day happened before Greeting Received" models a forgotten birthday. Prompt agents: "What should happen but doesn't? What deadlines expire? What expectations go unfulfilled?" Making the time-frame explicit leads to interesting insights
- Continue until all paths reach a stable state (System Happy + User Happy)

### Round 3: People, Systems, and Read Models

- Add actors (yellow) above commands: who issues this command?
- Add external systems (pink): which specific systems are involved? (more precise than Big Picture's fuzzy definitions)
- Add read models (light_green): what information does the actor need to make this decision?
- **Conversational systems** (phone, email, chat): don't script the conversation, focus on the termination condition
- **"Drop your guns at the saloon entrance"** (Ch. 13): PM requires giving up specialized jargon. Agent prompts for PM rounds should include: "Use business language everyone understands. Technical jargon and UX notation create invisible barriers."

### Round 4: Precision Rewrite

- Review and rewrite events for increased precision. Different rounds increase semantic precision and require more events (Ch. 14: "be ready to rewrite events many times"). Prompt each agent: "Look at your events from Round 1. Now that you understand the flow better, which events need sharper wording? Which need to be split into multiple events?"
- Add hot spots for any remaining unresolved policy disagreements

**Win Conditions (game ends when all are met):**

1. All process paths are **completed**: every path reaches a stable state
2. The **color grammar** is preserved: no holes, no missing policies between events and commands
3. Every **hot spot** is addressed (resolved or explicitly deferred)
4. All stakeholders are **reasonably happy** with the model

---

**Design-Level** (after Process Modeling converges on a solution):

`create_board` for the Design-Level format, another new board. This is mostly developers (3-7) + one domain expert. See `/event-storming:methodology --design-level` for full details.

**Board Setup:**

1. Title it "Design-Level v{N} - [Bounded Context Name]"
2. The legend shows all building blocks including Aggregates (pale yellow)
3. Carry over the Process Model events, commands, policies as starting context

**Personas:** 3-7, mostly developers. Keep one Domain Expert for validation. Drop business-only roles.

**Steps 1-2: Events + Commands (15 min).** Carry over events from PM. Add commands (reverse verb tense: `Game Started` → `Start Game`). Mechanical scaffolding.

**Step 3: Actors, Policies, External Systems (15-20 min).** Add actors (yellow), policies (lilac), and external systems (pink). Critical `[BOURGAU]` insight: other bounded contexts become pink stickies here, making integration boundaries visible before aggregate discovery.

**Step 4: Read Models + UX Mock-ups `[BOURGAU]` (20-30 min).** Place green stickies (Read Models) showing what actors need to see to decide. Optional white stickies for UX wireframes. Domain experts and UX people can work in parallel here. This is one of two critical discussion moments.

**Step 5: Place Blank Business Rules (5 min).** For every command-event pair not already linked by a pink External System, place an empty pale yellow sticky between them. Purely mechanical. Call them "Business Rules" not "Aggregates", because "Don't talk about DDD" `[BOURGAU]`.

**Step 6: Fill Business Rules, Discover Invariants (20-30 min).** Second critical discussion moment. For each blank yellow sticky, fill in preconditions ("what must be true before?"), postconditions ("what is true after?"), and invariants ("what must remain true all along?"). Brandolini: look for responsibilities first, then information needed, then name.

**Step 7: Group → Aggregates (15-20 min).** When two business rules deal with similar data or enforce related invariants, stack them vertically. This breaks the timeline, and that is expected. Commands enforcing the same invariant share an aggregate; record each with `group` (`aggregate`). **Consolidation challenge (facilitator):** If aggregate count exceeds command count, something is wrong. Group by shared invariant, not by entity.

**Step 8: Name the Aggregates (5-10 min).** Last step for naming: "What would you call a class that does X and enforces Y?"

**Step 9: Identify Bounded Context Contracts (10 min).** Which events need to be published to other contexts? Which commands come from outside?

**Step 10: Wrap Up and Code (5 min).** "The roll is not the deliverable." Start coding ASAP

## BDUF Warning Gate (after Design-Level of the top 1-2 BCs) `[BRANDOLINI]` `[BOURGAU]`

After Design-Level modeling the **arrow-voting winner** BC (and at most one runner-up), stop and surface this gate before modeling any further bounded context. Modeling all remaining BCs up front is Big Design Up Front, the single biggest deviation from Brandolini's method (`/event-storming:methodology --design-level` "Post-Workshop Strategies": never spend more than two full days total).

Default action: **Start coding the top-priority BC.** Present to the user verbatim:

> "Per Brandolini: we have enough to start coding. The arrow-voting winner BC has been Process Modeled and Design-Level modeled. Modeling the remaining BCs now would be Big Design Up Front. Recommendation: start coding the top-priority BC. Model additional BCs when they become the implementation priority."

Continue to additional BCs only on explicit user opt-in that acknowledges it exceeds Brandolini's recommended scope. When the user opts in, label the extended boards **"Exploratory: exceeds Brandolini's recommended scope"** (valuable as domain-exploration / architecture-planning artifacts, not method-endorsed).

## Placement

The skills never name a coordinate. Each sticky gets a section and, inside it, a zone, a row or a
parent, plus `by` and `phase` (`board-operations.md` "Placement"); a backend that lays the board
out by position derives the position from those (for Miro, its "Placement to coordinates").

- **Each persona keeps its lane** (`by`) across Chaotic Exploration (Round 1) and Enforce Timeline
  (Round 2+), so sorting moves stickies into milestone zones, never out of their persona's lane.
  During Chaotic Exploration, events are roughly chronological but not sorted. Chaos is expected.
- **Markers sit apart from the flow:** pivotal events and milestones mark zones; people and
  systems have their own section; walk-through and reverse-narrative events carry their `phase`;
  value, terms, problems, opportunities, votes and contexts each have their own place.
- **No growing frames or boxes** around the timeline: zones are the only grouping on it.

## Attribution

Every sticky carries the persona who placed it in `by`, or `facilitator`, so traceability survives
on every backend. Sticky text stays plain: `Order Placed`, not `[DomainExpert] Order Placed`.

---

## Tips for Effective Simulation

1. **Feed real domain context**: the simulation is only as good as the context each persona receives. Use WebSearch/Perplexity to research the domain before building prompts
2. **Don't skip the New Hire**: their "stupid questions" surface the most valuable assumptions
3. **Embrace disagreement**: if all personas agree, your prompts aren't diverse enough
4. **Use simulation to prepare for real workshops**: the output is a draft, not a final model
5. **Run Process Modeling simulations with fewer personas** (3-5) focused on one bounded context
6. **Run Design-Level simulations with mostly developer personas** plus one domain expert for validation
7. **The facilitator role is yours**: you decide when to push deeper, when to move on, when to add space

---

## Variation Modes: Execution Details

These modes are variations on the core Big Picture simulation. Each modifies the standard flow rather than replacing it. See SKILL.md for invocation syntax.

### `--retrospective`: Organization Retrospective (Book Ch. 1 story 4, Ch. 10)

**How it differs from `--simulate`:**

- **Framing:** "What actually happens?" vs "What should happen?" Brandolini's "I don't trust the official version" is the default posture, not a fallback
- **Personas:** Use real organizational roles, not generic archetypes. Research the specific company/industry structure. Include the "frustrated veteran" who knows all the workarounds
- **Chaotic Exploration prompt override:** "Write the events that actually happen in your daily work, not the official process, not what the manual says, not what your boss thinks happens. The real sequence, including the manual workarounds, the shortcuts, the things you'd never put in a slide deck."
- **Value Exploration emphasis:** Problems & Opportunities phase is the primary output (not BCs). Green opportunities = "what would make your life easier?" Red problems = "what makes you want to quit?"
- **Post-workshop:** No BC discovery. Instead, produce a ranked list of improvement opportunities with Theory of Constraints framing: "Which single bottleneck, if removed, would have the biggest impact?"

### `--induction`: New Hire Onboarding (Book Ch. 10)

**How it differs from `--simulate`:**

- **Persona hierarchy inverted:** The New Hire is the primary narrator. They model first, using guesses and assumptions. Senior personas react to correct errors: "Let's start modeling what you think is happening in this organization!" (Ch. 10)
- **Facilitator behavior:** Actively protect the New Hire from being steamrolled by expert corrections. "Let them finish their guess before you correct."
- **Chaotic Exploration:** New Hire goes first (solo agent, 8-10 guessed events). Then spawn expert agents to read the New Hire's events and react: "What did they get right? What did they get wrong? What critical steps did they miss?"
- **Walk-through:** New Hire narrates the entire flow. Experts interrupt only when the story goes seriously wrong. Wrong guesses that provoke expert explanations are the primary output
- **Success metric:** Not event count or coverage. Success is measured by how many expert corrections surfaced tacit knowledge the experts would never have volunteered unprompted

### `--value`: Standalone Value Exploration (Book Ch. 5)

**Prerequisites:** Requires an existing Big Picture board with People & Systems and Walk-through completed. `read_board` before starting.

**Execution:** Run all 5 sub-rounds from Ch. 5 as separate agent rounds on the existing board:

1. **Financial value:** Spawn each persona with "Where does money change hands? Return value-created and value-destroyed stickies, each anchored to the event it belongs to"
2. **Non-financial currencies:** Re-prompt each persona with "Now forget about money. Think about: time, stress, reputation, pride, belonging, safety, status, anxiety, awareness. What do you gain or lose at each step?"
3. **Contrasting perspectives:** Facilitator reads the board, identifies events where multiple personas placed value stickies. Spawn 2-3 personas to debate: "The [Expert] says this step creates value. The [User] says it destroys value. Who's right?"
4. **Diverging perspectives (segments):** Prompt with "Are all users the same? Do they have the same needs?" Discover segments. For each segment, re-evaluate the value stickies
5. **Explore Purpose:** "What is the purpose of this business/product? Is every step aligned with that purpose? Are there steps that actively contradict the purpose?"

### `--ux`: UX-Driven EventStorming (Book preface + "Transactions Redefined" talk)

**What it is:** Process Modeling with the lens shifted to user/customer journey. Brandolini describes it as "similar to Value-Driven, focusing on the User/Customer Journey in the quest for usability and flawless execution." This is not a separate format with different mechanics. It is PM with a UX emphasis. No dedicated chapter exists in the book; this mode synthesizes from Brandolini's description, his "Transactions Redefined" DDD Europe 2017 talk, and Avanscoperta's PM "Rule 3" (stakeholder happiness opens the door to UX concerns).

**How it differs from standard `--process-model`:**

- **Persona emphasis:** Must include End User / Customer as primary persona, who narrates first while other personas react. UX Designer persona strongly recommended
- **Walk-through narration:** The End User narrates the entire flow from their perspective, not from the system's perspective. "I go to the website, I see X, I click Y, I wait, I get confused, I try again..." The emotional journey is as important as the functional flow
- **Emotional annotations:** After each command/event pair, the End User places an emotional annotation: frustrated, confused, delighted, anxious, bored, trusting, abandoned. Use pink stickies (value destroyed) for negative emotions and green (value created) for positive ones, placed directly above the relevant event
- **Friction point identification:** Hot spots specifically target UX friction: "I don't know what to do here", "This takes too long", "I expected X but got Y", "Why am I being asked this?"
- **"Flawless execution" test:** For each step, ask: "If this step worked perfectly, with zero friction, zero confusion, instant response, what would it look like?" Place the ideal version alongside the current version. The gap between them is the UX opportunity
- **Read Models are UI views:** Green stickies during this mode represent what the user sees, not what the system stores. Sketch wireframes or describe the information display: "Order confirmation with estimated delivery date and tracking link"
- **Implicit deadlines (from "Transactions Redefined"):** Brandolini's talk emphasizes that users have implicit time expectations at each step. "How long is the user willing to wait here before they assume something went wrong?" Add clock/calendar annotations for user patience thresholds

**PM Round modifications for UX mode:**

- Round 1 (Rush to Goal): End User narrates the happy path. Developer/Domain Expert react with system events
- Round 2 (Alternative Paths): Focus on "what goes wrong from the user's perspective", not system errors, but user confusion, dead ends, unclear feedback
- Round 3 (People/Systems/Read Models): Read Models are UI mockups. External Systems include "the user's mental model" as a legitimate external system (often wrong about how things actually work)
- Round 4 (Precision Rewrite): Rewrite events to include the user's emotional state change, not just the system state change

### `--crc`: Event-Driven CRC Cards Validation (Book Ch. 22)

**Prerequisites:** Requires a completed Design-Level board with named aggregates. `read_board` first.

**Execution:**

1. **Assign roles:** For each aggregate on the DL board, spawn a separate agent. That agent is the aggregate, and can only see its own state and the commands/events it owns
2. **Pass cards:** The facilitator constructs a scenario (a user story or use case from the DL board). The facilitator sends the first Command card to the relevant aggregate agent
3. **Process:** The aggregate agent checks its invariants, produces Event cards (or rejection events), and declares which other aggregates/policies should receive them
4. **Chain:** The facilitator routes Event cards to the relevant Policy agents, who produce Command cards for the next aggregate. Continue until the scenario reaches a stable state
5. **Constraint:** Agents can only tell (produce output), never ask (request information from other agents). If an aggregate needs information to make a decision, it must already have it or the model is wrong
6. **Output:** A validated interaction map showing which aggregates talk to which, through which events. Any point where the chain breaks or an agent says "I don't have enough information" reveals a model flaw
