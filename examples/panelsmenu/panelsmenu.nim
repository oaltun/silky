## Panels + menu + event-driven rendering.
##
## Merges three examples:
##   * ../panels: split/tabbed panel layout, drag/drop panels, regenerate with R
##   * ../menu: File/Edit/View/Help menu bar with submenus and click actions
##   * ../eventbased: OnDemandRender, needsFrame/nextFrameDelay main loop,
##     redraw counters, and an async progress event that requests a redraw
##
## Menus are drawn in the header band above the panel layout, which takes the
## rest of the window. Nothing is drawn on a timer: the loop waits for input,
## geometry changes, or an explicit sk.requestFrame().

import
  std/[random, strformat, os, times],
  bumpy, vmath, chroma,
  silky

let sources = newAtlasSources(1024, 4)
sources.addDir("data/", "data/")
sources.addFont("data/IBMPlexSans-Regular.ttf", "H1", 32.0)
sources.addFont("data/IBMPlexSans-Regular.ttf", "Default", 18.0)

let window = newWindow(
  "Panels + Menu",
  ivec2(1200, 800),
  vsync = false
)
makeContextCurrent(window)
loadExtensions()

proc snapToPixels(rect: Rect): Rect =
  ## Snap rectangle coordinates to integer pixels.
  rect(rect.x.int.float32, rect.y.int.float32, rect.w.int.float32, rect.h.int.float32)

let sk = newSilky(window, sources)

# Event-driven rendering: only draw when input, geometry, or an explicit
# request says a frame is due, instead of a continuous 30/60 fps loop.
sk.renderMode = OnDemandRender

type
  AreaLayout = enum
    Horizontal
    Vertical

  Area = ref object
    layout*: AreaLayout
    areas*: seq[Area]
    panels*: seq[Panel]
    split*: float32
    selectedPanelNum*: int
    rect*: Rect # Calculated during draw

  Panel = ref object
    name*: string
    parentArea*: Area

  AreaScan = enum
    Header
    Body
    North
    South
    East
    West

  RenderState = ref object
    ## Encapsulates all render/redraw relevant state variables.
    ## Fields are private; use getters/setters which schedule redraws.
    rootArea: Area = nil
    dragArea: Area = nil
    dragPanel: Panel = nil
    dropHighlight: Rect = rect(0, 0, 0, 0)
    showDropHighlight: bool = false
    maybeDragStartPos: Vec2 = vec2(0, 0)
    maybeDragPanel: Panel = nil
    progress: float32 = 0.0
    menuActionLog: seq[string] = @[]
    menuCounts: Table[string, int] = Table[string, int]()
    redrawTotal: int = 0
    redrawsThisSecond: int = 0
    redrawSecondStart: float64 = 0.0

# Getters
proc getRootArea(rs: RenderState): Area = rs.rootArea
proc getDragArea(rs: RenderState): Area = rs.dragArea
proc getDragPanel(rs: RenderState): Panel = rs.dragPanel
proc getDropHighlight(rs: RenderState): Rect = rs.dropHighlight
proc getShowDropHighlight(rs: RenderState): bool = rs.showDropHighlight
proc getMaybeDragStartPos(rs: RenderState): Vec2 = rs.maybeDragStartPos
proc getMaybeDragPanel(rs: RenderState): Panel = rs.maybeDragPanel
proc getProgress(rs: RenderState): float32 = rs.progress
proc getMenuActionLog(rs: RenderState): var seq[string] = rs.menuActionLog
proc getMenuCounts(rs: RenderState): var Table[string, int] = rs.menuCounts
proc getRedrawTotal(rs: RenderState): int = rs.redrawTotal
proc getRedrawsThisSecond(rs: RenderState): int = rs.redrawsThisSecond
proc getRedrawSecondStart(rs: RenderState): float64 = rs.redrawSecondStart

