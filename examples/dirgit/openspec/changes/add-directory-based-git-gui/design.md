# Design

## Context
The project is `dirgit.nim` - a git GUI prototype in the Silky framework. It currently copies the eventbased demo. The change adds directory-based git staging capabilities.

## Goals / Non-Goals

**Goals:**
- Implement event-based rendering (draw only on demand)
- Show staged/unstaged files in two side-by-side tree panes
- Display change count badge on collapsed directories
- Stage/unstage entire directories with one action
- Support configurable polling via `dirgit.yaml`
- Full e2e tests against real git repos (no mocking)

**Non-Goals:**
- libgit2 integration (use CLI `git status -z` for simplicity)
- Multi-repo awareness (each dirgit instance handles one repo)
- Performance optimization for huge repos (polling-based refresh)

## Decisions

### 1. Data Source: Git CLI (`git status -z`)
**Why:** CLI approach is simpler, portable, and works everywhere Git is installed. The output is parseable with null separators avoiding filename edge cases.

**Alternatives:** libgit2 bindings would provide tighter integration and potentially better performance, but adds dependency complexity. Defer until CLI approach is proven.

### 2. Event-Based Rendering
Reuse the pattern from `eventbased.nim`:
```
┌────────────────────────────────────────────┐
│  while !window.closeRequested              │
│    pollEvents()  ← OS events (click, key)  │
│    if timerDue: refreshStatus()             │
│    if needsFrame: frameProc()               │
│    else: sleep(delay)                       │
└────────────────────────────────────────────┘
```
**Why:** This pattern ensures redraws only when necessary, matching desktop app conventions.

### 3. Two-Tree Layout
- Left pane: `stagedTree: TreeView`
- Right pane: `unstagedTree: TreeView`
- `HBox` layout with splitter between

**Why:** Allows side-by-side comparison. Users can quickly see what's staged vs unstaged.

### 4. Repository Data Model
```
RepoNode = ref object
  path: string
  isDir: bool
  isStaged: bool     # meaningful for files
  status: set[FileStatus]
  children: Table[string, RepoNode]
  changeCount: int   # propagated count from children
```

**Why:** Simple recursive structure matches tree UI. Status includes modified/added/deleted/etc.

### 5. Status Parsing
```nim
# git status --porcelain -z
# Output: " M file.txt\0M  file2.txt\0..."
# Prefix 2 chars: X Y (X=staged, Y=workdir)
# Space = untracked, M = modified, A = added, D = deleted, etc.
```

**Why:** Porcelain format is stable and documented. Null separator handles any filename.

### 6. Polling Engine
```nim
var lastRepoCheck = 0.0
proc shouldRefresh(): bool =
  epochTime() - lastRepoCheck >= pollInterval
  
proc refreshStatus() =
  # Run git status, rebuild RepoNode tree, request frame
  lastRepoCheck = epochTime()
  sk.requestFrame()
```

### 7. Badge Rendering in Tree Nodes
Compose each folder node as `HBox`:
```
┌── HBox ──┐
│  Icon    │  Label "subsystem-100"  │  BadgeLabel "3"
└──────────┘
```

The badge is a `Label` with red background, shown only when `changeCount > 0`.

### 8. Stage/Unstage Action
```nim
proc stagePath(path: string) =
  execShellCmd("git add -- " & path)
  
proc unstagePath(path: string) =
  execShellCmd("git reset -- " & path)
```

**Why:** CLI commands block until complete. Simple and reliable. For async version, spawn shell process and request frame when done.

## Risks / Trade-offs

- [Risk] Polling every 2s may miss rapid changes → [Mitigation] Add manual refresh button (F5).
- [Risk] Large repos may have slow `git status` → [Mitigation] Show spinner during scan, consider incremental updates later.
- [Risk] User edits while status scan is running → [Mitigation] Git CLI handles this gracefully; may see partial state temporarily.
- [Risk] Windows path separators in git output → [Mitigation] Normalize paths with `os.normPath`.
- [Risk] Shell escaping for paths with spaces/special chars → [Mitigation] Use `escapeShellArg` when building commands.