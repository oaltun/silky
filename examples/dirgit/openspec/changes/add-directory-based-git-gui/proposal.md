# Proposal

## Why
The current git GUI shows a flat list of all modified files, making it difficult to see which subsystem (directory) is being edited. When multiple subsystems are in a single repo, developers lose track of which files belong to which subsystem, leading to confusion and lost commit correspondence.

## What Changes
- Introduce a directory-based git GUI with a tree view showing files grouped by directory.
- Each directory node displays a badge with the number of pending changes.
- Provide two panes: staged (left) and unstaged (right) for simultaneous viewing.
- Add toolbar actions to stage/unstage all files in a directory with one click.
- Support configurable polling interval (default 2s) and repo path via config file.

## Capabilities
### New Capabilities
- **dir-based-git-gui**: Provides a directory-oriented view of staged and unstaged files, with per-directory staging actions and badge indicators.

### Modified Capabilities
- None.

## Impact
- Adds UI components in Silky for tree view and badge rendering.
- Introduces new commands for directory-wide staging/unstaging using `git add`/`git reset`.
- Requires configuration file `dirgit.yaml` for repo path and poll interval.
- Implementation will be event-based, redrawing only when necessary (input, status change, manual refresh).