# Setters (schedule redraw only when the value changes)
proc setRootArea(rs: RenderState, val: Area) =
  if rs.rootArea != val:
    rs.rootArea = val
    sk.requestFrame()
proc setDragArea(rs: RenderState, val: Area) =
  if rs.dragArea != val:
    rs.dragArea = val
    sk.requestFrame()
proc setDragPanel(rs: RenderState, val: Panel) =
  if rs.dragPanel != val:
    rs.dragPanel = val
    sk.requestFrame()
proc setDropHighlight(rs: RenderState, val: Rect) =
  if rs.dropHighlight != val:
    rs.dropHighlight = val
    sk.requestFrame()
proc setShowDropHighlight(rs: RenderState, val: bool) =
  if rs.showDropHighlight != val:
    rs.showDropHighlight = val
    sk.requestFrame()
proc setMaybeDragStartPos(rs: RenderState, val: Vec2) =
  if rs.maybeDragStartPos != val:
    rs.maybeDragStartPos = val
    sk.requestFrame()
proc setMaybeDragPanel(rs: RenderState, val: Panel) =
  if rs.maybeDragPanel != val:
    rs.maybeDragPanel = val
    sk.requestFrame()
proc setProgress(rs: RenderState, val: float32) =
  if rs.progress != val:
    rs.progress = val
    sk.requestFrame()
proc setMenuActionLog(rs: RenderState, val: seq[string]) =
  if rs.menuActionLog != val:
    rs.menuActionLog = val
    sk.requestFrame()
proc setMenuCounts(rs: RenderState, val: Table[string, int]) =
  if rs.menuCounts != val:
    rs.menuCounts = val
    sk.requestFrame()
proc setRedrawTotal(rs: RenderState, val: int) =
  if rs.redrawTotal != val:
    rs.redrawTotal = val
proc setRedrawsThisSecond(rs: RenderState, val: int) =
  if rs.redrawsThisSecond != val:
    rs.redrawsThisSecond = val
proc setRedrawSecondStart(rs: RenderState, val: float64) =
  if rs.redrawSecondStart != val:
    rs.redrawSecondStart = val

# Additional helpers for mutable state updates
proc addMenuActionLog(rs: RenderState, action: string) = rs.menuActionLog.add(action); sk.requestFrame()
proc incrementMenuCount(rs: RenderState, action: string) = 
  rs.menuCounts.mgetOrPut(action, 0) += 1
  sk.requestFrame()
proc noteRedrawInternal(rs: RenderState) =
  let now = epochTime()
  if now - rs.redrawSecondStart >= 1.0:
    rs.redrawsThisSecond = 0
    rs.redrawSecondStart = now
  inc rs.redrawTotal
  inc rs.redrawsThisSecond

const
  AreaHeaderHeight = 32.0
  AreaMargin = 6.0
  BackgroundColor = parseHtmlColor("#222222").rgbx
  StatusBarHeight = 24.0

# -------------------------------------------------------------------------
# Menu bar: File/Edit/View/Help, like ../menu. Open menus live in their own
# popup layer so they paint above the panels.
# -------------------------------------------------------------------------
var
  renderState = RenderState()

renderState.redrawSecondStart = epochTime()

# Initialize menuCounts with the expected action keys.
renderState.menuCounts = {
  "File/Open": 0, "File/Save": 0, "File/Close": 0,
  "Edit/Cut": 0, "Edit/Copy": 0, "Edit/Paste": 0,
  "View/Fullscreen": 0, "View/Windowed": 0, "View/Maximized": 0,
  "Help/About": 0
}.toTable

proc runMenuAction(label: string) =
  # Menu items are labeled "Display text|Action id"; log the action id.
  let bar = label.find('|')
  let action = if bar >= 0: label[bar + 1 .. ^1] else: label
  renderState.addMenuActionLog(action)
  renderState.incrementMenuCount(action)

