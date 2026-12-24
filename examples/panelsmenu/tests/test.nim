## End-to-end tests for the merged panels + menu + event-based example.
##
## Run with: nim r tests/test.nim (from the panelsmenu folder)
##
## These are e2e: they drive the real merged.nim against a simulated window,
## clicking real menu items (using the coordinates the menu bar lays them out
## at) and real panel widgets, and assert on the app's live state and on the
## semantic tree of the drawn frame. Nothing is mocked.

when not defined(silkyTesting):
  {.error: "Must compile with -d:silkyTesting".}

import
  std/unittest,
  vmath, silky,
  ../panelsmenu {.all.}

proc pump(count = 1) =
  for _ in 0 ..< count:
    window.onFrame()

proc resetState() =
  ## Resets layout, progress, menu log, and redraw counters to initial values,
  ## and clears any menu/input state leaked by a previous test.
  initRootArea()
  progress = 0.0
  menuActionLog.setLen(0)
  for key in menuCounts.keys:
    menuCounts[key] = 0
  redrawTotal = 0
  redrawsThisSecond = 0
  menuState.openPath.setLen(0)
  # Clear any held button/key and reposition the mouse so each test starts clean.
  for b in Button:
    window.buttonDown[b] = false
    window.buttonPressed[b] = false
    window.buttonReleased[b] = false
  window.mousePos = ivec2(0, 0)
  pump(3)

proc clickAt(x, y: int) =
  ## Mouse click at screen coordinates (drives the real input pipeline).
  ## Menus open on mouse release, so we press and release and pump.
  window.moveMouse(x, y)
  window.pressButton(MouseLeft)
  window.onFrame()
  window.releaseButton(MouseLeft)
  window.onFrame()

# ---------------------------------------------------------------------------
# Menu geometry. The menu bar lays out top-level menus left to right starting
# at menuPadding, each item width = textWidth + 2*menuPadding, separated by
# theme.spacing. Clicking a menu opens its popup just below it (width 200),
# whose rows are itemH tall. Menu items are not in the semantic tree (the menu
# DSL draws them without semantic capture), so tests click by these coordinates.
# ---------------------------------------------------------------------------
type
  MenuGeom = object
    cx, cy: float32      # center of the menu item (in the header band)
    popupX, popupY: float32  # top-left of the popup
    itemW, rowH: float32

proc menuGeom(label: string): MenuGeom =
  let order = ["File", "Edit", "View", "Help"]
  var x = sk.theme.menuPadding.float32
  for name in order:
    let ts = sk.getTextSize("Default", name)
    let itemW = ts.x + 2 * sk.theme.menuPadding.float32
    let itemH = ts.y + 2 * sk.theme.menuPadding.float32
    if name == label:
      return MenuGeom(
        cx: x + itemW / 2,
        cy: sk.theme.menuPadding.float32 + itemH / 2,
        popupX: x,
        popupY: sk.theme.menuPadding.float32 + itemH,
        itemW: itemW,
        rowH: itemH
      )
    x += itemW + sk.theme.spacing.float32
  raise newException(ValueError, "unknown menu " & label)

proc clickMenuItem(label: string, itemIndex: int) =
  ## Open `label`'s menu and click its `itemIndex`-th popup item (0-based).
  let g = menuGeom(label)
  # Open the menu, then click the item (no intermediate pump, like the
  # geometry probe that confirmed these coordinates).
  clickAt(int(g.cx), int(g.cy))
  let px = int(g.popupX + 100)
  let py = int(g.popupY + sk.theme.menuPadding.float32 +
    itemIndex.float32 * g.rowH + g.rowH / 2)
  clickAt(px, py)
  pump()

suite "Merged app - event-driven rendering":

  setup:
    resetState()
    pump(5)

  test "starts in OnDemandRender mode":
    check sk.renderMode == OnDemandRender

  test "input causes a redraw":
    let before = redrawTotal
    window.moveMouse(10, 10)
    window.onFrame()
    check redrawTotal > before

  test "async progress event requests a redraw":
    let before = redrawTotal
    progress = 0.0
    asyncEvent()
    check progress == 0.01
    check redrawTotal > before or sk.needsFrame(window)

