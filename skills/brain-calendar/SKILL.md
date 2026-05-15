---
name: brain-calendar
description: Use when user wants to read, create, or check Apple Calendar events, schedule plans, trips, or work events, or link a second brain note/project to a calendar event.
---

# brain-calendar

Bidirectional Apple Calendar integration for the second brain.

## Trigger
- "add [event] to calendar" / "schedule [X]"
- "what's on my calendar [date/range]"
- "check my calendar for [date]"
- "create a calendar event for [trip/vacation/event]"
- "link this [note/project] to calendar"

## Before acting: load `rules/calendar.md`

This file contains calendar name mapping, date formats, and script references.

---

## Sub-flows

### Read calendar

1. Parse date range from user message. Default: today → +7 days if no range given.
2. Run:
   ```bash
   read-calendar-events --start "YYYY-MM-DD" --end "YYYY-MM-DD"
   # With filter:
   read-calendar-events --start "YYYY-MM-DD" --end "YYYY-MM-DD" --calendar "Work"
   ```
3. Present events as a readable list.
4. If user is planning something: surface any conflicts on overlapping dates.

---

### Create calendar event

1. Parse: title, start date/time, end date/time, all-day?, notes (optional).
2. Auto-detect calendar from `rules/calendar.md` mapping. If ambiguous, ask user.
3. **Check conflicts first:** run read script for the proposed date range.
4. Run:
   ```bash
   # All-day (trip/vacation):
   create-calendar-event \
     --title "Title" --start "YYYY-MM-DD" --end "YYYY-MM-DD" \
     --calendar "Trips+ Vacay" --all-day true --notes "Optional notes"

   # Timed event:
   create-calendar-event \
     --title "Meeting" --start "2026-06-01 10:00" --end "2026-06-01 11:00" \
     --calendar "Work"
   ```
5. If script exits non-zero: report error, stop. Do not proceed silently.
6. Store the returned UID in the related second brain note/project frontmatter:
   ```yaml
   calendar-event-id: <UID>
   calendar: <Calendar Name>
   ```
7. Confirm: event name, calendar, dates, UID, which note was updated.

---

### Link existing note to calendar

1. User points to an existing note/project and a date range.
2. Read note to extract event details.
3. Follow "Create calendar event" flow (steps 2–7).

---

## Error Handling

- Calendar not found → list available calendars from script stderr, ask user to choose.
- Script returns empty UID → report and stop; do not update frontmatter.
- Conflict found → surface it to user before creating; let user decide.
