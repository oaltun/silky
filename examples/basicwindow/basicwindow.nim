## Basic window widget tour with zero user-side allocs.
## Uses only string literals and stable ids so remaining
## allocs are library-side.
##
## This file doubles as a lesson: the comments walk through the Nim
## constructs and the Silky APIs used below.

import
  bumpy, vmath, chroma,
  silky

# ---------------------------------------------------------------------------
# Atlas setup: collect every sprite and font the UI will need.
# ---------------------------------------------------------------------------
# `let` declares an immutable name bound to the result. Nim allows a
# comma-separated list on an import line to import several modules.
let sources = newAtlasSources(1024, 4)

# addDir walks `data/` and packs every PNG/SVG found there into the
# atlas. The second argument is stripped from the stored sprite names.
sources.addDir("data/", "data/")

# addFont registers a font under the id `name`. The trailing float is
# the font size; the ids "H1" and "Default" can later be used with the
# `font` DSL command inside widget bodies.
sources.addFont("data/IBMPlexSans-Regular.ttf", "H1", 32.0)
sources.addFont("data/IBMPlexSans-Regular.ttf", "Default", 18.0)

# ---------------------------------------------------------------------------
# Window creation and context setup.
# ---------------------------------------------------------------------------
# newWindow(title, size, vsync) creates the window; `ivec2(800, 600)`
# builds an ivec2, and `vsync = false` is a named argument.
let window = newWindow(
  "Basic Window",
  ivec2(800, 600),
  vsync = false
)

# makeContextCurrent(window) makes this window current so all input
# (mouse, keyboard) is delivered to it.
makeContextCurrent(window)

# loadExtensions() loads optional Silky extensions.
loadExtensions()

# newSilky(window, sources) creates the Silky engine bound to the
# window and its atlas sources.
let sk = newSilky(window, sources)

# ---------------------------------------------------------------------------
# Constants: ids, option lists, and labels computed at compile time.
# ---------------------------------------------------------------------------
# `const` runs in Nim's compile-time VM; string arrays here are
# constant data. `ScaleLabels` needs a loop, so it is built with a
# `block`, which evaluates to its last expression.
const
  # Options offered by the dropDown widgets below.
  ElementOptions = ["Fire", "Water", "Earth", "Air"]
  PowerOptions = ["Low", "Medium", "High"]
  # 16 prebuilt "Zoom N%" labels, indexed later via sk.uiScale.
  # `array[1 .. 16, string]` is a fixed-size array; `low`/`high`
  # are its bounds. `&` concatenates strings; `$` stringifies numbers.
  ScaleLabels = block:
    var labels: array[1 .. 16, string]
    for i in labels.low .. labels.high:
      labels[i] = "Zoom " & $(i * 25) & "% (Ctrl +/-)"
    labels
  # Ids of the timeline text nodes created in the ui block below.
  TimeLineIds = [
    "time line 0",
    "time line 1",
    "time line 2",
    "time line 3",
    "time line 4",
    "time line 5",
    "time line 6",
    "time line 7",
    "time line 8",
    "time line 9"
  ]

# ---------------------------------------------------------------------------
# Mutable state. Immediate mode: these variables are read and written
# every frame; the DSL widgets below bind to them.
# ---------------------------------------------------------------------------
var
  showWindow = true
  inputText = "Type here!"
  option = 1
  cumulative = false
  element = "Fire"
  power = "Medium"
  progress = 0.0
  howMuch = 30.0
  earlyReturn = true

# ---------------------------------------------------------------------------
# A Nim proc is a named callable. The body here mixes ordinary Nim
# with DSL calls that draw widgets.
# ---------------------------------------------------------------------------
proc returnTest() =
  # `text "id":` opens a text node; its indented body configures it.
  text "return title":
    characters "Return Test"
  # A group can contain a `box` (reserve a rect), a `layout`
  # (arrangement) and `itemSpacing` (gap between children).
  group "return row":
    box 220, 34
    layout LeftToRight
    itemSpacing 8
    text "return group":
      characters "Group"
    # `return` exits the whole proc immediately, so the
    # "return hidden" text below never runs (earlyReturn is true).
    if earlyReturn:
      return
  text "return hidden":
    characters "You will not see this."

