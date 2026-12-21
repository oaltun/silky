# Silky GUI Development Tutorial

This tutorial teaches Silky from zero to a full custom UI. Every step builds on
the previous one. The examples referenced at the end of each step exist in the
repo, so you can copy them and run them.

Silky is an immediate-mode GUI for Nim. The mental model is:

- A `window` is created once, with a title, a size, and an optional vsync flag.
- Events are polled with `pollEvents()`.
- Each frame you set `window.onFrame`, then inside it you call `sk.beginUI` /
  `ui:` / `sk.endUi()`, draw, and call `window.swapBuffers()`.
- All UI construction happens inside the `ui:` DSL block. State lives in Nim
  variables at module scope; the DSL just lets you declare widgets and
  read/write that state from their bodies.

You need the atlas (see `examples/*/data` for `button.9patch.png` and a font):

```nim
let sources = newAtlasSources(1024, 4)
sources.addDir("data/", "data/")
sources.addFont("data/IBMPlexSans-Regular.ttf", "Default", 18.0)
let window = newWindow("My App", ivec2(800, 600), vsync = false)
makeContextCurrent(window)
loadExtensions()
let sk = newSilky(window, sources)
```

Then the standard frame loop:

```nim
window.onFrame = proc() =
  sk.handleZoom(window)
  sk.beginUI(window, window.size)
  ui:
    # ... widgets ...
  sk.endUi()
  window.swapBuffers()

while not window.closeRequested:
  pollEvents()
```

## Step 1 - A window with text and a button

The smallest possible window. Text is a widget whose body sets what to draw:

```nim
window.onFrame = proc() =
  sk.beginUI(window, window.size)
  ui:
    text "hello":
      characters "Hello Silky!"
    button "Click me":
      echo "Clicked!"
  sk.endUi()
  window.swapBuffers()
```

Notes:

- `text "id":` opens a text node; inside its body you set `characters`, `font`,
  `box`, etc.
- `button "label":` with a body runs the body when the button is clicked.
- Strings used as node ids ("hello", "Click me") are stable identifiers; they
  are how the framework tracks widgets.

A complete runnable version is [examples/basicwindow/basicwindow.nim](../examples/basicwindow/basicwindow.nim).

## Step 2 - State and immediate-mode updates

Immediate mode means: read/update your own variables inside the frame, and
the UI reflects the new state on the next frame. Nothing re-renders on its own.

```nim
var
  clicks = 0
  showWindow = true

window.onFrame = proc() =
  sk.beginUI(window, window.size)
  ui:
    button "Click me":
      inc clicks
    if showWindow:
      text "clicks":
        characters &"Clicks: {clicks}"
    if window.buttonPressed[MouseLeft]:
      showWindow = not showWindow
  sk.endUi()
  window.swapBuffers()
```

`window.buttonPressed[MouseLeft]` is true for the frame in which the mouse
button went down. Combine it with your own booleans (as above) for click
handling. The same works for keys: `window.buttonPressed[KeyEnter]`.

## Step 3 - SubWindows

`subWindow(title, show, origin, size, body)` creates a movable, resizable
window frame. The `show` flag lets you hide it; when hidden the body is not
run at all.

```nim
var showWindow = true

window.onFrame = proc() =
  sk.beginUI(window, window.size)
  ui:
    subWindow("A SubWindow", showWindow, vec2(100, 100), vec2(400, 700)):
      text "hello":
        characters "Hello world!"
      button "Close Me":
        showWindow = false
    if not showWindow:
      text "closed":
        characters "Click anywhere to show the window"
      if window.buttonPressed[MouseLeft]:
        showWindow = true
  sk.endUi()
  window.swapBuffers()
```

Simple form `subWindow("title", show): ...` also exists (see
examples/basicwindow/basicwindow.nim for position/size control).

## Step 4 - Layout: box, layout, itemSpacing

By default the DSL stacks children vertically. To control placement use
`box`, `layout`, and `itemSpacing` inside a group/frame.

```nim
var
  element = "Fire"
  cumulative = false
  ElementOptions = ["Fire", "Water", "Earth", "Air"]

ui:
  group "row":
    box 350, 32
    layout LeftToRight
    itemSpacing 12
    checkBox "Cumulative", cumulative
    text "select label":
      characters "Select an option:"
    dropDown element, ElementOptions
```

- `box w, h` reserves a rect for the next children (children are placed
  relative to it).
- `layout LeftToRight` / `layout TopToBottom` / `layout BottomToTop` /
  `layout RightToLeft` arrange children along an axis.
- `itemSpacing n` adds gaps between children.

Nested example: [examples/layouts/layouts.nim](../examples/layouts/layouts.nim)
shows overlapping rectangles built with explicit `box` coordinates and
`layout`.

## Step 5 - Frames, rectangles, patches, and interaction hooks

For custom-drawn widgets use `rectangle`, `frame`, `patch`, and the
`onHover` / `onDown` / `onClick` hooks. 9-patch atlases give you scalable
buttons, frames, tabs, and more.

```nim
ui:
  group "overlap area":
    box 160, 55
    rectangle "behind":
      box 0, 20, 100, 32
      patch "button.9patch", 8
      onHover:
        patch "button.hover.9patch", 8
      onDown:
        patch "button.down.9patch", 8
      onClick:
        behindClicked = true
      text "behind label":
        box 8, 6, 84, 20
        characters "Behind"
        textAlign CenterAlign, MiddleAlign
```

