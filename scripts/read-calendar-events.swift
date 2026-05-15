#!/usr/bin/env swift
// read-calendar-events.swift
// Lists Apple Calendar events in a date range via EventKit.
//
// Usage:
//   swift read-calendar-events.swift --start "YYYY-MM-DD" --end "YYYY-MM-DD"
//   swift read-calendar-events.swift --start "YYYY-MM-DD" --end "YYYY-MM-DD" --calendar "Work"
//
// Output (one event per line):
//   YYYY-MM-DD HH:mm | Calendar Name | Event Title
//   YYYY-MM-DD (all-day) | Calendar Name | Event Title

import EventKit
import Foundation

// MARK: - Args

var args = CommandLine.arguments.dropFirst()
var start = "", end = "", filterCalendar: String? = nil

while !args.isEmpty {
    let flag = args.removeFirst()
    guard !args.isEmpty else { fputs("Missing value for \(flag)\n", stderr); exit(1) }
    let val = args.removeFirst()
    switch flag {
    case "--start":    start = val
    case "--end":      end = val
    case "--calendar": filterCalendar = val
    default: fputs("Unknown flag: \(flag)\n", stderr); exit(1)
    }
}

guard !start.isEmpty, !end.isEmpty else {
    fputs("Usage: read-calendar-events.swift --start YYYY-MM-DD --end YYYY-MM-DD [--calendar NAME]\n", stderr)
    exit(1)
}

// MARK: - Date parsing

func parseDate(_ s: String) -> Date? {
    let f = DateFormatter()
    f.dateFormat = "yyyy-MM-dd"
    f.locale = Locale(identifier: "en_US_POSIX")
    return f.date(from: s)
}

guard let startDate = parseDate(start) else {
    fputs("Error: could not parse --start '\(start)'. Use YYYY-MM-DD\n", stderr); exit(1)
}
guard let parsedEnd = parseDate(end),
      let endDate = Calendar.current.date(byAdding: .day, value: 1, to: parsedEnd) else {
    fputs("Error: could not parse --end '\(end)'. Use YYYY-MM-DD\n", stderr); exit(1)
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

var calendars = store.calendars(for: .event)
if let name = filterCalendar {
    calendars = calendars.filter { $0.title == name }
    if calendars.isEmpty {
        fputs("Error: calendar '\(name)' not found\n", stderr); exit(1)
    }
}

let predicate = store.predicateForEvents(withStart: startDate, end: endDate, calendars: calendars)
let events = store.events(matching: predicate).sorted { $0.startDate < $1.startDate }

// MARK: - Output

let dateFmt = DateFormatter()
dateFmt.locale = Locale(identifier: "en_US_POSIX")

for event in events {
    let calName = event.calendar?.title ?? "Unknown"
    let dateStr: String
    if event.isAllDay {
        dateFmt.dateFormat = "yyyy-MM-dd"
        dateStr = "\(dateFmt.string(from: event.startDate)) (all-day)"
    } else {
        dateFmt.dateFormat = "yyyy-MM-dd HH:mm"
        dateStr = dateFmt.string(from: event.startDate)
    }
    print("\(dateStr) | \(calName) | \(event.title ?? "(no title)")")
}
