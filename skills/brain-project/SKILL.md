---
name: brain-project
description: Use when user wants to promote an inbox item to a project or note, manage project lifecycle (active/simmering/complete/archive), or generate research for a project.
---

# brain-project

Project lifecycle management: inbox → research → active project or note → simmering → complete → archive.

## Trigger
- "promote [X] to a project" / "turn [X] into a project"
- "promote [X] to a note" / "turn [X] into a note"
- "research [topic] for [project]"
- "[project] is simmering" / "park [project]"
- "complete project [X]" / "archive [X]"

## Sub-flows

---

### Inbox → Project

1. Read inbox item from `+ Inbox/<file>`
2. Load `rules/frontmatter.md` (project schema)
3. Slugify title → `<slug>`
4. Create folder `Projects/Active/<slug>/`
5. Create `Projects/Active/<slug>/CLAUDE.md`:
   ```markdown
   # <Project Title>

   **Goal:** <one-sentence purpose from inbox item>
   **Status:** active
   **Started:** YYYY-MM-DD

   ## Context
   <why this matters>

   ## Artifacts
   <!-- List files added to this folder as they are created -->
   - `<slug>.md` — main project note

   ## Related Memory
   <!-- Links to Memory/Notes/ that inform this project -->
   ```
6. Create `Projects/Active/<slug>/<slug>.md` (main note):
   ```yaml
   ---
   title: <title>
   status: active
   started: YYYY-MM-DD
   tags: [<inferred>]
   ---
   ```
   Sections: `## Goal`, `## Context`, `## Research` (placeholder), `## Plan` (placeholder), `## Related`
7. Scan `Memory/Notes/` by filename + tags for related knowledge → add wikilinks to `## Related`
8. Update `Projects MOC.md` under `## Active`: `- [[<slug>/<slug>]] — one-line description`
9. Delete (or confirm deletion of) the inbox item
10. Confirm: folder path, files created, MOC updated

---

### Inbox → Note

1. Read inbox item
2. Distill into knowledge note
3. Follow **brain-note** skill (step 3 onward) — full bidirectional linking + MOC update
4. Delete inbox item
5. Confirm

---

### Research phase

Trigger: "research [topic] for [project Y]"

1. Read `Projects/Active/<project-y>/CLAUDE.md` and main note for context
2. Create `Projects/Active/<project-y>/<topic-slug>.md` as research artifact
3. Update `CLAUDE.md` artifact index with new file entry
4. **If research is broadly reusable (not project-specific):** also promote to `Memory/Notes/<topic-slug>.md` using brain-note skill, then replace project-folder content with a wikilink to the memory note
5. Add wikilink to related memory note in project main note `## Related`
6. Confirm

---

### Status transitions

| From | Trigger | Action |
|------|---------|--------|
| Active | "simmering" / "park" | Update `status: simmering` in frontmatter; move folder to `Projects/Simmering/<slug>/`; update Projects MOC |
| Any | "complete" | Update `status: complete`; move folder to `Projects/Complete/<slug>/`; update Projects MOC |
| Complete | "archive" | Move folder to `x Archive/<slug>/`; remove from Projects MOC |

For all transitions: update the link in `Projects MOC.md` (move from old section to new section).

---

## Projects MOC Sections
- `## Active` — in-flight projects
- `## Simmering` — back burner
- `## Complete` — finished
Links format: `- [[<slug>/<slug>]] — one-line description`