proc drawMenuBar() =
  ui:
    menuBar:
      menu "File":
        menuItem "Open|File/Open":
          runMenuAction("Open|File/Open")
        subMenu "Open Recent":
          menuItem "File 1|File/Recent/File 1":
            runMenuAction("Recent|File/Recent/File 1")
          menuItem "File 2|File/Recent/File 2":
            runMenuAction("Recent|File/Recent/File 2")
          menuItem "File 3|File/Recent/File 3":
            runMenuAction("Recent|File/Recent/File 3")
        subMenu "Even More":
          menuItem "Config A|File/Even More/Config A":
            runMenuAction("Even More|File/Even More/Config A")
          menuItem "Config B|File/Even More/Config B":
            runMenuAction("Even More|File/Even More/Config B")
        menuItem "Save|File/Save":
          runMenuAction("Save|File/Save")
        menuItem "Close|File/Close":
          runMenuAction("Close|File/Close")
      menu "Edit":
        menuItem "Cut|Edit/Cut":
          runMenuAction("Cut|Edit/Cut")
        menuItem "Copy|Edit/Copy":
          runMenuAction("Copy|Edit/Copy")
        menuItem "Paste|Edit/Paste":
          runMenuAction("Paste|Edit/Paste")
      menu "View":
        menuItem "Fullscreen|View/Fullscreen":
          runMenuAction("Fullscreen|View/Fullscreen")
        menuItem "Windowed|View/Windowed":
          runMenuAction("Windowed|View/Windowed")
        menuItem "Maximized|View/Maximized":
          runMenuAction("Maximized|View/Maximized")
      menu "Help":
        menuItem "About|Help/About":
          runMenuAction("About|Help/About")

proc drawMenuHud() =
  ## Live view of menu actions and redraw counts, replacing ../menu's text.
  let ms = sk.avgFrameTime * 1000
  text "menu hud":
    box 16, 44, 620, 96
    layout TopToBottom
    itemSpacing 2
    text "menu action count":
      characters &"menu actions: {renderState.getMenuActionLog().len}"
    text "menu last action":
      characters (if renderState.getMenuActionLog().len > 0: renderState.getMenuActionLog()[^1] else: "-")
    text "menu counts":
      characters $renderState.getMenuCounts()
    text "frame time":
      characters &"frame time: {ms:>7.3f}ms"

proc clear*(area: Area) =
  ## Clear the area.
  for panel in area.panels:
    panel.parentArea = nil
  for subarea in area.areas:
    subarea.clear()
  area.panels.setLen(0)
  area.areas.setLen(0)


proc movePanel(area: Area, panel: Panel) =
  ## Move a panel to this area.
  let idx = panel.parentArea.panels.find(panel)
  if idx != -1:
    panel.parentArea.panels.delete(idx)
  area.panels.add(panel)
  panel.parentArea = area

proc movePanels(area: Area, panels: seq[Panel]) =
  ## Move multiple panels to this area.
  var panelList = panels # Copy
  for panel in panelList:
    area.movePanel(panel)

proc removeBlankAreas*(area: Area) =
  ## Remove blank areas recursively.
  if area.areas.len > 0:
    assert area.areas.len == 2
    if area.areas[0].panels.len == 0 and area.areas[0].areas.len == 0:
      if area.areas[1].panels.len > 0:
        area.movePanels(area.areas[1].panels)
        area.areas.setLen(0)
      elif area.areas[1].areas.len > 0:
        let oldAreas = area.areas
        area.areas = area.areas[1].areas
        area.split = oldAreas[1].split
        area.layout = oldAreas[1].layout
      else:
        discard
    elif area.areas[1].panels.len == 0 and area.areas[1].areas.len == 0:
      if area.areas[0].panels.len > 0:
        area.movePanels(area.areas[0].panels)
        area.areas.setLen(0)
      elif area.areas[0].areas.len > 0:
        let oldAreas = area.areas
        area.areas = area.areas[0].areas
        area.split = oldAreas[0].split
        area.layout = oldAreas[0].layout
      else:
        discard

    for subarea in area.areas:
      removeBlankAreas(subarea)

