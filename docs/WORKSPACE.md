# Workspace and document architecture

todo-bar works on **one folder at a time**. That folder is the workspace: a
small, Obsidian-friendly document set that the app reads and edits in place.
There is no database, no index, and no hidden state inside the folder.

A typical workspace:

```text
Tasks/
├── 🏠 Personal Tasks.md            todo-list  (domain: personal)
├── 🏢 Work Tasks.md                todo-list  (domain: work)
└── 📋 Task Dashboard.md            tasks-dashboard (read-only for the app)
```

Two onboarding modes exist, and the app never mixes them:

| Situation | Mode | What the app does |
|---|---|---|
| The folder already has todo lists | **adopt** | Uses the files, names, headings and frontmatter exactly as they are. Never scaffolds, renames or normalises. |
| The folder has no todo list | **scaffold** (explicit) | Offers to create the three starter files above. Existing files are skipped, never overwritten. |

`Yeni Yapı Oluştur…` / `Create New Structure` scaffolds immediately after the
folder is picked; `Klasörü Değiştir…` / `Change Folder` adopts a folder and only
shows the scaffold offer when no todo list is found. A user can also pick a
single `.md` file: its folder becomes the workspace and that file is opened.

## Document roles

Every markdown file under the workspace is inspected once per scan. Only
explicit todo lists are adopted; everything else is ignored.

| Frontmatter `type` | Role | Editable |
|---|---|---|
| `todo-list` | todo list | yes |
| `tasks-dashboard`, `dashboard` | dashboard | no (never written) |
| any other `type`, or no `type` | ignored | no |

Details:

- `type: todo-list` is the only opt-in. Project checklists, meeting notes and
  dashboards are never adopted, even when they contain checkboxes. Code fences
  are skipped by the parser, so a stray `- [ ]` inside a ` ```tasks ` query
  block does not make a note look like a list.
- Archive folders (named `Archive`) are skipped entirely: the app treats them
  as read-only and never writes there. Other folders are walked up to 4 levels
  deep, skipping hidden folders.
- Discovery never lists more than 500 documents. File identity is the path
  relative to the workspace root.

## Frontmatter

Only top-level scalar `key: value` lines are read. Nested maps, lists and block
scalars are ignored. The app never rewrites frontmatter.

| Key | Used for |
|---|---|
| `type` | role detection; only `todo-list` is adopted |
| `title` | label in the tab strip; falls back to the file name |
| `domain` | free-form list kind (`personal`, `work`, …) |
| `order` | optional app extension; integer that sorts the tabs |

`created` / `updated` are preserved untouched. The app never adds or rewrites
frontmatter.

File order: `order` ascending, then Finder-style natural file name order. The
order is deterministic, so the same folder always shows the same first file.

## Scaffold contents

`WorkspaceScaffolder` creates three starter files with `today` in `created` /
`updated`:

- **🏠 Personal Tasks.md** — `type: todo-list`, `domain: personal`.
  Sections: `⚡ Focus`, `🏡 Home & Errands`, `💰 Finance & Admin`,
  `🫀 Health`, `📚 Reading & Learning`, `🎯 Long Term`.
- **🏢 Work Tasks.md** — `type: todo-list`, `domain: work`. Sections:
  `⚡ Focus`, `🤖 Projects`, `👥 Team & Leadership`, `📩 HR & Process`,
  `📦 Backlog`.
- **📋 Task Dashboard.md** — `type: tasks-dashboard`, `domain: personal`.
  Tasks-plugin query blocks: overdue, today, `⚡ Focus`, next 7 days, work,
  personal, done today. Queries use `path includes <folder>`.

The starter files are deliberately plain and English; rename the files,
headings and domains freely. Scaffolding never touches an existing file.

Todo-bar creates no README, index, config or hidden file inside the workspace.
The folder stays a plain Obsidian folder.

## Switching lists

The popover shows every discovered list in a horizontal tab strip under the
toolbar. Each tab keeps its open-task count; with more lists the strip scrolls
and the active tab centers. The toolbar itself keeps the folder name, so
"where am I" (workspace) and "which list" (tab strip) never compete. The active
list's headings become the category picker, and its open/completed tasks fill
the popover. Task titles are click-to-expand: click the text to read the full
title, click again to collapse.

## Adopt-mode guarantees

When a folder already contains todo lists:

- No file is created, renamed, moved or deleted.
- Frontmatter is not rewritten, including legacy keys or a `domain` value that
  differs from the starter.
- Headings keep their exact text and order. The only headings the app may add
  are new `## …` sections the user creates explicitly through the add-task
  flow, and only in the selected file.
- The app never archives or deletes completed rows automatically. They stay in
  their category and appear under Completed until the user or an external tool
  moves them.
- Writes stay [surgical](FORMAT.md): the file is re-read immediately before
  writing, only one line changes, and the write is atomic.

## What the app never touches

- `.obsidian/`, `.trash/`, hidden files and folders.
- Files whose `type` is not `todo-list`.
- Dashboard files and folders named `Archive`.
- Files larger than 4 MB or not valid UTF-8 (they are skipped, not repaired).

## Using it with an existing vault

Point todo-bar at a folder such as `~/Documents/MyVault/Tasks`. Discovery finds
the `todo-list` documents and the `tasks-dashboard`, skips archive folders, and
creates nothing. The vault keeps working in Obsidian exactly as before: the app
only toggles or adds the line you touch.

To start a new area, pick an empty folder (or any folder without todo lists)
and accept the scaffold offer. To adopt a different folder that has its own
structure, just pick it — todo-bar reads whatever `todo-list` files it finds
instead of imposing the three-file layout.

## Known limitations

- One workspace at a time, one visible document at a time.
- Subtasks are shown with indentation; there is no tree editing (move/promote
  a parent with its children) in the popover.
- Archiving is out of scope: the app never moves, reads or deletes archived
  rows; use your own tooling if you keep one.
- No drag-and-drop reordering or cross-file task moves.
- Scaffolding never merges into an existing file, even if it has a compatible
  name and role; it only adds missing files.
