# Spec Delta

## Purpose

Provides a directory-oriented view of staged and unstaged git changes so users can see which subsystem is edited and accept or reject edits per directory.

## ADDED Requirements

### Requirement: Directory tree groups files by parent directory
The system SHALL display staged and unstaged files grouped under their parent directories in a tree view.

#### Scenario: User opens dirgit for a repo
- **WHEN** the repo contains changes in nested directories
- **THEN** the tree shows directory nodes with their child files

### Requirement: Directory nodes display pending change count badge
The system SHALL show a numeric badge on each closed directory node indicating the number of changed files inside.

#### Scenario: Badge reflects change count
- **WHEN** a closed directory contains 3 changed child files
- **THEN** the badge displays "3"

### Requirement: User can stage all files in a directory
The system SHALL allow staging all files under a directory with one action.

#### Scenario: Stage directory
- **WHEN** the user clicks "Stage" on a directory node
- **THEN** all child files become staged and the directory badge updates to 0

### Requirement: User can unstage all files in a directory
The system SHALL allow unstaging all files under a directory with one action.

#### Scenario: Unstage directory
- **WHEN** the user clicks "Unstage" on a directory node
- **THEN** all child files become unstaged

### Requirement: Two panes for staged and unstaged views
The system SHALL show separate tree panes for staged and unstaged files.

#### Scenario: User views both panes
- **WHEN** the repo has both staged and unstaged changes
- **THEN** the left pane shows the staged tree and the right pane shows the unstaged tree

### Requirement: Configurable polling interval
The system SHALL poll git status at a configurable interval, defaulting to 2 seconds.

#### Scenario: Poll interval from config
- **WHEN** the user sets pollInterval to 5s in dirgit.yaml
- **THEN** the system checks git status every 5 seconds