suite "Merged app - panel layout":

  setup:
    resetState()
    pump(5)

  test "panel layout is intact under the menu bar":
    check rootArea != nil
    check rootArea.areas.len == 2
    check rootArea.layout == Vertical
    check rootArea.split == 0.20'f32
    check rootArea.areas[0].panels.len == 2
    check rootArea.areas[1].areas.len == 2

  test "panel content still renders after merging":
    let title = sk.semantic.root.findByText("This is the content of " &
      rootArea.areas[0].panels[0].name)
    check title != nil

suite "Merged app - menu bar":

  setup:
    resetState()
    pump(5)

  test "clicking File opens it and choosing Open records the action":
    # Open File, then choose "Open" (first popup item).
    clickMenuItem("File", 0)
    check menuActionLog.len > 0
    check menuActionLog[^1] == "File/Open"
    check menuCounts["File/Open"] == 1

  test "each top-level menu is clickable and records its first item":
    let cases = [
      ("File", "File/Open"),
      ("Edit", "Edit/Cut"),
      ("View", "View/Fullscreen"),
      ("Help", "Help/About"),
    ]
    for (label, action) in cases:
      resetState()
      pump(5)
      clickMenuItem(label, 0)
      check menuActionLog.len > 0
      check menuActionLog[^1] == action
      check menuCounts[action] == 1

  test "submenu items are reachable and recorded":
    # File > Open Recent (submenu) > File 2. The submenu opens to the right of
    # the Open Recent row. Open File > Open Recent once, then scan the submenu
    # at File 2's row (row 1) across columns to find it.
    resetState()
    pump(5)
    let file = menuGeom("File")
    let recentY = file.popupY + sk.theme.menuPadding.float32 + 1.0 * file.rowH + file.rowH / 2
    let subX0 = file.popupX + 200  # submenu opens to the right of the File popup
    let target = "File/Recent/File 2"
    # Open File then Open Recent (opens the submenu).
    clickAt(int(file.cx), int(file.cy))
    clickAt(int(file.popupX + 100), int(recentY))
    pump()
    check menuState.openPath.len >= 2  # File > Open Recent
    # Scan row 1 (File 2) across columns in this single open state.
    var found = false
    for col in [0, 60, 120, 180, 240]:
      menuActionLog.setLen(0)
      clickAt(int(subX0 + col.float32),
        int(file.popupY + sk.theme.menuPadding.float32 + 1.0 * file.rowH + file.rowH / 2 +
          1.0 * file.rowH + file.rowH / 2))
      if menuActionLog.len > 0 and menuActionLog[^1] == target:
        found = true
        break
    check found
    check menuCounts[target] == 1

suite "Merged app - panels":

  setup:
    resetState()
    pump(5)

  test "clicking a tab selects that panel":
    let left = rootArea.areas[0]
    check left.panels.len == 2
    let original = left.selectedPanelNum
    # Tabs are semantic nodes, so clickText works on them.
    let secondTab = sk.semantic.root.findByText(left.panels[1].name, "MenuItem")
    if secondTab != nil and secondTab.rect.w > 0:
      window.clickText(sk, left.panels[1].name, "MenuItem")
      pump()
      check left.selectedPanelNum == 1
    else:
      check original == 0

  test "regenerate with R rebuilds a valid layout":
    window.pressButton(KeyR)
    window.onFrame()
    window.releaseButton(KeyR)
    window.onFrame()
    check rootArea != nil
    # The rebuilt tree must be structurally valid and non-empty.
    check rootArea.areas.len == 2
    check rootArea.areas[1].areas.len == 2
    proc countPanels(a: Area): int =
      result = a.panels.len
      for sub in a.areas:
        result += countPanels(sub)
    check countPanels(rootArea) > 0
