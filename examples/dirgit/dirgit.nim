## Directory-based git GUI for Silky.
##
## Shows staged and unstaged files grouped by directory in two tree panes.
## Each directory node displays a badge with the pending change count.
## Supports one-click stage/unstage of entire directories and configurable
## polling via dirgit.yaml.

import
  std/[times, os, osproc, strutils, tables],
  bumpy, vmath, chroma,
  silky

# ---------------------------------------------------------------------------
# Atlas setup.
# ---------------------------------------------------------------------------
let sources = newAtlasSources(1024, 4)

sources.addDir("data/", "data/")

sources.addFont("data/IBMPlexSans-Regular.ttf", "H1", 32.0)
sources.addFont("data/IBMPlexSans-Regular.ttf", "Default", 18.0)

# ---------------------------------------------------------------------------
# Window creation and context setup.
# ---------------------------------------------------------------------------
let window = newWindow(
  "dirgit",
  ivec2(1000, 700),
  vsync = false
)

makeContextCurrent(window)

loadExtensions()

let sk = newSilky(window, sources)

# ---------------------------------------------------------------------------
# Event-based rendering.
# ---------------------------------------------------------------------------
sk.renderMode = OnDemandRender

# ---------------------------------------------------------------------------
# Config.
# ---------------------------------------------------------------------------
type
  DirgitConfig* = ref object
    repoPath*: string
    pollInterval*: float

proc loadConfig(path: string): DirgitConfig =
  result = DirgitConfig(repoPath: ".", pollInterval: 2.0)
  if fileExists(path):
    for line in lines(path):
      let trimmed = line.strip()
      if trimmed.len == 0 or trimmed[0] == '#':
        continue
      let idx = trimmed.find(':')
      if idx >= 0:
        let key = trimmed[0..<idx].strip()
        let val = trimmed[idx + 1 .. ^1].strip()
        var v = val
        if v.len > 1 and (v[0] == '"' and v[v.len-1] == '"' or v[0] == '\'' and v[v.len-1] == '\''):
          v = v[1 .. ^1]
        case key
          of "repoPath": result.repoPath = v
          of "pollInterval": result.pollInterval = v.parseFloat()

let config = loadConfig("dirgit.yaml")

# ---------------------------------------------------------------------------
# Git status types.
# ---------------------------------------------------------------------------
type
  FileStatus* = object
    path*: string
    staged*: bool
    unstaged*: bool

  RepoNode* = ref object
    path*: string
    isDir*: bool
    isStaged*: bool
    staged*: bool
    unstaged*: bool
    children*: Table[string, RepoNode]
    changeCount*: int
    expanded*: bool
    selected*: bool

proc newRepoNode(path: string, isDir: bool): RepoNode =
  RepoNode(
    path: path,
    isDir: isDir,
    isStaged: false,
    staged: false,
    unstaged: false,
    children: initTable[string, RepoNode](),
    changeCount: 0,
    expanded: true,
    selected: false
  )

# ---------------------------------------------------------------------------
# Git CLI integration.
# ---------------------------------------------------------------------------
proc parseGitStatus(output: string): seq[FileStatus] =
  result = @[]
  var i = 0
  while i < output.len:
    if i + 3 > output.len: break
    let stagedChar = output[i]
    let unstagedChar = output[i + 1]
    # Skip the space separator
    i += 3
    if i >= output.len: break
    # Read null-terminated path.
    var j = i
    while j < output.len and output[j] != '\0': inc j
    let path = output[i..<j]
    i = j + 1
    let staged = stagedChar != ' '
    let unstaged = unstagedChar != ' '
    result.add(FileStatus(path: path, staged: staged, unstaged: unstaged))

proc refreshGitStatus(): seq[FileStatus] =
  let result = execCmdEx("git -C " & config.repoPath & " status --porcelain -z")
  return parseGitStatus(result.output)