proc addPanel*(area: Area, name: string) =
  ## Add a panel to the area.
  let panel = Panel(name: name, parentArea: area)
  area.panels.add(panel)

proc insertPanel*(area: Area, panel: Panel, index: int) =
  ## Insert a panel into this area at a specific index.
  let idx = panel.parentArea.panels.find(panel)
  var finalIndex = index

  # If moving within the same area, adjust index if we're moving forward
  if panel.parentArea == area and idx != -1:
    if idx < index:
      finalIndex = index - 1

  if idx != -1:
    panel.parentArea.panels.delete(idx)

  # Clamp index to be safe
  finalIndex = clamp(finalIndex, 0, area.panels.len)

  area.panels.insert(panel, finalIndex)
  panel.parentArea = area
  # Update selection to the new panel position
  area.selectedPanelNum = finalIndex

proc getTabInsertInfo(area: Area, mousePos: Vec2): (int, Rect) =
  ## Get the insert information for a tab.
  var x = area.rect.x + 4
  let headerH = AreaHeaderHeight

  # If no panels, insert at 0
  if area.panels.len == 0:
    return (0, rect(x, area.rect.y + 4, 4, headerH - 4))

  var bestIndex = 0
  var minDist = float32.high
  var bestX = x

  # Check before first tab (index 0)
  let dist0 = abs(mousePos.x - x)
  minDist = dist0
  bestX = x
  bestIndex = 0

  for i, panel in area.panels:
    let textSize = sk.getTextSize("Default", panel.name)
    let tabW = textSize.x + 16

    # The gap after this tab (index i + 1)
    let gapX = x + tabW + 2
    let dist = abs(mousePos.x - gapX)
    if dist < minDist:
      minDist = dist
      bestIndex = i + 1
      bestX = gapX

    x += tabW + 2

  return (bestIndex, rect(bestX - 2, area.rect.y + 4, 4, headerH - 4))

proc split*(area: Area, layout: AreaLayout) =
  ## Split the area.
  let
    area1 = Area(rect: area.rect) # inherit rect initially
    area2 = Area(rect: area.rect)
  area.layout = layout
  area.split = 0.5
  area.areas.add(area1)
  area.areas.add(area2)

proc scan*(area: Area): (Area, AreaScan, Rect) =
  ## Scan the area to find the target under mouse.
  let mousePos = sk.mousePos
  var
    targetArea: Area
    areaScan: AreaScan
    resRect: Rect

  proc visit(area: Area) =
    if not mousePos.overlaps(area.rect):
      return

    if area.areas.len > 0:
      for subarea in area.areas:
        visit(subarea)
    else:
      let
        headerRect = rect(
          area.rect.xy,
          vec2(area.rect.w, AreaHeaderHeight)
        )
        bodyRect = rect(
          area.rect.xy + vec2(0, AreaHeaderHeight),
          vec2(area.rect.w, area.rect.h - AreaHeaderHeight)
        )
        northRect = rect(
          area.rect.xy + vec2(0, AreaHeaderHeight),
          vec2(area.rect.w, area.rect.h * 0.2)
        )
        southRect = rect(
          area.rect.xy + vec2(0, area.rect.h * 0.8),
          vec2(area.rect.w, area.rect.h * 0.2)
        )
        eastRect = rect(
          area.rect.xy + vec2(area.rect.w * 0.8, 0) + vec2(0, AreaHeaderHeight),
          vec2(area.rect.w * 0.2, area.rect.h - AreaHeaderHeight)
        )
        westRect = rect(
          area.rect.xy + vec2(0, 0) + vec2(0, AreaHeaderHeight),
          vec2(area.rect.w * 0.2, area.rect.h - AreaHeaderHeight)
        )

      if mousePos.overlaps(headerRect):
        areaScan = Header
        resRect = headerRect
      elif mousePos.overlaps(northRect):
        areaScan = North
        resRect = northRect
      elif mousePos.overlaps(southRect):
        areaScan = South
        resRect = southRect
      elif mousePos.overlaps(eastRect):
        areaScan = East
        resRect = eastRect
      elif mousePos.overlaps(westRect):
        areaScan = West
        resRect = westRect
      elif mousePos.overlaps(bodyRect):
        areaScan = Body
        resRect = bodyRect

      targetArea = area

  visit(renderState.getRootArea())
  return (targetArea, areaScan, resRect)

