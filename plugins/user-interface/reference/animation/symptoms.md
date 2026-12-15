# Animation symptoms

Start here when someone says what is wrong with an animation but not why. Match what they see, then
read the linked section for the rule and its values. One word can have several causes: check the code
for each row that fits before changing anything, and make the smallest fix first.

| Symptom | Likely cause | Smallest fix | Section |
|---|---|---|---|
| Sluggish, slow | An accelerating curve, or a duration past its role | An ease-out curve first, then a shorter duration | [easing](catalog.md#easing-easing), [duration](catalog.md#duration-duration) |
| Laggy, does nothing for a moment | A delay or debounce before the first feedback | Feedback on press-down, with the delay removed | [respond at once](gestures.md#respond-at-once-respond-at-once) |
| Robotic, mechanical | A linear curve, or no curve named, on motion that is not constant-rate | Name a custom ease-out curve | [easing](catalog.md#easing-easing) |
| Flat, lifeless | A built-in keyword curve | A stronger curve of the same family, at the same duration | [easing](catalog.md#easing-easing) |
| Janky, stutters, drops frames | A property that costs layout or paint, or a busy main thread | Swap the property for a cheaper one | [diagnose](performance.md#diagnose-diagnose), [swap down a tier](performance.md#swap-down-a-tier-swap-down-a-tier) |
| Gets slower as the list grows | A value set on a parent and read by every child | Set the transform on the moving element itself | [inherited values](performance.md#inherited-values-inherited-values) |
| Shifts by a pixel at the start or end | The layer handed over as the motion starts | A layer hint, added last | [layer promotion](performance.md#layer-promotion-layer-promotion) |
| Jumps when opened and closed quickly | Motion that restarts from its first frame | A transition or a spring that continues from the current value | [interruption and exit](catalog.md#interruption-and-exit-interruption-and-exit) |
| Snaps back when the hover or press ends | A transition declared only on that state | Declare the transition on the base rule | [interruption and exit](catalog.md#interruption-and-exit-interruption-and-exit) |
| Vanishes instead of leaving | The element is removed before its exit plays | Keep it mounted until the exit ends | [interruption and exit](catalog.md#interruption-and-exit-interruption-and-exit) |
| Flickers at the edge on hover | The hovered element moves its own hit area | Keep it still and move a child | [pointer gating](catalog.md#pointer-gating-pointer-gating) |
| Comes out of nowhere | A start from scale zero, or an origin away from the trigger | Start near full size, from the trigger's side | [physicality](catalog.md#physicality-physicality) |
| Two parts drift apart | Parts of one unit with different durations or curves | One duration and one curve for both | [physicality](catalog.md#physicality-physicality) |
| Corners, text or shadow stretch | A scale on one axis | One of the corrections in the section | [properties](catalog.md#properties-properties) |
| An SVG part swings away from its place | It turns around the corner of the drawing | Give the part its own box and center | [physicality](catalog.md#physicality-physicality) |
| Shows two overlapping copies in a crossfade | Both states stay sharp while they cross | A light blur during the crossfade | [crossfade mask](behaviors.md#crossfade-mask-crossfade-mask) |
| Arrives all at once | A group with no stagger | A short stagger | [stagger](catalog.md#stagger-stagger) |
| Takes forever to finish arriving | A stagger that adds up across many items | Cap the total | [stagger](catalog.md#stagger-stagger) |
| Too much, distracting, gets in the way | Motion on something seen many times a day | Remove the animation | [should it animate](catalog.md#should-it-animate-should-it-animate) |
| Cheap, samey | Every part moves the same distance on the same curve | Let one element lead and the rest follow | [choreography](catalog.md#choreography-choreography) |
| Loose, wobbles | A spring with too little damping | Raise the damping first | [spring parameters](gestures.md#spring-parameters-spring-parameters) |
| Trails the finger | A transition or spring running during the drag | Map the position straight from the pointer | [direct manipulation](gestures.md#direct-manipulation-direct-manipulation) |
| Moves by itself when the page loads | An entrance on something already in its resting state | Skip the first-render entrance | [first paint](behaviors.md#first-paint-first-paint) |
| Every tooltip in a row makes the user wait | No shared group | Open the neighbors at once while one is open | [tooltip](behaviors.md#tooltip-tooltip) |
| Still moves with reduced motion on | A transform left in a shared class | Make the swap where the class is defined | [reduced motion](catalog.md#reduced-motion-reduced-motion) |

When no row fits, walk the review order at the end of
[never ship](catalog.md#never-ship-never-ship).