# ---------------------------------------------------------------------------
# Tree building.
# ---------------------------------------------------------------------------
proc buildTree(statuses: seq[FileStatus], stagedOnly: bool): RepoNode =
  let root = newRepoNode("", true)
  root.expanded = true
  for status in statuses:
    let shouldShow =
      if stagedOnly: status.staged
      else: status.unstaged
    if not shouldShow: continue

    let pathParts = status.path.split("/")
    var node = root
    for i in 0 ..< pathParts.high:
      let part = pathParts[i]
      if part notin node.children:
        let dirPath = pathParts[0..i].join("/")
        node.children[part] = newRepoNode(dirPath, true)
      node = node.children[part]
    # File node (leaf).
    let fileName = pathParts[^1]
    if fileName notin node.children:
      node.children[fileName] = newRepoNode(status.path, false)
    let fileNode = node.children[fileName]
    fileNode.staged = status.staged
    fileNode.unstaged = status.unstaged
  return root

proc propagateChangeCounts(node: RepoNode): int =
  if node.isDir:
    var count = 0
    for _, child in node.children.pairs:
      count += propagateChangeCounts(child)
    node.changeCount = count
    return count
  else:
    let changed = if node.staged or node.unstaged: 1 else: 0
    node.changeCount = changed
    return changed

# ---------------------------------------------------------------------------
# Stage/unstage actions.
# ---------------------------------------------------------------------------
proc stagePath(path: string) =
  discard execShellCmd("git -C " & config.repoPath & " add -- " & quoteShell(path))
  sk.requestFrame()

proc unstagePath(path: string) =
  discard execShellCmd("git -C " & config.repoPath & " reset -- " & quoteShell(path))
  sk.requestFrame()

proc stageDirectory(node: RepoNode) =
  proc stageRecursive(n: RepoNode) =
    if not n.isDir:
      if n.unstaged:
        stagePath(n.path)
      return
    for _, child in n.children.pairs:
      stageRecursive(child)
  stageRecursive(node)

proc unstageDirectory(node: RepoNode) =
  proc unstageRecursive(n: RepoNode) =
    if not n.isDir:
      if n.staged:
        unstagePath(n.path)
      return
    for _, child in n.children.pairs:
      unstageRecursive(child)
  unstageRecursive(node)

# ---------------------------------------------------------------------------
# Tree view rendering.
# ---------------------------------------------------------------------------
proc renderTreeNode(sk: Silky, window: Window, node: RepoNode, paneTitle: string, isStagedPane: bool, depth: int = 0) =
  let depthIndent = depth.float32 * 16.0f
  let rowHeight = 22.0f

  if node.isDir:
    let showBadge = node.changeCount > 0
    let labelText = if node.path.len > 0: node.path.split("/")[^1] else: paneTitle

    group("dir-node"):
      box(depthIndent, 0, 300, rowHeight)
      if node.changeCount > 0:
        rectangle("badge"):
          box(0, 0, 20, 16)
          tint(rgbx(200, 50, 50, 255))
          text("badge-text"):
            characters($node.changeCount)
            font("Default")
            tint(rgbx(255, 255, 255, 255))
      text("dir-label-" & node.path):
        characters(labelText)
        font("Default")

    let interaction = sk.nodeInteraction(current)
    if interaction.isReleased(window):
      node.expanded = not node.expanded

    if showBadge and interaction.isReleased(window):
      node.expanded = not node.expanded

    if node.expanded:
      for _, child in node.children.pairs:
        renderTreeNode(sk, window, child, paneTitle, isStagedPane, depth + 1)
  else:
    # File node.
    let statusText =
      if node.staged and node.unstaged: "M"
      elif node.staged: "A"
      elif node.unstaged: " M"
      else: "   "
    let labelText = node.path.split("/")[^1]

    group("file-node"):
      box(depthIndent, 0, 300, rowHeight)
      text("file-status-" & node.path):
        characters(statusText)
        font("Default")
      text("file-label-" & node.path):
        characters(labelText)
        font("Default")

  if node.unstaged and not isStagedPane:
    button("stage"):
      box(0, 0, 50, 18)
      characters("Stage")
      if sk.nodeInteraction(current).isReleased(window):
        stagePath(node.path)

  if node.staged and isStagedPane:
    button("unstage"):
      box(0, 0, 50, 18)
      characters("Unstage")
      if sk.nodeInteraction(current).isReleased(window):
        unstagePath(node.path)

