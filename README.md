# TodoBar

A tiny macOS menu bar todo app for Obsidian-style markdown lists.

[![CI](https://github.com/erdemuslu/todo-bar/actions/workflows/ci.yml/badge.svg)](https://github.com/erdemuslu/todo-bar/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/erdemuslu/todo-bar?display_name=tag)](https://github.com/erdemuslu/todo-bar/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

<img src="docs/images/hero.png" width="360" alt="TodoBar dark popover with Personal and Work list tabs">

TodoBar lives in the menu bar and edits plain markdown files in place. There is
no database and no sync layer: the folder is the source of truth, so Obsidian,
Obsidian Sync, scripts and agents can keep writing to the same files.

## Features

- **Folder workspace, no lock-in.** Pick any folder with `type: todo-list`
  markdown files. Lists are discovered recursively; the archive folder is
  ignored.
- **Multiple lists, one click away.** A horizontal tab strip moves between
  `Personal`, `Work` or any other list; extra lists scroll and the active tab
  centers. `⚡ Focus` is the default category.
- **Obsidian Tasks syntax.** Due, scheduled, start, done and cancelled dates;
  `⏫ 🔼 🔽` priorities; tags; recurrence; 4-space subtasks.
- **Statuses that match the file.** `[ ]` open, `[x]` done, `[-]` cancelled,
  `[/]` in progress. Complete, cancel and reopen from the row menu. Click a
  task's text to read the full title in place; hover reveals a trash action.
- **Safe concurrent writes.** Every write re-reads the file, changes only the
  affected line and replaces the file atomically. No stale snapshot is ever
  written back.
- **No automatic cleanup.** TodoBar never moves or deletes completed rows; they
  stay in their list under Completed. Archive them yourself if you want.
- **English and Turkish UI.** Follows the macOS language. Starter files are plain
  English markdown; rename them freely. The compact dark interface keeps the
  list, not the chrome, in front.
- **Local only.** No network calls, no telemetry, no sandbox escape needed:
  TodoBar is a plain non-sandboxed utility that reads and writes the folder you
  choose.

## Install

Requires macOS 14 or later. Releases are universal (Apple Silicon and Intel).
You do not need Xcode to run the released app.

1. Download `TodoBar-<version>.zip` from
   [Releases](https://github.com/erdemuslu/todo-bar/releases/latest).
2. Unzip and move `TodoBar.app` to `/Applications`.
3. Launch it. The app has no Dock icon; look for the checklist icon in the
   menu bar.

TodoBar is ad-hoc signed, not notarized, so macOS may block the first launch:

- **macOS 15 and later:** open **System Settings → Privacy & Security**, click
  **Open Anyway** next to TodoBar, then confirm.
- **Older macOS:** Control-click `TodoBar.app`, choose **Open**, then confirm.

Power users can remove the quarantine flag instead:

```sh
xattr -dr com.apple.quarantine /Applications/TodoBar.app
```

### Build from source

Building requires Xcode 16+ (Swift 6 and SwiftUI macros):

```sh
git clone https://github.com/erdemuslu/todo-bar.git
cd todo-bar
bash Scripts/build-app.sh
open dist/TodoBar.app
```

If `swift` reports that the Xcode license has not been accepted, run
`sudo xcodebuild -license accept` once. This is a one-time requirement for
local builds; the downloaded release above does not need Xcode.

## First run

1. Click the menu bar icon and choose **Choose Folder…**.
2. Select the folder that holds your todo lists, for example
   `~/Documents/MyVault/Tasks`.
3. If the folder has no `type: todo-list` file yet, choose **Create New
   Structure** to create the three starter lists. Existing files are never
   overwritten.

The workspace can also be changed or reset from **Settings** (`⌘,`).

## Markdown format

A file is a todo list when its frontmatter says `type: todo-list`:

```markdown
---
title: "Personal Tasks"
type: todo-list
domain: personal
---

# 🏠 Personal Tasks

## ⚡ Focus
- [ ] Review the weekly plan 📅 2026-12-09 ⏫ #weekly
- [ ] Order coffee beans
    - [ ] Ethiopian, light roast
```

- `##` headings are categories; `⚡ Focus` is shown first.
- Task statuses: `[ ]`, `[x]`, `[-]`, `[/]`.
- Metadata follows the Obsidian Tasks emoji format: `📅` due, `⏳` scheduled,
  `🛫` start, `✅` done, `❌` cancelled, `⏫ 🔼 🔽` priority, `🔁` recurrence,
  `#tag`.
- Indent subtasks with 4 spaces or a tab.
- `📋` dashboard files (`type: tasks-dashboard`) are recognised but never
  edited. Folders named `Archive` are ignored entirely.

See [docs/FORMAT.md](docs/FORMAT.md) for the per-file contract and
[docs/WORKSPACE.md](docs/WORKSPACE.md) for discovery, ordering and scaffolding.

## Building this with an AI agent

The folder is plain markdown, so an AI coding agent can scaffold or maintain it.
A useful brief:

- create one `type: todo-list` file per list; `##` headings are categories;
- write `- [ ]` task lines and Obsidian Tasks metadata, and leave unrelated
  lines alone;
- re-read before writing, keep writes line-surgical, and never rebuild the file
  from a stale snapshot;
- let one agent own cleanup and backups, and keep the folder in git.

Point the agent at the folder; TodoBar stays a plain markdown reader/writer.

## Development

```sh
swift build            # debug build
swift test             # parser, writer, workspace and scaffold tests
bash Scripts/build-app.sh
```

```text
Sources/TodoBarCore/   workspace scan/scaffold, parser, model, file store, writer
Sources/TodoBar/       menu bar app, SwiftUI views, folder picker, watcher
Tests/TodoBarCoreTests/
docs/                  format and workspace contracts
Examples/DemoVault/    demo lists used for screenshots
```

The app targets macOS 14 and has no third-party dependencies. See
[CONTRIBUTING.md](CONTRIBUTING.md) before opening a pull request.

## License

[MIT](LICENSE)
