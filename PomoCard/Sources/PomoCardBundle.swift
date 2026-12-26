import SwiftUI
import WidgetKit

// "PomoCard": the little program iOS runs to DRAW the Lock Screen card (iPhone and iPad). It only draws what the
// app hands it (Shared/PomoCardAttributes.swift) — it reads and writes nothing itself.
@main
struct PomoCardBundle: WidgetBundle {
    var body: some Widget {
        PomoCardLive()
    }
}
