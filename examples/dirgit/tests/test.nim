## Directory-based git GUI e2e tests.
## Run with: nim r -d:silkyTesting tests/test.nim (from dirgit folder)

when not defined(silkyTesting):
  {.error: "Must compile with -d:silkyTesting".}

import
  std/[math, unittest, times, os, osproc],
  vmath, silky,
  ../dirgit {.all.}

proc resetState() =
  ## Resets all state to initial values.
  refreshPending = true
  lastRefresh = 0.0

proc initTestState() =
  ## Sets up initial test state with a temp git repo.
  resetState()
  let testRepoPath = getTempDir() & "/dirgit-test-" & $epochTime().int
  createDir(testRepoPath)
  discard execShellCmd("git init " & quoteShell(testRepoPath))
  config.repoPath = testRepoPath
  # Initialize empty trees
  stagedTree = newRepoNode("", true)
  unstagedTree = newRepoNode("", true)
  statuses = @[]

proc cleanupTestState() =
  ## Cleans up test state.
  discard execShellCmd("rm -rf " & quoteShell(config.repoPath))

suite "dirgit E2E Tests":

  setup:
    initTestState()

  teardown:
    cleanupTestState()

  test "initial state - window present with panes":
    window.pumpFrame(sk)
    let root = sk.semantic.root
    check root != nil
    check root.kind == "Root"

  test "initial state - staged tree pane present":
    window.pumpFrame(sk)
    let node = sk.semantic.root.findByName("pane-frame-Staged", "Frame")
    check node != nil
    check node.rect.w > 0

  test "initial state - unstaged tree pane present":
    window.pumpFrame(sk)
    let node = sk.semantic.root.findByName("pane-frame-Unstaged", "Frame")
    check node != nil
    check node.rect.w > 0

  test "initial state - title panes visible":
    window.pumpFrame(sk)
    let stagedTitle = sk.semantic.root.findByText("Staged")
    let unstagedTitle = sk.semantic.root.findByText("Unstaged")
    check stagedTitle != nil
    check unstagedTitle != nil

  test "action bar group renders":
    window.pumpFrame(sk)
    let actionBar = sk.semantic.root.findByName("action-bar", "Group")
    check actionBar != nil

  test "main content group renders":
    window.pumpFrame(sk)
    let mainContent = sk.semantic.root.findByName("main-content", "Group")
    check mainContent != nil

suite "dirgit Git Integration Tests":

  setup:
    initTestState()

  test "git status parser handles modified files":
    let output = " M file1.txt\0 M file2.txt\0"
    let statuses = parseGitStatus(output)
    check statuses.len == 2
    check statuses[0].path == "file1.txt"
    check statuses[0].unstaged == true
    check statuses[0].staged == false

  test "git status parser handles staged files":
    let output = "M  file1.txt\0A  file2.txt\0"
    let statuses = parseGitStatus(output)
    check statuses.len == 2
    check statuses[0].path == "file1.txt"
    check statuses[0].staged == true
    check statuses[1].path == "file2.txt"
    check statuses[1].staged == true

  test "git status parser handles both staged and unstaged":
    let output = "MM file1.txt\0"
    let statuses = parseGitStatus(output)
    check statuses.len == 1
    check statuses[0].path == "file1.txt"
    check statuses[0].staged == true
    check statuses[0].unstaged == true

  test "git status parser handles deleted files":
    let output = " D file1.txt\0"
    let statuses = parseGitStatus(output)
    check statuses.len == 1
    check statuses[0].path == "file1.txt"
    check statuses[0].unstaged == true

  test "tree building groups by directory":
    let statuses = @[
      FileStatus(path: "subsystem-a/module1/file1.txt", staged: false, unstaged: true),
      FileStatus(path: "subsystem-a/module2/file2.txt", staged: false, unstaged: true)
    ]
    let tree = buildTree(statuses, false)
    check tree.isDir == true
    check tree.children.len == 1
    check "subsystem-a" in tree.children
    let subsystemA = tree.children["subsystem-a"]
    check subsystemA.isDir == true
    check subsystemA.children.len == 2

  test "propagateChangeCounts counts correctly":
    let statuses = @[
      FileStatus(path: "subsystem-a/file1.txt", staged: false, unstaged: true),
      FileStatus(path: "subsystem-a/file2.txt", staged: false, unstaged: true),
      FileStatus(path: "subsystem-b/file3.txt", staged: false, unstaged: true)
    ]
    let tree = buildTree(statuses, false)
    discard propagateChangeCounts(tree)
    let subsystemA = tree.children["subsystem-a"]
    check subsystemA.changeCount == 2
