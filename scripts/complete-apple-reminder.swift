// complete-apple-reminder.swift
// Marks an existing Apple Reminder as complete via EventKit.
//
// Usage:
//   complete-apple-reminder --id x-apple-reminder://UUID
//   complete-apple-reminder --id UUID
//
// Compile:
//   swiftc complete-apple-reminder.swift -o complete-apple-reminder -framework EventKit -framework Foundation

import Foundation
import EventKit

// MARK: - Arg parsing

var args = Array(CommandLine.arguments.dropFirst())
var rawID: String?

while !args.isEmpty {
    let flag = args.removeFirst()
    switch flag {
    case "--id": rawID = args.isEmpty ? nil : args.removeFirst()
    default:
        fputs("Unknown argument: \(flag)\n", stderr)
        exit(1)
    }
}

guard let rawID = rawID else {
    fputs("Usage: complete-apple-reminder --id <x-apple-reminder://UUID or UUID>\n", stderr)
    exit(1)
}

let identifier = rawID.hasPrefix("x-apple-reminder://")
    ? String(rawID.dropFirst("x-apple-reminder://".count))
    : rawID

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

    let predicate = store.predicateForReminders(in: nil)
    store.fetchReminders(matching: predicate) { reminders in
        defer { sema.signal() }

        guard let reminders = reminders else {
            fputs("Error: fetchReminders returned nil\n", stderr)
            exit(1)
        }

        guard let reminder = reminders.first(where: { $0.calendarItemIdentifier == identifier }) else {
            fputs("Error: reminder not found for ID: \(identifier)\n", stderr)
            exit(1)
        }

        reminder.isCompleted   = true
        reminder.completionDate = Date()

        do {
            try store.save(reminder, commit: true)
            print("completed: x-apple-reminder://\(identifier)")
        } catch {
            fputs("Error saving reminder: \(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }
}

sema.wait()
