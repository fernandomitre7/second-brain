---
name: brain-note
description: Use when user wants to add, create, or save a note to the second brain, or when saving knowledge, research, or a concept for future reference.
---

# brain-note

Smart note creation with bidirectional linking.

## Trigger
"add a note about X", "create a note on X", "save this as a note", "note this down", "capture this"

## Workflow

**Step 1 — Parse intent**
Extract: title (required), body/content, tags.

**Step 2 — Load rules**
Read `rules/frontmatter.md` (note schema) and `rules/moc-format.md`.

**Step 3 — Slugify title**
Lowercase, spaces→hyphens, strip punctuation. Example: "Go Concurrency Patterns" → `go-concurrency-patterns.md`

**Step 4 — Check for existing note**
Does `Memory/Notes/<slug>.md` exist?
- Yes → offer to update instead of create. If updating, skip to step 7.
- No → continue.

**Step 5 — Find related notes (by title + tags only — no full reads)**
Scan filenames in `Memory/Notes/`. Read only frontmatter (first ~10 lines) of each file.
Match if: tags overlap with new note's inferred tags OR filename slug shares key terms with title.
Collect matched slugs.

**Step 6 — Find relevant MOCs**
Scan filenames in `Memory/Maps/`. Match by title keyword overlap with the new note's topic.
If no clear match: flag in note body with `<!-- TODO: link to MOC -->`.

**Step 7 — Create note file**
Write `Memory/Notes/<slug>.md`:
```yaml
---
title: <title>
tags: [<inferred tags>]
last-updated: YYYY-MM-DD
---
```
Body: content provided by user, plus a `## Related` section with wikilinks to matched notes and MOC(s).

**Step 8 — Bidirectional update**
For each matched note from step 5:
- Read it.
- If it has a `## Related` section: append `- [[new-slug]]`.
- If not: add `\n## Related\n\n- [[new-slug]]` at end of file.

**Step 9 — Update MOC(s)**
For each matched MOC from step 6:
- Insert under `## Notes`: `- [[Note Title]] — one-line description`

**Step 10 — Confirm**
Report: file created at path, MOCs updated, notes that received backlinks.

## Edge Cases
- No related notes found → create standalone, note it's not yet linked
- Multiple MOCs match → link to all
- Note already exists → offer update or abort (never silently overwrite)