proc initRootArea() =
  ## Initialize the root area with default panels.
  randomize()
  renderState.setRootArea(Area())
  renderState.getRootArea().split(Vertical)
  renderState.getRootArea().split = 0.20

  renderState.getRootArea().areas[0].addPanel("Super Panel 1")
  renderState.getRootArea().areas[0].addPanel("Cool Panel 2")

  renderState.getRootArea().areas[1].split(Horizontal)
  renderState.getRootArea().areas[1].split = 0.5

  renderState.getRootArea().areas[1].areas[0].addPanel("Nice Panel 3")
  renderState.getRootArea().areas[1].areas[0].addPanel("The Other Panel 4")
  renderState.getRootArea().areas[1].areas[0].addPanel("Panel 5")

  renderState.getRootArea().areas[1].areas[1].addPanel("World Class Panel 6")
  renderState.getRootArea().areas[1].areas[1].addPanel("FUN Panel 7")
  renderState.getRootArea().areas[1].areas[1].addPanel("Amazing Panel 8")

proc regenerate() =
  ## Regenerate the panel layout randomly.
  renderState.setRootArea(Area())

  var panelNum = 1
  proc iterate(area: Area, depth: int) =
    if rand(0 .. depth) < 2:
      # Split the area.
      if rand(0 .. 1) == 0:
        area.split(Horizontal)
      else:
        area.split(Vertical)
      area.split = rand(0.2 .. 0.8)
      iterate(area.areas[0], depth + 1)
      iterate(area.areas[1], depth + 1)
    else:
      # Don't split the area.
      for i in 0 ..< rand(1 .. 3):
        area.addPanel("Panel " & $panelNum)
        panelNum += 1
  iterate(renderState.getRootArea(), 0)

initRootArea()

