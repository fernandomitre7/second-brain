#!/usr/bin/env swift
// create-calendar-event.swift
// Creates an Apple Calendar event via EventKit and prints the event UID.
//
// Usage:
//   swift create-calendar-event.swift --title "Title" --start "YYYY-MM-DD" --end "YYYY-MM-DD" --calendar "Calendar Name"
//   swift create-calendar-event.swift --title "Title" --start "YYYY-MM-DD HH:mm" --end "YYYY-MM-DD HH:mm" --calendar "Work"
//   swift create-calendar-event.swift ... --all-day true --notes "Optional notes"
//
// Dates: "YYYY-MM-DD" for all-day, "YYYY-MM-DD HH:mm" for timed events.
// Output: event UID string on stdout, errors on stderr, exit 1 on failure.

import EventKit
import Foundation

// MARK: - Args

var args = CommandLine.arguments.dropFirst()
var title = "", start = "", end = "", calendar = "", notes = "", allDay = false

while !args.isEmpty {
    let flag = args.removeFirst()
    guard !args.isEmpty else { fputs("Missing value for \(flag)\n", stderr); exit(1) }
    let val = args.removeFirst()
    switch flag {
    case "--title":    title = val
    case "--start":    start = val
    case "--end":      end = val
    case "--calendar": calendar = val
    case "--notes":    notes = val
    case "--all-day":  allDay = val.lowercased() == "true"
    default: fputs("Unknown flag: \(flag)\n", stderr); exit(1)
    }
}

guard !title.isEmpty, !start.isEmpty, !end.isEmpty, !calendar.isEmpty else {
    fputs("Usage: create-calendar-event.swift --title TITLE --start START --end END --calendar CALENDAR [--notes NOTES] [--all-day true]\n", stderr)
    exit(1)
}

// MARK: - Date parsing

func parseDate(_ s: String) -> Date? {
    let fmts = ["yyyy-MM-dd HH:mm", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd"]
    for fmt in fmts {
        let f = DateFormatter()
        f.dateFormat = fmt
        f.locale = Locale(identifier: "en_US_POSIX")
        if let d = f.date(from: s) { return d }
    }
    return nil
}

guard let startDate = parseDate(start) else {
    fputs("Error: could not parse --start '\(start)'. Use YYYY-MM-DD or YYYY-MM-DD HH:mm\n", stderr); exit(1)
}
guard let endDate = parseDate(end) else {
    fputs("Error: could not parse --end '\(end)'. Use YYYY-MM-DD or YYYY-MM-DD HH:mm\n", stderr); exit(1)
}

// MARK: - EventKit

let store = EKEventStore()
let sema = DispatchSemaphore(value: 0)
var authError: Error?

if #available(macOS 14.0, *) {
    store.requestFullAccessToEvents { _, err in authError = err; sema.signal() }
} else {
    store.requestAccess(to: .event) { _, err in authError = err; sema.signal() }
}
sema.wait()

if let err = authError {
    fputs("Calendar access error: \(err.localizedDescription)\n", stderr); exit(1)
}

guard let cal = store.calendars(for: .event).first(where: { $0.title == calendar }) else {
    let available = store.calendars(for: .event).map(\.title).joined(separator: ", ")
    fputs("Error: calendar '\(calendar)' not found. Available: \(available)\n", stderr); exit(1)
}

let event = EKEvent(eventStore: store)
event.title = title
event.startDate = startDate
event.endDate = endDate
event.isAllDay = allDay
event.notes = notes.isEmpty ? nil : notes
event.calendar = cal

do {
    try store.save(event, span: .thisEvent)
    print(event.eventIdentifier ?? "")
} catch {
    fputs("Error saving event: \(error.localizedDescription)\n", stderr); exit(1)
}
