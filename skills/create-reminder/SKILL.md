# Create Reminder Skill

## Trigger
Invoked when user says "remind me to X", "create a reminder for X", or similar natural-language reminder intent.

## Workflow

**Step 1 — Parse intent**
Extract: task title (required), due date/time (optional).
- If due date only (no time): default to 09:00:00 for the Apple Reminder.
- Normalize: `YYYY-MM-DD` for frontmatter, `YYYY-MM-DD HH:MM:SS` for AppleScript.

**Step 2 — Load second-brain context (if not already loaded)**
Read `~/Library/Mobile Documents/com~apple~CloudDocs/claude/second-brain/CLAUDE.md`.

**Step 3 — Scan for context links**
Using filesystem MCP, read filenames + frontmatter in:
- `Projects/Active/` — title/tags match task? If yes: `project: "[[filename-without-extension]]"`
- `Memory/Notes/` — title/tags match? If yes: `memory: "[[filename-without-extension]]"`
- `Reference/` — title/tags match? If yes: `reference: "[[filename-without-extension]]"`
Only link when unambiguous. Omit field entirely if no clear match.

**Step 4 — Generate filename**
Slugify title: lowercase, spaces→hyphens, strip punctuation.
Example: "Buy groceries" → `buy-groceries.md`
Check for collision in `Tasks/Active/` — append `-2`, `-3` if needed.

**Step 5 — Create task file**
Write `Tasks/Active/<slug>.md` with this frontmatter structure:

```yaml
---
title: <task title>
status: active
due: YYYY-MM-DD       # omit if no due date
repeat: once
tags: []
project: "[[slug]]"   # omit if no match
memory: "[[slug]]"    # omit if no match
reference: "[[slug]]" # omit if no match
---

<one-line description of the task>
```

**Step 6 — Create Apple Reminder via script**

No due date:
```bash
REMINDER_ID=$(create-apple-reminder --title "Buy groceries" --slug "buy-groceries")
```

With due date (`YYYY-MM-DD HH:MM:SS`):
```bash
REMINDER_ID=$(create-apple-reminder --title "Buy groceries" --slug "buy-groceries" --due "2026-04-10 09:00:00")
```

If `$REMINDER_ID` is empty or the script exits non-zero: report the error to the user and stop. Do not continue silently.

**Step 7 — Update task file with reminder ID**
Add to frontmatter (after `tags` line):
```yaml
reminder-id: <REMINDER_ID>
reminder-url: <REMINDER_ID>
```
Both fields hold the same `x-apple-reminder://UUID` value returned by the script.

**Step 8 — Update Tasks MOC**
File: `Memory/Maps/Tasks MOC.md`
Add under `## Active`:
```
- [[slug]] — Title (due: YYYY-MM-DD)
```
If no due date, omit the `(due: ...)` suffix.
If `repeat` ≠ `once`, also add under `## Recurring`.

**Step 9 — Confirm to user**
Output: task file path + `reminder-id` as a clickable deep link.
