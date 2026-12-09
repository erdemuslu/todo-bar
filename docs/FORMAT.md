# Markdown format

todo-bar treats a workspace folder of UTF-8 markdown files as its database —
one file visible at a time. The folder can live anywhere on disk, including
inside an Obsidian vault. todo-bar never talks to Obsidian; Obsidian is just
another editor of the same plain files.

Which files belong to the workspace (task documents vs. dashboards vs. ignored
notes) is described in [WORKSPACE.md](WORKSPACE.md). Everything below applies to
a single task document.

All writes are surgical: only the affected line (or the one inserted/removed
line) changes. The rest of the file is byte-identical, including frontmatter,
prose, code blocks, blank lines, and metadata it does not understand.

## Line endings and trailing newline

- The file's line ending is detected: if it contains at least one `CRLF`
  (`\r\n`), the whole file is treated as CRLF; otherwise LF (`\n`).
- The trailing-newline state is preserved. A file that ends without a newline
  still ends without one after a toggle or delete. Adding a task at the end of
  such a file also keeps the final line unterminated.
- Files are read and written as UTF-8. Invalid UTF-8 is reported, never
  rewritten.

## Frontmatter

A leading block delimited by lines that are exactly `---` is frontmatter. It is
skipped by the parser and is never modified. An unclosed `---` block is not
treated as frontmatter.

```markdown
---
app: todo-bar
schema: 1
---
```

## Categories

A category is a level-2 heading:

```markdown
## İş
```

- Only `##` counts. `#` titles and `###`/deeper headings are ignored for
  grouping; a task under a `###` heading still belongs to the nearest preceding
  `##` category.
- A task belongs to the nearest preceding `##` heading.
- Tasks before the first `##` heading are invalid per the todo contract. They
  stay untouched in the file but are hidden and can never be written by the
  app.
- A category containing `Focus` is shown first and used as the default, even
  if the file order differs.
- Duplicate heading titles are allowed. Tasks stay grouped under the heading
  occurrence they follow. The add-task picker lists each title once and adds to
  the first heading with that title.
- Empty categories are valid; a heading may have no tasks.

## Task lines

A task line matches:

```text
^(\s*)([-*+])\s+\[(.)\]\s+(.*)$
```

In words: optional indentation, one bullet (`-`, `*`, `+`), whitespace, a
checkbox with exactly one status character, whitespace, then the body.

`- [ ] Görev` is the canonical form used for new tasks.

A line with an empty body (`- [ ] `) is a valid task line that hand-written
vault files use to pre-create sections. The popover hides these placeholder
rows because there is nothing to show or toggle; the app never removes them
from the file and never writes to them.

### Status characters

| Char | Meaning  | Writable |
|---|---|---|
| ` `  | todo     | yes (complete or cancel) |
| `x` / `X` | done | yes (reopen) |
| `-`  | cancelled | yes (un-cancel) |
| `/`  | in progress | no (read-only) |
| anything else | unknown | no (read-only) |

In-progress and unknown statuses are displayed with a badge and never receive
an in-place status write. Deleting any line through the row context menu is
still allowed: deletion is an explicit user action on the whole line, not a
status rewrite.

### Body metadata

The body is stored verbatim. These tokens are parsed for display only:

| Token | Meaning |
|---|---|
| `📅 YYYY-MM-DD` | due date |
| `⏳ YYYY-MM-DD` | scheduled date |
| `🛫 YYYY-MM-DD` | start date |
| `✅ YYYY-MM-DD` | done date |
| `❌ YYYY-MM-DD` | cancelled date |
| `🔁 <rule>` | recurrence rule |
| `🔺` `⏫` `🔼` `🔽` `⏬` | priority: highest, high, medium, low, lowest |
| `#tag` | tag (Unicode letters, digits, `_`, `-`, `/`) |
| `[[wikilink]]` | wikilink |

For the visible title, the parser removes the five date tokens, priority
emoji, tags, and the recurrence token with its rule, then collapses runs of
whitespace to a single space. Wikilinks remain visible as typed. The stripped
title is never written back; only the exact changes below are written.

A `🔁` rule extends from the emoji up to the next metadata token (or end of
body), so `🔁 every week #routine` yields the rule `every week` and the tag
`routine`.

## Fenced code blocks

Lines inside fenced code blocks (``` ``` ``` or `~~~`) are ignored completely,
including lines that look like tasks. This is required for Obsidian Tasks
query blocks:

````markdown
```tasks
not done
- [ ] bu satır görev değildir
```
````

The closing fence must use the same character as the opening fence and be at
least as long. An unclosed fence hides everything to the end of the file.

## Write rules

The app re-reads the file immediately before every write, applies the change
to that fresh text, and only then replaces the file atomically. Obsidian,
Obsidian Sync and agents write to the same files, so a stale in-memory snapshot
is never used to rebuild the whole file.

The target line is located by its exact original text within the fresh file.
If more than one parsed task line has that exact text, the app refuses to
write, reloads the file, and shows the non-blocking message
`aynı metinli birden fazla görev var`. If the line no longer exists (the file
changed externally), the write is refused and the file is reloaded.

| Action | Exact change |
|---|---|
| todo → done | status becomes `x`; every existing `✅`/`❌` date token is removed; ` ✅ <today>` is appended at the end of the line |
| done (or `X`) → todo | status becomes a space; every existing `✅`/`❌` date token is removed |
| todo → cancelled | status becomes `-`; every existing `✅`/`❌` date token is removed; ` ❌ <today>` is appended |
| cancelled → todo | status becomes a space; every existing `✅`/`❌` date token is removed |
| complete an already-done task | same as todo → done, so a second completion on the same day is byte-identical (idempotent) |
| add task | `- [ ] <text>` is inserted after the last task line of the chosen category (subtasks included), otherwise right after its `##` heading. A new category is appended as a blank line, `## <heading>` and then the task. A category is mandatory |
| delete | exactly that one line is removed |
| in-progress (`/`) or unknown | no checkbox toggle, no status write |

Additional details:

- Subtasks are lines indented with 4 spaces (or a tab) under their parent. The
  app shows the indentation but never reparents or restructures them.
- Completing or cancelling a task preserves indentation, bullet character, and
  the whitespace between the bullet, checkbox, and body. Only the status
  character and the date token change.
- A write never reflows or trims any other line in the file.
- Empty task text is rejected. Line breaks typed into the add field are folded
  into spaces.
- Adding a brand-new category keeps a blank line before the heading as the
  contract requires.

## Completed rows

Completed and cancelled rows stay in their list and are shown under
Completed. The app never moves or deletes them automatically; archive them with
your own tooling if you keep an archive.

## Atomic file writes

Writes go to a temporary file in the same directory, are given the original
file's POSIX permissions, and are then moved over the original with
`rename(2)`. The original is never truncated in place, so a crash cannot leave
a half-written file. The in-memory snapshot is updated immediately after a
successful write, and the directory watcher debounces directory events for
~150 ms, so the app's own write is not mistaken for an external edit.

## Known limitations (MVP)

- One workspace and one visible task document at a time.
- Subtasks are displayed with indentation, but there is no tree UI: moving,
  promoting or deleting a parent with its children is done in Obsidian.
- Dashboard files and folders named `Archive` are recognised/skipped, never
  written.
- Tasks inside HTML blocks or blockquotes are not special-cased.
- Mixed LF/CRLF files are normalised to CRLF on write because a file cannot
  round-trip both endings through one line-ending mode.
- No due-date grouping, recurrence rescheduling, drag reorder, notifications,
  launch at login, or global hotkey.
