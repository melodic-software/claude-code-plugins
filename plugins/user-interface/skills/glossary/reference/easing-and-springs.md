# Easing and spring terms

How speed changes over an animation, and motion driven by physics instead of a fixed duration. Each
entry gives the term, a definition, and the line between it and the term most often confused with
it.

## Easing: `easing`

### Easing: `easing`

The rate at which an animation speeds up or slows down.

**Versus:** duration is how long an animation takes; easing is how its speed changes over that time.

### Ease-in: `ease-in`

Starts slow, ends fast. Use for things leaving the screen for good, such as a modal closing or a
toast dismissed; a panel that leaves but stays nearby, such as a drawer, exits on the curve it
entered with. On entrances, it feels reluctant.

Web: a custom accelerate curve from the ease-in family, kept short, rather than the bare `ease-in`
keyword.

**Versus:** ease-out starts fast and ends slow, the curve for entrances; ease-in is the curve for a
permanent exit.

### Linear: `linear`

Constant speed. Reserved for spinners, progress fills and marquees.

**Versus:** every eased curve changes speed; linear never does.

### Asymmetric easing: `asymmetric-easing`

A curve that speeds up and slows down at different rates. Real motion is asymmetric, which is why it
reads better than a symmetric curve. The typical shape is a short, gentle ease-in and a longer,
stronger ease-out; Ease, below, is one.

**Versus:** ease-in-out is the symmetric curve; asymmetric easing speeds up and slows down at
different rates.

### Ease-out: `ease-out`

Starts fast, ends slow. The default for enters, toggled exits, and on-screen motion that directly
answers the user's action.

**Versus:** ease-in starts slow and suits only permanent exits; ease-out suits enters, toggled exits
and what the user's action sets moving on screen.

### Ease-in-out: `ease-in-out`

Slow, fast, slow. Good for motion that begins and ends on screen and that the user did not directly
cause, such as a layout shift, and for rotation in place, such as a chevron or a dial.

**Versus:** ease-out is for things arriving and for motion that answers the user's action;
ease-in-out is for on-screen motion the user did not cause and for rotation in place.

### Ease: `ease`

An asymmetric curve that starts faster than ease-in-out and spends longer slowing down.

Web: the CSS default, `cubic-bezier(0.25, 0.1, 0.25, 1)`.

**Versus:** ease-in-out speeds up and slows down evenly; ease is under way sooner and settles for
longer.

### Cubic-bezier: `cubic-bezier`

An easing curve you define yourself, with four numbers: the x and y of two handles. The ends are
fixed; the first handle shapes how the curve leaves the start, the second how it arrives. x is time,
so both x values stay between 0 and 1, and outside that range the curve is invalid. y is progress
and can go past the range: above 1 the curve can overshoot its target and below 0 it can dip back
before it starts, with no spring.

Named curves (quad, cubic, quart, expo, circ) are formulas; a cubic-bezier for one is a fit, and
easing collections fit the same name with different points, so say which collection a named curve
comes from.

**Versus:** a named easing keyword is a preset; a cubic-bezier is a curve you define.

## Spring animations: `spring-animations`

### Spring: `spring`

Gives you more natural motion by setting tension, mass, and damping instead of a duration.

**Versus:** an eased animation runs for a set duration; a spring settles when its physics say it
has.

### Bounce: `bounce`

A spring loose enough to overshoot its target and wobble back into it.

**Versus:** pop in is an entrance with overshoot; bounce is any spring loose enough to overshoot its
target.

### Velocity: `velocity`

How fast an element is moving and in which direction. Interrupt a spring and it carries that speed
into the next animation instead of starting from zero.

**Versus:** momentum is motion that keeps going after the input stops; velocity is the speed and
direction an element carries at any moment.

### Stiffness, damping & mass: `stiffness-damping-and-mass`

A spring consists of tension, mass, and damping.

Stiffness (tension): how strongly the spring pulls toward its target; higher feels snappier.
Damping: how quickly a spring settles; lower damping means more bounce. Mass: how heavy the element
feels; more mass is slower. At the same damping, more mass or more stiffness lowers the damping
ratio, which brings overshoot back.

**Versus:** response and damping ratio below are the designer-facing pair some platforms expose
instead of these three.

### Momentum: `momentum`

Motion that carries velocity, especially after a drag or interruption, like a flicked card that
coasts to a halt.

**Versus:** velocity is the speed and direction at one moment; momentum is motion that keeps going
after the input stops.

### Interruptible animation: `interruptible-animation`

An animation you can redirect mid-flight instead of waiting for it to finish.

**Versus:** a keyframed transition usually restarts or finishes first; an interruptible animation
changes course from where it is.

### Damping ratio

Damping as a ratio; 1.0 settles without overshoot, below 1.0 overshoots, and above 1.0 also settles
without overshoot, only more slowly.

**Versus:** damping is the raw resistance, which depends on stiffness and mass; the damping ratio
expresses it independent of them.

### Response

How quickly the spring tries to reach its target. Each platform maps it to a different parameter;
the platform's docs say which.

**Versus:** stiffness is the raw pull a physics spring is set with; response is the designer-facing
parameter, which platforms express differently.

### Perceptual duration

How long until a spring looks done, though it keeps settling by tiny amounts after that.

**Versus:** a duration ends an eased animation exactly; a spring's perceptual duration is when it
looks done.

## Sources

Ease and cubic-bezier store the web keyword's numbers and the limit on x.

- **Pointer**: when the points of a web easing keyword or the limits of a curve matter, fetch https://www.w3.org/TR/css-easing-1/#cubic-bezier-easing-functions live.
- **As of**: 2026-12-14
- **Recheck trigger**: a new CSS Easing Functions level changes the `ease` keyword or the range of x.

Response keeps one base definition for every platform; each platform's parameter differs.

- **Pointer**: when a platform's spring parameter matters, fetch https://developer.apple.com/documentation/swiftui/animation/spring(response:dampingfraction:blendduration:), https://developer.apple.com/documentation/swiftui/animation/spring(duration:bounce:blendduration:), https://developer.android.com/develop/ui/compose/animation/customize#spring and https://motion.dev/docs/spring#visualduration live; correlate with https://developer.apple.com/videos/play/wwdc2018/803/ and https://developer.apple.com/videos/play/wwdc2023/10158/.
