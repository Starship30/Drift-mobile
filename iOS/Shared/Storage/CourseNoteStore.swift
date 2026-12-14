import Foundation

public enum NoteScope: String, Codable, Hashable, CaseIterable {
    case session // Bound to a specific date + section + title
    case course  // Bound to the whole course title across all dates

    public var label: String {
        switch self {
        case .session: return "本节课笔记"
        case .course: return "整门课笔记"
        }
    }
}

public struct ResolvedCourseNote: Hashable {
    public let text: String
    public let scope: NoteScope
}

public struct CourseNotesSnapshot: Codable, Equatable {
    public var sessionNotes: [String: String]
    public var courseNotes: [String: String]

    public init(sessionNotes: [String: String] = [:], courseNotes: [String: String] = [:]) {
        self.sessionNotes = sessionNotes
        self.courseNotes = courseNotes
    }

    public func resolve(for event: CourseEvent) -> ResolvedCourseNote? {
        let sKey = CourseNoteStore.sessionKey(for: event)
        if let text = sessionNotes[sKey]?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
            return ResolvedCourseNote(text: text, scope: .session)
        }
        if let text = courseNotes[event.title]?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
            return ResolvedCourseNote(text: text, scope: .course)
        }
        return nil
    }

    public var totalCount: Int {
        sessionNotes.count + courseNotes.count
    }

    public func sessionNote(for event: CourseEvent) -> String {
        sessionNotes[CourseNoteStore.sessionKey(for: event)] ?? ""
    }

    public func courseNote(for event: CourseEvent) -> String {
        courseNotes[event.title] ?? ""
    }
}

/// Independent storage for user course notes (`course_notes.json`).
/// Completely isolated from `hsnu_schedule_cache.json` so school sync never overwrites notes.
public final class CourseNoteStore {
    public static let shared = CourseNoteStore()

    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private var notesFileURL: URL {
        SharedDataStore.shared.containerURL.appendingPathComponent(AppConstants.StorageFile.courseNotes)
    }

    public init() {}

    public func loadAll() -> CourseNotesSnapshot {
        guard let data = try? Data(contentsOf: notesFileURL),
              let snapshot = try? decoder.decode(CourseNotesSnapshot.self, from: data) else {
            return CourseNotesSnapshot()
        }
        return snapshot
    }

    @discardableResult
    public func saveNote(for event: CourseEvent, scope: NoteScope, text: String) -> CourseNotesSnapshot {
        var current = loadAll()
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch scope {
        case .session:
            let key = Self.sessionKey(for: event)
            if trimmed.isEmpty {
                current.sessionNotes.removeValue(forKey: key)
            } else {
                current.sessionNotes[key] = trimmed
            }
        case .course:
            let key = event.title
            if trimmed.isEmpty {
                current.courseNotes.removeValue(forKey: key)
            } else {
                current.courseNotes[key] = trimmed
            }
        }
        persist(current)
        return current
    }

    @discardableResult
    public func saveNoteByKey(scope: NoteScope, key: String, text: String) -> CourseNotesSnapshot {
        var current = loadAll()
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch scope {
        case .session:
            if trimmed.isEmpty {
                current.sessionNotes.removeValue(forKey: key)
            } else {
                current.sessionNotes[key] = trimmed
            }
        case .course:
            if trimmed.isEmpty {
                current.courseNotes.removeValue(forKey: key)
            } else {
                current.courseNotes[key] = trimmed
            }
        }
        persist(current)
        return current
    }

    @discardableResult
    public func deleteNote(for event: CourseEvent, scope: NoteScope) -> CourseNotesSnapshot {
        saveNote(for: event, scope: scope, text: "")
    }

    private func persist(_ snapshot: CourseNotesSnapshot) {
        guard let data = try? encoder.encode(snapshot) else { return }
        try? data.write(to: notesFileURL, options: .atomic)
    }

    public static func sessionKey(for event: CourseEvent) -> String {
        let dateStr = isoDateFormatter.string(from: event.start)
        return "\(dateStr)|\(event.startSection)|\(event.endSection)|\(event.title)"
    }

    private static let isoDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()
}