proc drawAreaRecursive(area: Area, r: Rect) =
  ## Recursively draw an area and its subareas.
  area.rect = r.snapToPixels()

  if area.areas.len > 0:
    let m = AreaMargin / 2
    if area.layout == Horizontal:
      # Top/Bottom
      let splitPos = r.h * area.split

      # Handle split resizing
      let splitRect = rect(r.x, r.y + splitPos - 2, r.w, 4)

      if renderState.getDragArea() == nil and sk.mousePos.overlaps(splitRect):
        sk.cursor = Cursor(kind: ResizeUpDownCursor)
        if window.buttonPressed[MouseLeft]:
          renderState.setDragArea(area)

      let r1 = rect(r.x, r.y, r.w, splitPos - m)
      let r2 = rect(r.x, r.y + splitPos + m, r.w, r.h - splitPos - m)
      drawAreaRecursive(area.areas[0], r1)
      drawAreaRecursive(area.areas[1], r2)

    else:
      # Left/Right
      let splitPos = r.w * area.split

      let splitRect = rect(r.x + splitPos - 2, r.y, 4, r.h)

      if renderState.getDragArea() == nil and sk.mousePos.overlaps(splitRect):
        sk.cursor = Cursor(kind: ResizeLeftRightCursor)
        if window.buttonPressed[MouseLeft]:
          renderState.setDragArea(area)

      let r1 = rect(r.x, r.y, splitPos - m, r.h)
      let r2 = rect(r.x + splitPos + m, r.y, r.w - splitPos - m, r.h)
      drawAreaRecursive(area.areas[0], r1)
      drawAreaRecursive(area.areas[1], r2)

  elif area.panels.len > 0:
    # Draw Panel
    if area.selectedPanelNum > area.panels.len - 1:
      area.selectedPanelNum = area.panels.len - 1

    # Draw Header
    let headerRect = rect(r.x, r.y, r.w, AreaHeaderHeight)
    rectangle "panel.header:" & $cast[uint](area):
      box headerRect.x, headerRect.y, headerRect.w, headerRect.h
      patch "panel.header.9patch", 3

    # Draw Tabs
    var x = r.x + 4
    sk.pushClipRect(rect(r.x, r.y, r.w - 2, AreaHeaderHeight))
    for i, panel in area.panels:
      let textSize = sk.getTextSize("Default", panel.name)
      let tabW = textSize.x + 16
      let tabRect = rect(x, r.y + 4, tabW, AreaHeaderHeight - 4)

      let isSelected = i == area.selectedPanelNum
      let isHovered = sk.mousePos.overlaps(tabRect)

      # Handle tab clicks and dragging.
      if isHovered:
        if window.buttonPressed[MouseLeft]:
          area.selectedPanelNum = i
          # Only start dragging if the mouse moves 10 pixels or more.
          renderState.setMaybeDragStartPos(sk.mousePos)
          renderState.setMaybeDragPanel(panel)
        elif window.buttonDown[MouseLeft] and renderState.getDragPanel() == panel:
          # Dragging has started.
          discard

      if window.buttonDown[MouseLeft]:
        if renderState.getMaybeDragPanel() != nil and
          (renderState.getMaybeDragStartPos() - sk.mousePos).length() > 10:
          renderState.setDragPanel(renderState.getMaybeDragPanel())
          renderState.setMaybeDragStartPos(vec2(0, 0))
          renderState.setMaybeDragPanel(nil)
      else:
        renderState.setMaybeDragStartPos(vec2(0, 0))
        renderState.setMaybeDragPanel(nil)

      rectangle "panel.tab:" & $cast[uint](panel):
        box tabRect.x, tabRect.y, tabRect.w, tabRect.h
        if isSelected:
          patch "panel.tab.selected.9patch", 3
        elif isHovered:
          patch "panel.tab.hover.9patch", 3
        else:
          patch "panel.tab.9patch", 3
        text "panel.tab.text:" & $cast[uint](panel):
          box 8, 6, tabRect.w - 16, tabRect.h - 8
          characters panel.name
          tint "#ffffff"

      x += tabW + 2
    sk.popClipRect()

    # Draw the content area for the selected panel.
    let contentRect = rect(r.x, r.y + AreaHeaderHeight, r.w, r.h - AreaHeaderHeight)
    let activePanel = area.panels[area.selectedPanelNum]
    let frameId = "panel:" & $cast[uint](activePanel)
    frame frameId:
      box contentRect.x, contentRect.y, contentRect.w, contentRect.h
      layout TopToBottom
      horizontalPadding 8
      verticalPadding 8
      itemSpacing 8
      text "panel.title:" & $cast[uint](activePanel):
        characters activePanel.name
        font "H1"
        tint sk.theme.textH1Color
      text "panel.body:" & $cast[uint](activePanel):
        characters "This is the content of " & activePanel.name
      for i in 0 ..< 20:
        text "panel.line:" & $cast[uint](activePanel) & ":" & $i:
          characters &"Scrollable line {i} for " & activePanel.name

proc noteRedraw() =
  renderState.noteRedrawInternal()

proc drawStats() =
  let ms = sk.avgFrameTime * 1000
  text "frame time":
    box sk.size.x - 250, 20, 230, 22
    characters &"frame time: {ms:>7.3f}ms"
  text "redraw stats":
    box sk.size.x - 250, 44, 230, 22
    characters &"redraws total: {$renderState.getRedrawTotal()}  ({$renderState.getRedrawsThisSecond()}/s)"

