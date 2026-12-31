import Foundation

// Start links (0.3): what a link asks for, read in one place so a test can check it. The app never drops one
// without a word: it starts, waits for the open page to close, or says why nothing started.
//
//   amspomotimer://start?template=<name>&task=<words>&taskID=<mark>&project=<id>&title=<project's name>
//   amspomotimer://quick?min=25   (takes the same task, taskID, project and title)
//   amspomotimer://last · amspomotimer://timer
//
// The names are agreed between the apps (the plan "from idea to project", section 7).

/// The task a session is for, when another app (PARAGON) started it. Lives in the run and in the line written for
/// PARAGON, never in the synced file: there the task's words are the session's `intention`, as always.
public struct Job: Codable, Equatable, Sendable {
    /// PARAGON's own mark of the project, `p-` and twelve hex digits.
    public var project: String?
    public var projectTitle: String?
    public var task: String?
    /// The task's own mark in PARAGON (`t` and 4–12 hex digits), so a task renamed meanwhile is still found.
    public var taskID: String?

    public init(project: String? = nil, projectTitle: String? = nil, task: String? = nil, taskID: String? = nil) {
        self.project = project; self.projectTitle = projectTitle; self.task = task; self.taskID = taskID
    }
    public var isEmpty: Bool { project == nil && task == nil && taskID == nil }
    /// What the timer names: the task, else the project.
    public var words: String { task ?? projectTitle ?? "" }
}

public struct StartLink: Equatable, Sendable {
    public enum What: Equatable, Sendable {
        /// A template by its name; nil = the one used last.
        case template(String?)
        case quick(minutes: Int)
        /// Only shows the timer.
        case show
        /// A word this version does not know.
        case unknown(String)
    }
    public var what: What
    public var job: Job?

    public init(what: What, job: Job? = nil) { self.what = what; self.job = job }

    /// nil when the address is not one of this app's.
    public init?(_ url: URL) {
        guard url.scheme?.lowercased() == "amspomotimer" else { return nil }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String, _ most: Int = 300) -> String? {
            guard let raw = items.first(where: { $0.name.lowercased() == name.lowercased() })?.value else { return nil }
            let line = raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            return line.isEmpty ? nil : String(line.prefix(most))
        }
        func mark(_ name: String, _ pattern: String) -> String? {
            guard let v = value(name)?.lowercased(), v.range(of: "^\(pattern)$", options: .regularExpression) != nil else { return nil }
            return v
        }
        let found = Job(project: mark("project", "p-[0-9a-f]{12}"), projectTitle: value("title"), task: value("task"),
                        taskID: mark("taskID", "t[0-9a-f]{4,12}"))
        job = found.isEmpty ? nil : found
        let word = url.host?.lowercased() ?? ""
        switch word {
        case "start": what = .template(value("template"))
        case "last": what = .template(nil)
        case "quick":
            if let said = value("min", 20), Int(said) == nil { what = .unknown("min=" + said); job = nil }
            else { what = .quick(minutes: min(max(value("min").flatMap { Int($0) } ?? 25, 1), 360)) }
        case "timer": what = .show; job = nil
        case "" where items.isEmpty && url.path.count <= 1: what = .show; job = nil
        default: what = .unknown(String((word.isEmpty ? url.path : word).prefix(40))); job = nil
        }
    }

    /// What to start, or why nothing can.
    public enum Answer: Equatable, Sendable {
        case start(Template)
        case quick(minutes: Int)
        case show
        case no(String)
    }

    /// `last`: the template used last. A session for a task needs a template with a Pomodoro in it: only that time
    /// counts. With no template left a link that names none starts one Pomodoro of 25 minutes.
    public func answer(templates: [Template], last: String?) -> Answer {
        switch what {
        case .show: return .show
        case .unknown(let word): return .no("The start link says “\(word)”, and this version of PomoTimer does not know that. Nothing was started.")
        case .quick(let m): return .quick(minutes: m)
        case .template(let name?):
            let wanted = name.lowercased()
            guard let t = templates.first(where: { $0.name.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased() == wanted }) else {
                return .no("The start link asks for the template “\(name)”, and there is none with that name.")
            }
            guard t.totalSeconds > 0 else { return .no("The template “\(t.name)” has no phases yet.") }
            if let job, t.pomodoros == 0 {
                return .no("Nothing was started\(job.words.isEmpty ? "" : " for “\(job.words)”"): the template “\(t.name)” has no Pomodoro in it, so no time would count.")
            }
            return .start(t)
        case .template(nil):
            let fit = templates.filter { $0.totalSeconds > 0 && (job == nil || $0.pomodoros > 0) }
            if let t = fit.first(where: { $0.id == last }) ?? fit.first { return .start(t) }
            return .quick(minutes: 25)
        }
    }

    /// Why a link starts nothing while a session is on.
    public static func busy(_ run: Run) -> String {
        let how: String
        switch run.state {
        case .running: how = "is still running"
        case .paused: how = "is paused"
        case .waiting: how = "waits for your tap"
        case .finished: how = "could not be kept yet"
        }
        return "Nothing new was started: “\(run.name)” \(how). Stop it first, then start again."
    }
}
