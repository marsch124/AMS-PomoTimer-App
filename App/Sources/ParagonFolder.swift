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

    private func folder() -> URL? {
        isTestRun ? nil : FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: ParagonFolder.group)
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
        guard write(lines) else { return false }
        defaults.removeObject(forKey: ParagonFolder.waiting)
        return true
    }

    private func write(_ lines: [WorkLine]) -> Bool {
        guard let place = folder()?.appendingPathComponent(WorkReport.folder, isDirectory: true) else { return false }
        let file = place.appendingPathComponent(WorkReport.file)
        let existing = try? Data(contentsOf: file)
        // There, and not to be read just now: never written over.
        if existing == nil, FileManager.default.fileExists(atPath: file.path) { return false }
        guard let data = WorkReport.adding(lines, to: existing, now: Date()) else { return true }
        return ParagonFolder.put(data, file)
    }

    /// Says what this version can do; written only when it changed.
    func sayAbilities() {
        guard let place = folder()?.appendingPathComponent(AppAbilities.folder, isDirectory: true),
              let build = Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") else { return }
        let file = place.appendingPathComponent(AppAbilities.file)
        guard let data = AppAbilities.data(build: build, existing: try? Data(contentsOf: file)) else { return }
        _ = ParagonFolder.put(data, file)
    }

    private static func put(_ data: Data, _ file: URL) -> Bool {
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
