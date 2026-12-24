# Panels + Menu + Event-Driven Rendering

This example merges three Silky examples:

- `../panels`: split/tabbed panel layout, drag/drop panels, regenerate with R
- `../menu`: File/Edit/View/Help menu bar with submenus and click actions
- `../eventbased`: OnDemandRender mode, needsFrame/nextFrameDelay main loop,
  redraw counters, and an async progress event that requests a redraw

Menus are drawn in the header band above the panel layout, which takes the
rest of the window. Nothing is drawn on a timer: the loop waits for input,
geometry changes, or an explicit `sk.requestFrame()`.

All render/redraw relevant state is encapsulated in a single `RenderState`
class: fields are private, code accesses them through getters/setters, and
setters schedule a redraw via `sk.requestFrame()`. Importantly, a setter
schedules a redraw only when its value actually changes, so the draw loop
(which calls setters every frame with unchanged values) does not redraw
continuously. Redraw counters (`redrawTotal`, `redrawsThisSecond`) live in
`renderState` and are updated by `noteRedraw()`; when idle, `needsFrame`
returns `false` and the counters stay at 0, so the app redraws only on
real events (input, geometry changes, async progress) at well under 3 fps
while the user does nothing.

## Run

```sh
cd examples/panelsmenu
nim r panelsmenu.nim
```

Requires a `data/` directory with the example's atlas assets (fonts, SVGs)
in place.

## Tests

Run from this folder:

```sh
nim r tests/test.nim
```

The test file requires `-d:silkyTesting` (the bundled `tests/test.nims`
applies it automatically). It drives the real app against a simulated
window: clicking real menu items and panel tabs, and asserting on the app's
live state and on the semantic tree of the drawn frame. It also checks that
when idle, `needsFrame` returns `false` and redraw counters stay at 0, so
the app does not draw continuously.

To compile the test binary explicitly:

```sh
cd examples/panelsmenu
nim c -d:silkyTesting --out:test_runner tests/test.nim
./test_runner
```
