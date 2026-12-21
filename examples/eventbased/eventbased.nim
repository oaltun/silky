## Event-based window widget tour.
##
## A game often redraws its GUI 30 times per second because animation
## needs a steady frame rate. A desktop office app does not: it only
## needs to redraw when something actually happened (a click, a key
## press, a resize, an async event). This example switches Silky to
## OnDemandRender mode and drives the frame callback from the main loop
## using `sk.needsFrame(window)` / `sk.nextFrameDelay(window)`, so
## drawing - and the "redrawn" print below - only happens when a frame
## is really due.
##
## It keeps the basic window controls and adds:
##   * prints "redrawn" every time a frame is drawn,
##   * counts total redraws and redraws per second, shown in the GUI,
##   * an async event that sleeps a random number of microseconds and
##     advances the progress bar, then asks for a redraw via
##     `sk.requestFrame()`.

import
  std/[times, random, os],
  bumpy, vmath, chroma,
  silky

# ---------------------------------------------------------------------------
# Atlas setup: collect every sprite and font the UI will need.
# ---------------------------------------------------------------------------
let sources = newAtlasSources(1024, 4)

sources.addDir("data/", "data/")

sources.addFont("data/IBMPlexSans-Regular.ttf", "H1", 32.0)
sources.addFont("data/IBMPlexSans-Regular.ttf", "Default", 18.0)

# ---------------------------------------------------------------------------
# Window creation and context setup.
# ---------------------------------------------------------------------------
let window = newWindow(
  "Event Based",
  ivec2(800, 600),
  vsync = false
)

makeContextCurrent(window)

loadExtensions()

let sk = newSilky(window, sources)

# ---------------------------------------------------------------------------
# Event-based rendering.
#
# The default mode is ContinuousRender: a frame is produced as fast as
# the host can. In OnDemandRender a frame is only produced when the
# frame schedule says one is due - after an input change, a geometry
# change, an atlas rebuild, or an explicit `sk.requestFrame()`.
# ---------------------------------------------------------------------------
sk.renderMode = OnDemandRender

# ---------------------------------------------------------------------------
# Constants: ids, option lists, and labels computed at compile time.
# ---------------------------------------------------------------------------
const
  ElementOptions = ["Fire", "Water", "Earth", "Air"]
  PowerOptions = ["Low", "Medium", "High"]
  ScaleLabels = block:
    var labels: array[1 .. 16, string]
    for i in labels.low .. labels.high:
      labels[i] = "Zoom " & $(i * 25) & "% (Ctrl +/-)"
    labels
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
# by the DSL widgets below; in OnDemandRender mode they are only
# consumed when a frame is actually drawn.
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
# Redraw counters. Printed and shown in the GUI so the event-based
# behaviour can be observed: with the gate in place the total should
# only grow when something happens (or the async event fires).
# ---------------------------------------------------------------------------
var
  redrawTotal = 0
  redrawsThisSecond = 0
  redrawSecondStart = epochTime()

proc noteRedraw() =
  ## Counts one redraw and keeps the last-seconds count up to date.
  let now = epochTime()
  if now - redrawSecondStart >= 1.0:
    redrawsThisSecond = 0
    redrawSecondStart = now
  inc redrawTotal
  inc redrawsThisSecond

proc returnTest() =
  text "return title":
    characters "Return Test"
  group "return row":
    box 220, 34
    layout LeftToRight
    itemSpacing 8
    text "return group":
      characters "Group"
    if earlyReturn:
      return
  text "return hidden":
    characters "You will not see this."