- `rectangle "id":` opens a custom-drawn node.
- `patch "name.9patch", inset` draws a 9-patch from the atlas.
- `textAlign CenterAlign, MiddleAlign` (from the `textAlign` procs) aligns
  the content inside the box.
- `tint "#rrggbb"` / `tint rgbx(...)` recolors content.

The snippet assumes state variables from earlier steps (for example
`var behindClicked = false`).

A full walkthrough of overlapping widgets, tabs, and drop targets is
[examples/layouts/layouts.nim](../examples/layouts/layouts.nim).

## Step 6 - Input widgets: textInput, checkBox, radioButton, dropDown,
progressBar, scrubber

These widgets bind a Nim variable to the widget:

```nim
var
  inputText = "Type here!"
  option = 1
  progress = 0.0
  howMuch = 30.0
  cumulative = false
  element = "Fire"
  ElementOptions = ["Fire", "Water", "Earth", "Air"]

ui:
  textInput "input", inputText
  checkBox "Cumulative", cumulative
  radioButton "Avg", option, 1
  radioButton "Max", option, 2
  dropDown element, ElementOptions
  progressBar progress, 0, 100
  scrubber "howMuch", howMuch, 0.0, 100.0, ""
```

- `textInput "id", var` keeps `var` in sync with the field.
- `checkBox "label", var` toggles the bool when clicked.
- `radioButton "label", var, value` sets `var` to `value` for that radio.
- `dropDown var, options` selects from `options`.
- `progressBar value, min, max` maps `value` into [min, max].
- `scrubber id, value, min, max, label` maps `value` into [min, max].

Radio/checkbox/timer/progress widgets are used throughout
[examples/basicwindow/basicwindow.nim](../examples/basicwindow/basicwindow.nim).

## Step 7 - Text formatting

`text` bodies support `font`, `tint`, `characters`, `box`, and
`textAlign`:

```nim
ui:
  text "heading":
    characters "todos"
    font "H1"
    tint sk.theme.textH1Color
  text "counter value":
    characters &"{counter}"
    textAlign CenterAlign, MiddleAlign
```

Fonts are registered with the atlas: `sources.addFont("data/IBMPlexSans-Regular.ttf", "H1", 32.0)`. Theme colors are set on `sk.theme` (see README). Theming example: [examples/todomvc/todomvc.nim](../examples/todomvc/todomvc.nim).

## Step 8 - Menus

```nim
ui:
  menuBar:
    menu "File":
      menuItem "Open":
        echo "Open"
      subMenu "Open Recent":
        menuItem "File 1":
          echo "File 1"
    menu "Edit":
      menuItem "Cut":
        echo "Cut"
```

`menu` / `menuItem` / `subMenu` build a cascading menu bar. See
[examples/menu/menu.nim](../examples/menu/menu.nim).

## Step 9 - Drawing with the Silky API directly

Inside the frame (but outside the DSL) you can query state and draw with the
sk object:

```nim
sk.beginUI(window, window.size)
let ms = sk.avgFrameTime * 1000
let label = &"frame time: {ms:>7.3f}ms"
let labelSize = sk.getTextSize(sk.textStyle, label)
ui:
  box sk.size.x - labelSize.x - 8, 0, 230, 22
  text "frame readout":
    box 0, 0, labelSize.x, 22
    characters label
    textAlign CenterAlign, MiddleAlign
sk.endUi()
```

`sk.size` is the current frame size; `sk.mousePos` is the mouse position;
`sk.cursor` sets the cursor for the window. See the frame-time readouts in
the examples for the idiom.

## Step 10 - Complex: a real app (TodoMVC)

The full complexity lesson: data model, filtering, editing, persistence,
input handling, loops building rows.

[examples/todomvc/todomvc.nim](../examples/todomvc/todomvc.nim) implements TodoMVC:
- a `Todo` object with id/title/completed,
- `textInput` for a new todo, Enter commits it,
- `checkBox` per row toggles completion, double-click edits,
- `dropDown` filters (All / Active / Completed),
- persistence via JSON (`saveTodos` / `loadTodos`).

[examples/panels/panels.nim](../examples/panels/panels.nim) is the most
complex example: a full recursive panel/split layout engine with
`Area` types, drag-to-resize splits, tab reordering, and drop highlighting.

## Performance notes

- One draw call per frame: build everything into the atlas (9-patches,
  atlas textures) rather than redrawing primitives per frame.
- Prefer string-literal ids and `var` bindings over reflection.
- `sk.handleZoom(window)` is called every frame (pinch/ctrl zoom support).
- Use `vsync = false` while tuning; profile with the profiling helpers in
  `src/silky/profiles` (see README).

## Where to look

- All examples: `examples/` (basicwindow, calculator, gameplayer, layouts,
  menu, panels, the7gui, todomvc).
- Manual tests: `tests/manual_*.nim`, `tests/test_*.nim`.
- Design notes: `docs/layout_theory.md`, `docs/layout_plan.md`,
  `docs/text_inputs.md`.
- API surface: `src/silky/dsl.nim` (DSL templates), `src/silky/widgets.nim`,
  `src/silky/menus.nim`, `src/silky/layout.nim`, `src/silky/textboxes.nim`.
