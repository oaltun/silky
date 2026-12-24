# Merge panels, menu, and eventbased examples

One app in `examples/panelsmenu/panelsmenu.nim` that keeps panels' panel
layout/manager UI and eventbased's render policy and counters, and adds menu's
menu bar above the panels.

## Capabilities

- **Panels layout** (from ../panels): split/tabbed areas, drag/drop panels,
  regenerate with R, tab selection.
- **Menu bar** (from ../menu): File/Edit/View/Help with submenus
  (Open Recent, Even More) and click handlers that log the action id.
  Drawn in the header band above the panel layout, which takes the rest of
  the window.
- **Event-driven rendering** (from ../eventbased): OnDemandRender mode,
  `needsFrame`/`nextFrameDelay` main loop that draws only when a frame is
  due, redraw counters (total + per second) shown in the GUI, and an async
  progress event that advances progress and calls `sk.requestFrame()`.

## Implementation notes

- The menu DSL does not capture menu items in the semantic tree, so the e2e
  tests click menu items by the coordinates the menu bar lays them out at
  (see `menuGeom` in tests/test.nim). Panel widgets are semantic and are
  clicked via `clickText`.
- In `silkyTesting` builds the event loop/async timer are skipped and
  `window.onFrame` is the raw drawing callback so tests can pump frames
  directly; real builds run the `needsFrame`-gated loop.

## Out of scope

- Changing panel semantics, menu keyboard navigation, window chrome.