# ---------------------------------------------------------------------------
# One frame. In event-based mode the host calls this only when
# `sk.needsFrame(window)` reports that a frame is due (see the main
# loop below), so drawing happens on input, geometry changes, or an
# explicit request - never on a timer. In tests (where the window is
# simulated) frames are pumped directly and the host loop is skipped.
# ---------------------------------------------------------------------------
proc frameProc() =
  echo "redrawn"
  noteRedraw()
  if progress > 100.0:
    progress = 0.0

  sk.handleZoom(window)
  sk.beginUI(window, window.size)

  sk.clearScreen(rgbx(30, 30, 30, 255))

  ui:
    # Live redraw counters: total and the current second.
    text "redraw stats":
      box 20, 20, 340, 22
      characters "redraws total: " & $redrawTotal &
        "  (" & $redrawsThisSecond & "/s)"

    subWindow("A SubWindow", showWindow, vec2(100, 100), vec2(400, 700)):
      text "hello":
        characters "Hello world!"

      button "Close Me":
        showWindow = false

      textInput "input", inputText

      group "radio buttons":
        box 350, 32
        layout LeftToRight
        itemSpacing 12
        radioButton "Avg", option, 1
        radioButton "Max", option, 2
        radioButton "Min", option, 3

      checkBox "Cumulative", cumulative

      text "select label":
        characters "Select an option:"
      dropDown element, ElementOptions
      dropDown power, PowerOptions

      text "progress label":
        characters "Progress Bar:"
      # progressBar value, min, max maps `progress` into [0, 100].
      # The value does NOT advance here: an async event (see
      # asyncProgress below) advances it and requests a redraw.
      progressBar progress, 0, 100

      text "scrubber label":
        characters "How much:"
      scrubber "howMuch", howMuch, 0.0, 100.0, ""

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

      for i in 0 ..< TimeLineIds.len:
        text TimeLineIds[i]:
          characters "Time will tell..."

      returnTest()

    if not showWindow:
      text "closed message":
        box 100, 100, 360, 32
        characters "Click anywhere to show the window"
      if window.buttonPressed[MouseLeft]:
        showWindow = true

    text "scale readout":
      box sk.size.x - 250, 20, 230, 22
      characters ScaleLabels[(sk.uiScale * 4).int]
    text "time readout":
      box sk.size.x - 250, 48, 230, 22
      characters "frame time:"

  sk.endUi()
  window.swapBuffers()

# In tests the window is simulated, so expose the frame callback for
# deterministic frame pumping. In a real build the main loop drives
# frameProc itself through the frame schedule.
when defined(silkyTesting):
  window.onFrame = frameProc

# ---------------------------------------------------------------------------
# Async event simulation.
#
# TODO (simulated): an out-of-band event that sleeps a random number of
# microseconds and then changes UI state. It then asks for a redraw via
# `sk.requestFrame()`, so the frame is drawn when the event arrives -
# not on a timer and not every frame. The main loop runs this on a slow
# cadence (so the demo stays event-based) and sleeps when idle.
# ---------------------------------------------------------------------------
proc sleepMicros(us: int64) =
  ## Sleep for `us` microseconds. std/os.sleep is millisecond granular,
  ## so sub-millisecond delays busy-wait on the monotonic clock.
  if us <= 0:
    return
  let ms = us div 1000
  if ms > 0:
    sleep(int(ms))
  let rem = us mod 1000
  if rem > 0:
    let deadline = epochTime() + rem.float64 / 1_000_000.0
    while epochTime() < deadline:
      discard

proc asyncEvent() =
  # Simulate an async event: wait a random number of microseconds, then
  # advance the progress bar and request a redraw.
  sleepMicros(rand(1'i64 .. 1000'i64))
  progress += 0.01
  sk.requestFrame()

var nextAsyncEvent = epochTime() + 0.1

when not defined(silkyTesting):
  randomize()

# ---------------------------------------------------------------------------
# Main loop: poll OS input, draw only when a frame is due, and otherwise
# wait (shortly) for the next event or the next simulated async event.
# ---------------------------------------------------------------------------
while not window.closeRequested:
  pollEvents()
  let now = epochTime()
  if now >= nextAsyncEvent:
    nextAsyncEvent = now + rand(100..1000).float64 / 1000.0
    asyncEvent()
  if sk.needsFrame(window):
    frameProc()
  else:
    # Nothing to draw: idle until the next event (bounded so input
    # stays responsive).
    let delay = sk.nextFrameDelay(window)
    sleep(min(delay, 16))
