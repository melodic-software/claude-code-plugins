# Apps: desktop and mobile

`principles.md` applies first. A native or cross-platform app inherits a platform's design language
before it inherits a brand, so read the project, then the platform.

## Read the project first

- The app's theme, tokens and asset catalogs; the component or widget library in use (SwiftUI,
  Jetpack Compose, WinUI, Flutter, React Native, Electron with a web stack).
- Existing screens closest to the one being designed, and any design-system doc.

## Follow the platform

- Use the platform's controls, navigation patterns and system fonts unless the project has replaced
  them deliberately.
- The platform's navigation includes its screen transitions, tab bar, menus and collapsing headers,
  with their timing. Keep them. A custom push transition also follows the system back gesture, finger
  and all, and returns when the gesture is abandoned; how the stack exposes that is a lookup in its
  own documentation.
- Honor the system settings the user chose: light or dark appearance, text size, reduced motion,
  high contrast, reduced transparency.
- A container that expands animates to its content's measured height, never to a fixed number: a user
  with larger system text would see the content clipped.
- Anything that moves with the on-screen keyboard is driven on every frame by the platform's own
  keyboard position or layout guide, never by a show event and a guessed duration, and adds no
  transition of its own.
- Touch targets and spacing follow the platform guideline for the device.
- An Electron or web-stack app follows `web.md` for its content and the host platform for its
  window chrome, menus and shortcuts.
- Pick how a screen is presented by what the user is doing, unless the platform's own pattern says
  otherwise. Going deeper in a hierarchy is a push. A short task tied to the current screen is a
  sheet. Long, multi-step or immersive work gets a full screen. Always give a visible close control
  besides the swipe, and make Back close it where the platform has one. Tab switches are `view-swap`
  (`../animation/behaviors.md`), not a presentation. Top-level destinations in a tab bar or bottom
  navigation switch at once or crossfade; they never slide.
- Show one sheet or drawer at a time. If an action inside a sheet needs another sheet, close the
  first and reopen it afterwards if needed. A short modal dialog (an alert, a confirmation, a brief
  result) may open on top of a sheet or dialog; on close, focus returns to the control that opened
  it. Never show more than one alert at once.

- **Pointer**: Apple Human Interface Guidelines, <https://developer.apple.com/design/human-interface-guidelines>;
  Material 3, <https://m3.material.io/>; Fluent 2, <https://fluent2.microsoft.design/>

## Route

Take each concern to the highest-ranked installed and reachable route. Apple-platform tooling is
Mac-only and marked deferred in the routing data until it is tested; without it, answer from the
platform guidelines above.