# Async event: like ../eventbased, an out-of-band event advances progress and
# asks for a redraw, so a frame is drawn when the event happens - not on a
# timer. The main loop draws only when a frame is due and otherwise waits.
proc sleepMicros(us: int64) =
  ## std/os.sleep is millisecond granular; busy-wait the remainder.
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
  sleepMicros(rand(1'i64 .. 1000'i64))
  renderState.setProgress(renderState.getProgress() + 0.01)
  if renderState.getProgress() > 100.0:
    renderState.setProgress(0.0)
  sk.requestFrame()

var nextAsyncEvent = epochTime() + 0.1

# The actual drawing callback: what window.onFrame points to.
proc windowOnFrame() =
  ## Draw one frame. The event loop decides when to call this based on
  ## needsFrame, but in tests it is pumped directly.
  noteRedraw()
  sk.handleZoom(window)
  sk.beginUI(window, window.size)

  sk.clearScreen(BackgroundColor)
  sk.cursor = Cursor(kind: ArrowCursor)

  # Update dragging split if active.
  if renderState.getDragArea() != nil:
    if not window.buttonDown[MouseLeft]:
      renderState.setDragArea(nil)
    else:
      if renderState.getDragArea().layout == Horizontal:
        sk.cursor = Cursor(kind: ResizeUpDownCursor)
        renderState.getDragArea().split = (sk.mousePos.y - renderState.getDragArea().rect.y) / renderState.getDragArea().rect.h
      else:
        sk.cursor = Cursor(kind: ResizeLeftRightCursor)
        renderState.getDragArea().split = (sk.mousePos.x - renderState.getDragArea().rect.x) / renderState.getDragArea().rect.w
      renderState.getDragArea().split = clamp(renderState.getDragArea().split, 0.1, 0.9)

  # Update dragging panel if active.
  renderState.setShowDropHighlight(false)
  if renderState.getDragPanel() != nil:
    if not window.buttonDown[MouseLeft]:
      # Drop
      let (targetArea, areaScan, _) = renderState.getRootArea().scan()
      if targetArea != nil:
        case areaScan:
          of Header:
            let (idx, _) = targetArea.getTabInsertInfo(sk.mousePos)
            targetArea.insertPanel(renderState.getDragPanel(), idx)
          of Body:
            targetArea.movePanel(renderState.getDragPanel())
          of North:
            targetArea.split(Horizontal)
            targetArea.areas[0].movePanel(renderState.getDragPanel())
            targetArea.areas[1].movePanels(targetArea.panels)
          of South:
            targetArea.split(Horizontal)
            targetArea.areas[1].movePanel(renderState.getDragPanel())
            targetArea.areas[0].movePanels(targetArea.panels)
          of East:
            targetArea.split(Vertical)
            targetArea.areas[1].movePanel(renderState.getDragPanel())
            targetArea.areas[0].movePanels(targetArea.panels)
          of West:
            targetArea.split(Vertical)
            targetArea.areas[0].movePanel(renderState.getDragPanel())
            targetArea.areas[1].movePanels(targetArea.panels)

        renderState.getRootArea().removeBlankAreas()
      renderState.setDragPanel(nil)
    else:
      # Continue dragging and show highlight.
      let (targetArea, areaScan, rect) = renderState.getRootArea().scan()
      renderState.setDropHighlight(rect)
      renderState.setShowDropHighlight(true)

      if targetArea != nil and areaScan == Header:
        let (_, highlightRect) = targetArea.getTabInsertInfo(sk.mousePos)
        renderState.setDropHighlight(highlightRect)

  # Draw the status bar at the bottom (right-aligned zoom buttons).
  ui:
    # Status bar background
    rectangle "status.bar.bg":
      box 0, sk.size.y - StatusBarHeight, sk.size.x, StatusBarHeight
      tint rgbx(40, 40, 40, 255)

    # Zoom buttons (right aligned)
    let zoomBtnW = 80.0'f
    let zoomBtnH = StatusBarHeight
    let zoomBtnGap = 8.0'f
    let totalWidth = zoomBtnW * 2 + zoomBtnGap
    let startX = sk.size.x - totalWidth

    # Zoom Out button
    let zoomOutRect = rect(startX, sk.size.y - StatusBarHeight, zoomBtnW, zoomBtnH)
    rectangle "zoom.out.btn":
      box zoomOutRect
      tint rgbx(80, 80, 80, 255)
    if sk.interact(zoomOutRect, true).isReleased(window):
      sk.uiScale = max(sk.uiScale - 0.25'f, 0.25'f)
    text "zoom.out.text":
      box startX + 8, sk.size.y - StatusBarHeight + 4, zoomBtnW - 16, zoomBtnH - 8
      characters "Zoom Out"
      tint "#ffffff"

    # Zoom In button
    let zoomInRect = rect(startX + zoomBtnW + zoomBtnGap, sk.size.y - StatusBarHeight, zoomBtnW, zoomBtnH)
    rectangle "zoom.in.btn":
      box zoomInRect
      tint rgbx(80, 80, 80, 255)
    if sk.interact(zoomInRect, true).isReleased(window):
      sk.uiScale = min(sk.uiScale + 0.25'f, 4.0'f)
    text "zoom.in.text":
      box startX + zoomBtnW + zoomBtnGap + 8, sk.size.y - StatusBarHeight + 4, zoomBtnW - 16, zoomBtnH - 8
      characters "Zoom In"
      tint "#ffffff"

  # Panels take the rest of the window, below the header band and status bar.
  ui:
    # Menu bar over the panels: draws in the header band, above the layout.
    drawMenuBar()

    drawAreaRecursive(renderState.getRootArea(), rect(0, sk.theme.headerHeight.float32, sk.size.x, sk.size.y - sk.theme.headerHeight.float32 - StatusBarHeight))

    # Draw drop highlight and ghost when dragging a panel.
    if renderState.getShowDropHighlight() and renderState.getDragPanel() != nil:
      rectangle "drop highlight":
        box renderState.getDropHighlight().x, renderState.getDropHighlight().y, renderState.getDropHighlight().w, renderState.getDropHighlight().h
        tint rgbx(255, 255, 0, 100)

      let label = renderState.getDragPanel().name
      let textSize = sk.getTextSize("Default", label)
      let ghostPos = sk.mousePos + vec2(10, 10)
      rectangle "drag ghost":
        box ghostPos.x, ghostPos.y, textSize.x + 16, textSize.y + 8
        patch "tooltip.9patch", 4
        tint rgbx(255, 255, 255, 200)
        text "drag ghost text":
          box 8, 4, textSize.x, textSize.y
          characters label
          tint "#ffffff"

    # Regenerate the layout when R is pressed.
    if sk.buttonPressed[KeyR]:
      regenerate()

    drawStats()
    drawMenuHud()

  sk.endUi()
  window.swapBuffers()

  if window.cursor.kind != sk.cursor.kind:
    window.cursor = sk.cursor

when defined(silkyTesting):
  # In tests the window is simulated; expose the drawing callback and let
  # tests pump frames directly. The event loop (and async events) is skipped.
  window.onFrame = windowOnFrame
else:
  while not window.closeRequested:
    pollEvents()

    let now = epochTime()
    if now >= nextAsyncEvent:
      nextAsyncEvent = now + rand(100..1000).float64 / 1000.0
      asyncEvent()

    if sk.needsFrame(window):
      windowOnFrame()
    else:
      # Nothing to draw: idle until the next event or frame deadline.
      let delay = sk.nextFrameDelay(window)
      sleep(min(delay, 16))
