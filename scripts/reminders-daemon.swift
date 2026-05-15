// reminders-daemon.swift
// Merged EventKit daemon + sync logic. No subprocesses.
//
// Compile:
//   swiftc reminders-daemon.swift -o reminders-daemon -framework EventKit -framework Foundation

import Foundation
import EventKit

// MARK: - Config

let brainPath       = "\(NSHomeDirectory())/Library/Mobile Documents/com~apple~CloudDocs/claude/second-brain"
let tasksActivePath = URL(fileURLWithPath: "\(brainPath)/Tasks/Active")
let tasksDonePath   = URL(fileURLWithPath: "\(brainPath)/Tasks/Done")
let tasksMOCPath    = URL(fileURLWithPath: "\(brainPath)/Memory/Maps/Tasks MOC.md")
let logFilePath     = "\(NSHomeDirectory())/Library/Logs/reminders-sync.log"
let debounceSeconds: TimeInterval = 1.0

// MARK: - Logging

private let logFmt: DateFormatter = {
    let f = DateFormatter()
    f.dateFormat = "yyyy-MM-dd HH:mm:ss"
    return f
}()

private let logQueue = DispatchQueue(label: "com.mitre.reminders-sync.log")

func log(_ message: String) {
    let line = "[\(logFmt.string(from: Date()))] daemon: \(message)\n"
    guard let data = line.data(using: .utf8) else { return }
    logQueue.async {
        if let handle = FileHandle(forWritingAtPath: logFilePath) {
            handle.seekToEndOfFile()
            handle.write(data)
            handle.closeFile()
        } else {
            try? line.write(toFile: logFilePath, atomically: false, encoding: .utf8)
        }
    }
}

// MARK: - TaskFile

struct TaskFile {
    let filePath: URL
    let slug: String
    let title: String
    let reminderID: String?
    private let content: String

    init?(url: URL) {
        guard let raw = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        self.filePath   = url
        self.slug       = url.deletingPathExtension().lastPathComponent
        self.content    = raw
        self.title      = TaskFile.frontmatterValue(key: "title", in: raw)
                          ?? url.deletingPathExtension().lastPathComponent
        self.reminderID = TaskFile.frontmatterValue(key: "reminder-id", in: raw)
    }

    private static func frontmatterValue(key: String, in content: String) -> String? {
        var dashCount = 0
        for line in content.components(separatedBy: "\n") {
            if line == "---" {
                dashCount += 1
                if dashCount == 2 { break }
                continue
            }
            if dashCount == 1 && line.hasPrefix("\(key):") {
                let value = line.dropFirst("\(key):".count).trimmingCharacters(in: .whitespaces)
                return value.isEmpty ? nil : value
            }
        }
        return nil
    }

    func markDone(completionDate: String, doneDir: URL) throws {
        var lines = content.components(separatedBy: "\n")

        // status: active → done
        lines = lines.map { $0 == "status: active" ? "status: done" : $0 }

        // Update or insert completed: field
        if let idx = lines.firstIndex(where: { $0.hasPrefix("completed:") }) {
            lines[idx] = "completed: \(completionDate)"
        } else if let idx = lines.firstIndex(where: { $0.hasPrefix("reminder-url:") }) {
            lines.insert("completed: \(completionDate)", at: idx + 1)
        } else {
            // Insert before the closing --- of the frontmatter block
            var dashCount = 0
            var inserted = false
            for (idx, line) in lines.enumerated() {
                if line == "---" {
                    dashCount += 1
                    if dashCount == 2 {
                        lines.insert("completed: \(completionDate)", at: idx)
                        inserted = true
                        break
                    }
                }
            }
            if !inserted {
                throw NSError(
                    domain: "TaskFile", code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "Malformed frontmatter in \(filePath.lastPathComponent)"]
                )
            }
        }

        let updated = lines.joined(separator: "\n")
        let dest = doneDir.appendingPathComponent(filePath.lastPathComponent)
        // Write updated content (atomically via temp file), then remove source.
        // Worst case if interrupted after write: file exists in both Active and Done;
        // the next sync pass will safely overwrite Done and re-remove Active.
        try updated.write(to: dest, atomically: true, encoding: .utf8)
        try FileManager.default.removeItem(at: filePath)
    }
}

// MARK: - MOCUpdater

