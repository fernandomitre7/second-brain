// create-apple-reminder.swift
// Creates an Apple Reminder via EventKit and prints its calendarItemIdentifier.
//
// Usage:
//   create-apple-reminder --title "Task name" --slug "task-slug"
//   create-apple-reminder --title "Task name" --slug "task-slug" --due "YYYY-MM-DD HH:MM:SS"
//
// Compile:
//   swiftc create-apple-reminder.swift -o create-apple-reminder -framework EventKit -framework Foundation

import Foundation
import EventKit

// MARK: - Arg parsing

var args = Array(CommandLine.arguments.dropFirst())
var title: String?
var slug: String?
var dueStr: String?

while !args.isEmpty {
    let flag = args.removeFirst()
    switch flag {
    case "--title": title = args.removeFirst()
    case "--slug":  slug  = args.removeFirst()
    case "--due":   dueStr = args.removeFirst()
    default:
        fputs("Unknown argument: \(flag)\n", stderr)
        exit(1)
    }
}

guard let title = title, let slug = slug else {
    fputs("Usage: create-apple-reminder --title TITLE --slug SLUG [--due 'YYYY-MM-DD HH:MM:SS']\n", stderr)
    exit(1)
}

// MARK: - Date parsing

func parseDue(_ s: String) -> Date {
    let fmt = DateFormatter()
    fmt.locale = Locale(identifier: "en_US_POSIX")
    fmt.dateFormat = "yyyy-MM-dd HH:mm:ss"
    guard let date = fmt.date(from: s) else {
        fputs("Error: invalid due date '\(s)' — expected YYYY-MM-DD HH:MM:SS\n", stderr)
        exit(1)
    }
    return date
}

// MARK: - Main

let store = EKEventStore()
let sema  = DispatchSemaphore(value: 0)

store.requestFullAccessToReminders { granted, error in
    if let error = error {
        fputs("Error requesting Reminders access: \(error.localizedDescription)\n", stderr)
        exit(1)
    }
    guard granted else {
        fputs("Reminders access denied — grant in System Settings > Privacy & Security > Reminders\n", stderr)
        exit(1)
    }

    // Prefer the list named "Reminders" to match the prior osascript behaviour;
    // fall back to the system default if it doesn't exist.
    let allLists = store.calendars(for: .reminder)
    guard let list = allLists.first(where: { $0.title == "Reminders" })
                     ?? store.defaultCalendarForNewReminders() else {
        fputs("Error: no Reminders list found\n", stderr)
        exit(1)
    }

    let reminder = EKReminder(eventStore: store)
    reminder.title    = title
    reminder.notes    = "second-brain/Tasks/Active/\(slug).md"
    reminder.calendar = list

    if let dueStr = dueStr {
        let dueDate = parseDue(dueStr)
        reminder.dueDateComponents = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute], from: dueDate
        )
        reminder.addAlarm(EKAlarm(absoluteDate: dueDate))
    }

    do {
        try store.save(reminder, commit: true)
        print("x-apple-reminder://\(reminder.calendarItemIdentifier)")
    } catch {
        fputs("Error saving reminder: \(error.localizedDescription)\n", stderr)
        exit(1)
    }

    sema.signal()
}

sema.wait()
