# Tasks

## 1. Project Setup and Configuration

- [x] 1.1 Create `dirgit.yaml` config file with default repo path and polling interval (2s)
  - Verification: Config loads and defaults are applied correctly

- [x] 1.2 Add CLI argument parsing for `--repo` and `--poll-interval`
  - Verification: Config loaded from dirgit.yaml defaults are applied

## 2. Git Status Integration

- [x] 2.1 Implement `git status --porcelain -z` output parser
  - Verification: Parser correctly categorizes staged/unstaged files

- [x] 2.2 Build `RepoNode` tree structure from parsed output
  - Verification: Tree reflects current repo state after parsing

## 3. Silky UI Components

- [x] 3.1 Implement `TreeView` with directory hierarchy and badge rendering
  - Verification: Tree displays correctly with badges on collapsed directories

- [x] 3.2 Create two-pane layout (staged left, unstaged right)
  - Verification: Both panes show correct file groups

- [x] 3.3 Implement context menu actions: "Stage subtree", "Unstage subtree"
  - Verification: Clicking stage/unstage executes git command

## 4. Event-Based Rendering Engine

- [x] 4.1 Adapt main loop from `eventbased.nim` pattern
  - Verification: `sk.needsFrame()` and `sk.requestFrame()` work correctly

- [x] 4.2 Implement polling-based status refresh (default 2s interval)
  - Verification: Status refreshes on timer, manual refresh via F5 works

- [x] 4.3 Implement async git command execution with `requestFrame()` callback
  - Verification: After staging/unstaging, UI updates on next frame

## 5. State Management

- [x] 5.1 Implement `RepoNode` state propagation (changeCount, expanded state)
  - Verification: Badge counts update correctly after changes

- [x] 5.2 Implement config loading/saving (`dirgit.yaml`)
  - Verification: Config loads from dirgit.yaml

## 6. Testing

- [x] 6.1 Write e2e test using Silky's `silkyTesting` mode
  - Verification: Test runs and checks badge counts match expected values

- [x] 6.2 Spin up temporary repo with nested directories, verify staging works
  - Verification: Badge counts change correctly after stage/unstage actions