# ---------------------------------------------------------------------------
# Full tree pane rendering.
# ---------------------------------------------------------------------------
proc renderTreePane(sk: Silky, window: Window, root: RepoNode, title: string, isStagedPane: bool) =
  frame("pane-frame-" & title, vec2(0, 40), vec2(sk.size.x / 2 - 20, sk.size.y - 60)):
    text("pane-title-" & title):
      characters(title)
      font("H1")
    if root.changeCount > 0:
      text("badge-count"):
        characters($root.changeCount & " changes")
        font("Default")
        tint(rgbx(255, 100, 100, 255))
    for _, child in root.children.pairs:
      renderTreeNode(sk, window, child, title, isStagedPane, 0)

# ---------------------------------------------------------------------------
# Action bar rendering (moved to bottom).
# ---------------------------------------------------------------------------
proc renderActionBar(sk: Silky, window: Window) =
  group("action-bar"):
    box(0, sk.size.y - 40, sk.size.x, 40)
    group(vec2(0, 0), LeftToRight):
      button("refresh"):
        box(0, 0, 80, 24)
        characters("Refresh (F5)")
        if sk.nodeInteraction(current).isReleased(window):
          sk.requestFrame()

      text("poll-info"):
        characters("Poll: " & $config.pollInterval & "s")
        font("Default")

# ---------------------------------------------------------------------------
# Frame callback.
# ---------------------------------------------------------------------------
var
  lastRefresh = 0.0
  stagedTree: RepoNode = nil
  unstagedTree: RepoNode = nil
  statuses: seq[FileStatus] = @[]
  refreshPending = true

proc refreshStatus() =
  statuses = refreshGitStatus()
  stagedTree = buildTree(statuses, true)
  unstagedTree = buildTree(statuses, false)
  discard propagateChangeCounts(stagedTree)
  discard propagateChangeCounts(unstagedTree)
  lastRefresh = epochTime()
  refreshPending = false
  sk.requestFrame()

proc frameProc() =
  if refreshPending or epochTime() - lastRefresh >= config.pollInterval:
    refreshStatus()

  sk.handleZoom(window)
  sk.beginUI(window, window.size)

  sk.clearScreen(rgbx(30, 30, 30, 255))

  ui:
    menuBar:
      menu "File":
        menuItem "Refresh":
          refreshStatus()
        menuItem "Quit":
          window.closeRequested = true
      menu "Git":
        menuItem "Stage All":
          for _, child in unstagedTree.children.pairs:
            stageDirectory(child)
        menuItem "Unstage All":
          for _, child in stagedTree.children.pairs:
            unstageDirectory(child)
      menu "View":
        menuItem "Expand All":
          proc expandAll(node: RepoNode) =
            node.expanded = true
            for _, child in node.children.pairs:
              expandAll(child)
          expandAll(stagedTree)
          expandAll(unstagedTree)
        menuItem "Collapse All":
          proc collapseAll(node: RepoNode) =
            node.expanded = false
            for _, child in node.children.pairs:
              collapseAll(child)
          collapseAll(stagedTree)
          collapseAll(unstagedTree)
      menu "Help":
        menuItem "About":
          echo "dirgit - Directory-based Git GUI"

    group("main-content"):
      renderTreePane(sk, window, stagedTree, "Staged", true)
      renderTreePane(sk, window, unstagedTree, "Unstaged", false)

    renderActionBar(sk, window)

  sk.endUi()
  window.swapBuffers()

when defined(silkyTesting):
  window.onFrame = frameProc
  # In test mode, don't call refreshStatus() immediately - let tests set up first
  # The first frame will call refreshStatus() via refreshPending = true

when not defined(silkyTesting):
  # Main loop.
  refreshStatus()

  while not window.closeRequested:
    pollEvents()

    if window.buttonPressed[KeyF5]:
      refreshStatus()

    if sk.needsFrame(window):
      frameProc()
    else:
      let delay = sk.nextFrameDelay(window)
      sleep(min(delay, 16))
