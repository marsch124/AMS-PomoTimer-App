// The Lock Screen card, as iOS knows it. This file is part of BOTH the app and the card's own little program
// ("PomoCard", which draws the card on the Lock Screen and in the Dynamic Island) — they must agree on it.
// iPhone and iPad only: on the Mac this file is empty.
#if os(iOS)
import ActivityKit
import Foundation
import SwiftUI

struct PomoCardAttributes: ActivityAttributes {
    /// One phase with the moments it starts and ends at (while nothing is paused).
    struct Leg: Codable, Hashable {
        var title: String
        /// A phase kind's raw value ("focus", "pause" …).
        var kind: String
        var start: Date
        var end: Date
    }

    /// What the card shows. The app hands over the phase on now AND the ones after it, so the card can move on
    /// to the next phase by itself when the app is asleep at that moment.
    struct ContentState: Codable, Hashable {
        /// "running", "paused", "waiting" or "finished".
        var state: String
        /// The phase on now, then the ones still to come (running), or only the phase on now.
        var legs: [Leg]
        /// Paused: the seconds left in the phase on now.
        var pausedLeft: Double?
        /// Waiting for a tap: the phase that starts with the tap.
        var nextTitle: String?

        /// The phase that is on at this moment, and the one after it.
        func now(_ date: Date = Date()) -> (leg: Leg?, next: Leg?, over: Bool) {
            guard let i = legs.firstIndex(where: { date < $0.end }) else { return (legs.last, nil, true) }
            return (legs[i], legs.indices.contains(i + 1) ? legs[i + 1] : nil, false)
        }
    }

    /// The session's name ("Classic Pomodoro").
    var name: String
}

/// The phase colours on the card (dark, as the Lock Screen is): the same as the app's night colours.
enum PomoCardColour {
    static func of(_ kind: String) -> Color {
        let hex: UInt32
        switch kind {
        case "startup": hex = 0xF0A429
        case "prep": hex = 0xDB55BA
        case "pause": hex = 0x2FB868
        case "longbreak": hex = 0xA995F5
        case "cooldown": hex = 0x818CF8
        default: hex = 0x5B8DEF
        }
        return Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
    static func symbol(_ kind: String) -> String {
        switch kind {
        case "startup": "sunrise.fill"
        case "prep": "list.clipboard.fill"
        case "pause": "cup.and.saucer.fill"
        case "longbreak": "figure.walk"
        case "cooldown": "moon.fill"
        default: "timer"
        }
    }
}

/// A tap on the card opens the app on the timer.
enum PomoCardLink {
    static let timer = URL(string: "amspomotimer://timer")!
}
#endif
