# Complete Task Skill

## Trigger
Invoked when user says "complete task X", "mark X as done", "finish X", "done with X", or similar task-completion intent.

## Workflow

**Step 1 — Find the task file**
Search `Tasks/Active/` for the matching `.md` file. Match by:
- Slug in filename (e.g., "buy groceries" → `buy-groceries.md`)
- `title:` in frontmatter

If multiple files could match, ask the user to clarify before proceeding.

**Step 2 — Read file**
Read the full content. Extract:
- `title` — for MOC entry
- `slug` — filename without `.md` extension
- `reminder-id` — the `x-apple-reminder://UUID` value (may be absent)

**Step 3 — Update frontmatter**
Modify in memory:
- `status: active` → `status: done`
- Add or overwrite `completed: YYYY-MM-DD` (today's date)

Insertion order for `completed:`: after `reminder-url:` if present, otherwise before the closing `---` of the frontmatter block.

**Step 4 — Move file to Tasks/Done/**
Write updated content to `Tasks/Done/<slug>.md`, then delete `Tasks/Active/<slug>.md`.

**Step 5 — Update Tasks MOC**
File: `Memory/Maps/Tasks MOC.md`

- Remove the `[[slug]]` line from `## Active` (and from `## Recurring` if present there)
- Insert at the top of `## Recently Done`:
  ```
  - [[slug]] — Title (completed: YYYY-MM-DD)
  ```

**Step 6 — Complete Apple Reminder (if linked)**
If `reminder-id` was present in frontmatter, run:
```bash
complete-apple-reminder --id <reminder-id>
```

If the binary exits non-zero: report the error to the user. Do not attempt to roll back the file — it is already in `Tasks/Done/`.

**Step 7 — Confirm to user**
Report:
- Task slug marked done and moved to `Tasks/Done/`
- Reminder completed (or "no linked reminder" if `reminder-id` was absent)
