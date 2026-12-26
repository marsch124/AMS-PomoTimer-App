import Foundation

// The pure rules behind "nothing is ever lost and a removal never comes back". No disk here: the Store calls
// these and they are tested. Removed records keep their tombstone for good: an old device can never bring one back.

public extension PomoData {
    /// How many of every kind, for proving a copy or a file.
    struct Counts: Equatable, Sendable {
        public var templates = 0, sessions = 0, prefs = 0, unreadable = 0
    }
    var counts: Counts {
        Counts(templates: templates.count, sessions: sessions.count, prefs: prefs.count,
               unreadable: unreadableTemplates.count + unreadableSessions.count + unreadablePrefs.count)
    }
    /// Nothing a person made: no session, no setting, and only built-in templates nobody has touched (removed
    /// records count as made: they are what carries a removal to the other devices).
    /// A file that holds nothing is never written: it could only ever replace something.
    var holdsNothing: Bool {
        sessions.isEmpty && prefs.isEmpty && templates.allSatisfy(\.isUntouched)
            && unreadableTemplates.isEmpty && unreadableSessions.isEmpty && unreadablePrefs.isEmpty
    }
    var isEmpty: Bool { holdsNothing }
}

public enum DataGuard {
    public struct Restored: Equatable {
        public var data: PomoData
        /// Records that exist now but not in the copy: they are removed (with a tombstone), visibly.
        public var removed: Int
        public var broughtBack: Int
    }

    /// Everything as it was in a safety copy, in a form that HOLDS on every device: each restored record is stamped
    /// "now", so it wins over the newer (unwanted) versions the other devices still have; what exists now but not in
    /// the copy is removed with a tombstone, never silently. (A built-in template nobody touched stays as it is.)
    public static func restored(copy: PomoData, current: PomoData, now: Date = .stamp) -> Restored {
        var out = copy
        var removed = 0, back = 0
        func go<T: Record>(_ path: WritableKeyPath<PomoData, [T]>, untouched: (T) -> Bool = { _ in false }) {
            var list = copy[keyPath: path]
            let inCopy = Set(list.map(\.id))
            for i in list.indices where !untouched(list[i]) { list[i].meta.modifiedAt = now; if !list[i].isRemoved { back += 1 } }
            for var r in current[keyPath: path] where !inCopy.contains(r.id) {
                if untouched(r) { list.append(r); continue }
                if !r.isRemoved { removed += 1; r.meta.deletedAt = now }
                r.meta.modifiedAt = now
                list.append(r)
            }
            out[keyPath: path] = list
        }
        go(\.templates, untouched: { $0.isUntouched }); go(\.sessions); go(\.prefs)
        let both = PomoData.merged(current, copy)
        out.unreadableTemplates = both.unreadableTemplates; out.unreadableSessions = both.unreadableSessions
        out.unreadablePrefs = both.unreadablePrefs
        out.format = max(copy.format, current.format)
        return Restored(data: out, removed: removed, broughtBack: back)
    }

    /// The proof before a file is written: the bytes decode again and hold the same number of every kind of record
    /// as what is in memory. Nothing that fails this is written.
    public static func bytesHold(_ bytes: Data, _ data: PomoData) -> Bool {
        guard let back = try? JSONDecoder.app.decode(PomoData.self, from: bytes) else { return false }
        return back.counts == data.counts
    }
}