# ---------------------------------------------------------------------------
# Frame callback. `window.onFrame` is a field of type `proc()`;
# assigning to it installs a closure Nim runs once per frame.
# ---------------------------------------------------------------------------
window.onFrame = proc() =
  # handleZoom processes pinch/ctrl zoom input for the window.
  sk.handleZoom(window)
  # beginUI opens the UI frame; the second argument is the frame size.
  sk.beginUI(window, window.size)

  # clearScreen paints the frame background before any UI is drawn.
  sk.clearScreen(rgbx(30, 30, 30, 255))

  # The `ui:` block is Silky's DSL for building all widgets of the
  # frame. Widget bodies are indented; the DSL reads and writes the
  # state variables declared above.
  ui:
    # subWindow creates a movable, resizable frame window. Its body
    # is not run at all while showWindow is false.
    subWindow("A SubWindow", showWindow, vec2(100, 100), vec2(400, 700)):
      text "hello":
        characters "Hello world!"

      # A button's body runs when the button is clicked.
      button "Close Me":
        showWindow = false

      # textInput "id", var binds the widget's text to `inputText`.
      textInput "input", inputText

      # A group with box/layout/itemSpacing places its children.
      group "radio buttons":
        box 350, 32
        layout LeftToRight
        itemSpacing 12
        # radioButton "label", var, value binds `option` to the
        # radio's value (1, 2 or 3).
        radioButton "Avg", option, 1
        radioButton "Max", option, 2
        radioButton "Min", option, 3

      # checkBox "label", var toggles the bool `cumulative`.
      checkBox "Cumulative", cumulative

      text "select label":
        characters "Select an option:"
      # dropDown var, options binds the var to a selected option.
      dropDown element, ElementOptions
      dropDown power, PowerOptions

      text "progress label":
        characters "Progress Bar:"
      # progressBar value, min, max maps `progress` into [0, 100].
      progressBar progress, 0, 100
      progress += 0.01
      if progress > 100.0:
        progress = 0.0

      text "scrubber label":
        characters "How much:"
      # scrubber id, value, min, max, label maps `howMuch` into
      # [0.0, 100.0].
      scrubber "howMuch", howMuch, 0.0, 100.0, ""

      # Icons draw atlas images; each icon has a label text node.
      group "icons row":
        box 260, 32
        layout LeftToRight
        itemSpacing 8
        icon "heart"
        text "heart label":
          characters "Heart"
        icon "cloud"
        text "cloud label":
          characters "Cloud"

      text "scroll one":
        characters "A bunch of text to test the scrolling, in any direction."
      text "scroll two":
        characters "Does it work?"

      # `..<` is an exclusive range: 0 up to (but not including)
      # TimeLineIds.len. Each id becomes a text node.
      for i in 0 ..< TimeLineIds.len:
        text TimeLineIds[i]:
          characters "Time will tell..."

      # Call the proc defined earlier.
      returnTest()

    # While the subWindow is hidden, show a hint instead. Clicking
    # the main window (MouseLeft press) sets showWindow back to true.
    if not showWindow:
      text "closed message":
        box 100, 100, 360, 32
        characters "Click anywhere to show the window"
      if window.buttonPressed[MouseLeft]:
        showWindow = true

    # Scale-dependent labels: index ScaleLabels with the current
    # UI scale; sk.size is the current frame size.
    text "scale readout":
      box sk.size.x - 250, 20, 230, 22
      characters ScaleLabels[(sk.uiScale * 4).int]
    text "time readout":
      box sk.size.x - 250, 48, 230, 22
      characters "frame time:"

  # endUi closes the UI frame; swapBuffers presents the frame.
  sk.endUi()
  window.swapBuffers()

# Main loop: poll OS input until the window requests close.
while not window.closeRequested:
  pollEvents()
