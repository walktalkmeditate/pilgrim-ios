import SwiftUI
import WidgetKit

/// Tonight's moon on the Lock Screen, with the walker's hat below it. It needs nothing from the app but the half of the world, so
/// it is there with Ink off, too.
struct PilgrimMoonWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PilgrimMoonWidget", provider: PilgrimMoonProvider()) { entry in
            PilgrimMoonView(phase: LunarPhase.current(date: entry.date), isSouthern: entry.isSouthern)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Tonight's moon")
        .description("The moon as it is tonight, over the walker.")
        .supportedFamilies([.accessoryCircular])
    }
}

struct PilgrimMoonEntry: TimelineEntry {
    let date: Date
    let isSouthern: Bool
}

struct PilgrimMoonProvider: TimelineProvider {
    private func entry(_ date: Date) -> PilgrimMoonEntry { PilgrimMoonEntry(date: date, isSouthern: InkHomeShelf.standard.note.isSouthern) }

    func placeholder(in context: Context) -> PilgrimMoonEntry { entry(Date()) }
    func getSnapshot(in context: Context, completion: @escaping (PilgrimMoonEntry) -> Void) { completion(entry(Date())) }

    /// Twice a day is as fast as anybody sees it change.
    func getTimeline(in context: Context, completion: @escaping (Timeline<PilgrimMoonEntry>) -> Void) {
        let now = Date(), isLocked = InkHomeShelf.standard.isLocked
        completion(Timeline(
            entries: (0..<14).map { entry(now.addingTimeInterval(Double($0) * 43_200)) },
            policy: isLocked ? .after(now.addingTimeInterval(InkHomeShelf.patience)) : .atEnd))
    }
}

struct PilgrimMoonView: View {
    let phase: LunarPhase
    let isSouthern: Bool

    var body: some View {
        GeometryReader { room in
            let wide = min(room.size.width, room.size.height), moon = wide * 0.74
            ZStack {
                AccessoryWidgetBackground()
                ZStack {
                    // The part that lies in shadow, as one can just see it.
                    Circle().fill(.white.opacity(0.18)).frame(width: moon, height: moon)
                    InkLitMoon(lit: phase.illumination, isRightSide: phase.isWaxing != isSouthern).fill(.white).frame(width: moon * 1.05, height: moon * 1.05)
                    // A little air around the hat, or it would melt into a full moon.
                    InkHat().fill(.black).frame(width: wide * 0.62, height: wide * 0.36).offset(y: wide * 0.32).blendMode(.destinationOut)
                    InkHat().fill(.white).frame(width: wide * 0.46, height: wide * 0.24).offset(y: wide * 0.345)
                }
                .compositingGroup()
                .offset(y: -wide * 0.035)
            }
            .frame(width: wide, height: wide)
            .clipShape(Circle())
            .position(x: room.size.width / 2, y: room.size.height / 2)
        }
        .widgetURL(InkHomeLink.path)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tonight's moon")
        .accessibilityValue(phase.name)
    }
}
