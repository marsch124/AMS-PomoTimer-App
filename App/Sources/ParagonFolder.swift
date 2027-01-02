import Foundation
import PomoCore

/// PARAGON's shared folder on this device (its app group). This app writes two files of its own there and touches
/// nothing else: `abilities/pomotimer.json` (what a start link may carry) and `worked/pomotimer.jsonl` (the time of
/// kept sessions that were started for a PARAGON task). PARAGON reads both when it opens.
///
/// A line that cannot be written waits in this device's settings and is tried again each time the app opens.
/// Test and picture runs never come near the folder.
@MainActor
struct ParagonFolder {
    let defaults: UserDefaults
    let isTestRun: Bool
    private static let waiting = "workWaiting"
    #if os(macOS)
    private static let group = "D24ENP83QQ.group.com.schabbauer.amspara"
    #else
    private static let group = "group.com.schabbauer.amspara"
    #endif

    /// One writer at a time: the look at opening runs away from the main thread.
    nonisolated private static let writing = NSLock()

    /// At opening: what waits is handed over away from the main thread, so the window never waits for the folder.
    /// Afterwards only the lines that were written stop waiting.
    func handWaiting(_ line: WorkLine? = nil) {
        if let line, !isTestRun {
            var lines = defaults.data(forKey: ParagonFolder.waiting).flatMap { try? JSONDecoder().decode([WorkLine].self, from: $0) } ?? []
            lines.append(line)
            defaults.set(try? JSONEncoder().encode(Array(lines.suffix(500))), forKey: ParagonFolder.waiting)
        }
        guard !isTestRun, let raw = defaults.data(forKey: ParagonFolder.waiting),
              let lines = try? JSONDecoder().decode([WorkLine].self, from: raw), !lines.isEmpty else { return }
        let group = ParagonFolder.group
        Task {
            guard await Task.detached(priority: .utility, operation: { ParagonFolder.write(lines, group) }).value else { return }
            let done = Set(lines.map(\.key))
            let now = defaults.data(forKey: ParagonFolder.waiting).flatMap { try? JSONDecoder().decode([WorkLine].self, from: $0) } ?? []
            let left = now.filter { !done.contains($0.key) }
            if left.isEmpty { defaults.removeObject(forKey: ParagonFolder.waiting) } else { defaults.set(try? JSONEncoder().encode(left), forKey: ParagonFolder.waiting) }
        }
    }

    /// Takes a new line (if there is one) and writes everything that waits. False when something still waits.
    @discardableResult
    func hand(_ line: WorkLine? = nil) -> Bool {
        if isTestRun { return true }
        var lines = defaults.data(forKey: ParagonFolder.waiting).flatMap { try? JSONDecoder().decode([WorkLine].self, from: $0) } ?? []
        if let line {
            lines.append(line)
            // Kept first, so nothing is lost should the app stop here.
            defaults.set(try? JSONEncoder().encode(Array(lines.suffix(500))), forKey: ParagonFolder.waiting)
        }
        guard !lines.isEmpty else { return true }
        guard ParagonFolder.write(lines, ParagonFolder.group) else { return false }
        defaults.removeObject(forKey: ParagonFolder.waiting)
        return true
    }

    nonisolated private static func write(_ lines: [WorkLine], _ group: String) -> Bool {
        writing.lock(); defer { writing.unlock() }
        guard let place = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?.appendingPathComponent(WorkReport.folder, isDirectory: true) else { return false }
        let file = place.appendingPathComponent(WorkReport.file)
        let existing = try? Data(contentsOf: file)
        // There, and not to be read just now: never written over.
        if existing == nil, FileManager.default.fileExists(atPath: file.path) { return false }
        guard let data = WorkReport.adding(lines, to: existing, now: Date()) else { return true }
        return ParagonFolder.put(data, file)
    }

    /// Says what this version can do; written only when it changed.
    func sayAbilities() {
        guard !isTestRun, let build = Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") else { return }
        let group = ParagonFolder.group
        // Away from the main thread: the system can keep this folder waiting, and the window must not wait with it.
        Task.detached(priority: .utility) {
            guard let place = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
                .appendingPathComponent(AppAbilities.folder, isDirectory: true) else { return }
            let file = place.appendingPathComponent(AppAbilities.file)
            guard let data = AppAbilities.data(build: build, existing: try? Data(contentsOf: file)) else { return }
            _ = ParagonFolder.put(data, file)
        }
    }

    nonisolated private static func put(_ data: Data, _ file: URL) -> Bool {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            #if os(iOS)
            try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            #else
            try data.write(to: file, options: .atomic)
            #endif
            return true
        } catch { return false }
    }
}