struct MOCUpdater {
    static func update(mocURL: URL, slug: String, title: String, completed: String) throws {
        var content = try String(contentsOf: mocURL, encoding: .utf8)

        // Remove any existing reference to this slug
        let removePattern = try NSRegularExpression(
            pattern: #"- \[\["# + NSRegularExpression.escapedPattern(for: slug) + #"\]\][^\n]*\n"#
        )
        content = removePattern.stringByReplacingMatches(
            in: content,
            range: NSRange(content.startIndex..., in: content),
            withTemplate: ""
        )

        // Entry to insert at top of Recently Done section
        let entry = "- [[\(slug)]] — \(title) (completed: \(completed))\n"

        // Plain string insertion — no regex template, no escaping issues
        let headerWithBlank = "## Recently Done\n\n"
        let headerBare      = "## Recently Done\n"

        if let range = content.range(of: headerWithBlank) {
            content.replaceSubrange(range, with: headerWithBlank + entry)
        } else if let range = content.range(of: headerBare) {
            content.replaceSubrange(range, with: headerBare + "\n" + entry)
        } else {
            throw NSError(
                domain: "MOCUpdater", code: 1,
                userInfo: [NSLocalizedDescriptionKey: "## Recently Done section not found in Tasks MOC"]
            )
        }

        guard content.contains(entry) else {
            throw NSError(
                domain: "MOCUpdater", code: 2,
                userInfo: [NSLocalizedDescriptionKey: "Entry insertion failed unexpectedly for slug: \(slug)"]
            )
        }
        try content.write(to: mocURL, atomically: true, encoding: .utf8)
    }
}

// MARK: - Daemon

class Daemon {
    let store = EKEventStore()
    var debounceWork: DispatchWorkItem?

    func start() {
        log("starting")

        store.requestFullAccessToReminders { [weak self] granted, error in
            guard let self = self else { return }

            if let error = error {
                log("access error: \(error.localizedDescription)")
                exit(1)
            }
            guard granted else {
                log("Reminders access denied — grant in System Settings > Privacy & Security > Reminders")
                exit(1)
            }

            log("Reminders access granted, running initial sync")
            self.syncCompleted()

            NotificationCenter.default.addObserver(
                forName: .EKEventStoreChanged,
                object: self.store,
                queue: .main
            ) { [weak self] _ in
                guard let self = self else { return }
                self.debounceWork?.cancel()
                let work = DispatchWorkItem { [weak self] in
                    self?.syncCompleted()
                }
                self.debounceWork = work
                DispatchQueue.global(qos: .utility).asyncAfter(
                    deadline: .now() + debounceSeconds,
                    execute: work
                )
                log("EKEventStoreChanged — sync scheduled (debounce \(Int(debounceSeconds))s)")
            }
        }
    }

    func syncCompleted() {
        log("sync: start")

        // Glob Tasks/Active/*.md
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: tasksActivePath,
            includingPropertiesForKeys: nil
        ).filter({ $0.pathExtension == "md" }) else {
            log("sync: Tasks/Active/ not found")
            return
        }

        let taskFiles = files.compactMap { TaskFile(url: $0) }
        let tracked   = taskFiles.filter { $0.reminderID != nil }

        guard !tracked.isEmpty else {
            log("sync: no tracked reminders")
            return
        }

        let predicate = store.predicateForReminders(in: nil)
        let sema = DispatchSemaphore(value: 0)

        store.fetchReminders(matching: predicate) { reminders in
            defer { sema.signal() }

            guard let reminders = reminders else {
                log("sync: fetchReminders returned nil")
                return
            }

            // Build lookup: calendarItemIdentifier → EKReminder (completed only)
            let completedByID = Dictionary(
                reminders
                    .filter { $0.isCompleted }
                    .map { ($0.calendarItemIdentifier, $0) },
                uniquingKeysWith: { first, _ in first }
            )

            let dateFmt = DateFormatter()
            dateFmt.dateFormat = "yyyy-MM-dd"
            dateFmt.locale = Locale(identifier: "en_US_POSIX")

            for task in tracked {
                guard let rawID = task.reminderID else { continue }

                // Frontmatter stores "x-apple-reminder://UUID"; EventKit uses bare UUID
                let identifier = rawID.hasPrefix("x-apple-reminder://")
                    ? String(rawID.dropFirst("x-apple-reminder://".count))
                    : rawID

                guard let reminder = completedByID[identifier] else { continue }

                let completedDate = reminder.completionDate.map { dateFmt.string(from: $0) }
                                    ?? dateFmt.string(from: Date())

                log("completing: \(task.slug) (date: \(completedDate))")

                do {
                    try task.markDone(completionDate: completedDate, doneDir: tasksDonePath)
                    log("moved: \(task.slug) → Tasks/Done/")
                } catch {
                    log("ERROR: markDone failed for \(task.slug): \(error)")
                    continue  // don't update MOC if file wasn't moved
                }

                do {
                    try MOCUpdater.update(
                        mocURL: tasksMOCPath,
                        slug: task.slug,
                        title: task.title,
                        completed: completedDate
                    )
                    log("updated: Tasks MOC")
                } catch {
                    log("ERROR: MOC update failed — manual recovery: slug=\(task.slug) title='\(task.title)' completed=\(completedDate): \(error)")
                }
            }
        }

        sema.wait()
        log("sync: done")
    }
}

// MARK: - Entry Point

let daemon = Daemon()
daemon.start()
RunLoop.main.run()
