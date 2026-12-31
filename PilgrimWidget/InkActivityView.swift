import SwiftUI
import WidgetKit

/// What stands on the scroll: the time, the distance, and what else counts just now.
struct InkActivityWords {
    enum Doing: String {
        case walking = "The walker is on the trail", sitting = "The walker sits by the water", speaking = "The walker listens", home = "The walker is home"
    }

    let doing: Doing
    let distance: String
    /// "~0.5 mi to go", or "close".
    let goal: String?
    /// Since when somebody sits or speaks.
    let since: Date?
    private let start: Date?
    private let seconds: TimeInterval

    init(_ state: WalkActivityAttributes.ContentState, isImperial: Bool) {
        typealias Tile = PilgrimWidgetLiveActivity
        doing = state.tile?.figure == .greeting ? .home : state.isMeditating ? .sitting : state.isRecordingVoice ? .speaking : .walking
        since = state.meditationTimerStart ?? state.talkTimerStart
        (start, seconds) = (state.walkTimerStart, state.activeDurationSeconds)
        distance = Tile.formatDistance(state.distanceMeters, imperial: isImperial)
        goal = if let honor = state.honor {
            honor.isArrived ? honor.arrivedLine : honor.isOnWay ? Tile.honorDistanceText(bucket: honor.distanceRemainingBucketMeters, imperial: isImperial) : "off the way"
        } else if let seek = state.seek {
            seek.isComplete ? "seeking complete" : Tile.seekDistanceText(bucket: seek.distanceBucketMeters, imperial: isImperial)
        } else {
            nil
        }
    }

    var time: Text {
        guard let start else { return Text(PilgrimWidgetLiveActivity.formatDuration(seconds)) }
        return Text(timerInterval: start...Date.distantFuture, countsDown: false)
    }

    /// A clock that runs takes all the room there is, so it comes last.
    @ViewBuilder
    var line: some View {
        HStack(spacing: 0) {
            Text(distance)
            if let since {
                Text(doing == .sitting ? "  ·  sitting " : "  ·  speaking ")
                Text(timerInterval: since...Date.distantFuture, countsDown: false)
            } else if let goal {
                Text("  ·  " + goal)
            }
        }
        .lineLimit(1)
    }
}

/// The scroll on the Lock Screen, and smaller on the watch.
struct InkActivityView: View {
    let tile: InkTile
    let walk: Int
    let words: InkActivityWords

    @Environment(\.activityFamily) private var family
    @Environment(\.colorScheme) private var scheme

    private var isSmall: Bool { family == .small }
    private var isDark: Bool { InkTileView.isDark(tile, of: walk, isPhoneDark: scheme == .dark) }

    var body: some View {
        InkTileView(tile, of: walk)
            .overlay(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: isSmall ? 0 : 1) {
                    words.time.font(.system(size: isSmall ? 17 : 21).monospacedDigit())
                    words.line.font(.system(size: isSmall ? 11 : 13).monospacedDigit())
                }
                .foregroundStyle(isDark ? Color(red: 0.96, green: 0.945, blue: 0.886) : Color(red: 0.106, green: 0.165, blue: 0.22))
                .shadow(color: isDark ? .black.opacity(0.35) : Color(red: 0.95, green: 0.945, blue: 0.91).opacity(0.7), radius: 4)
                .padding(.leading, isSmall ? 8 : 16)
                .padding(.top, isSmall ? 5 : 10)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel { written in
                Text(words.doing.rawValue)
                written
            }
    }
}

/// The red hat, alone, over a white robe for somebody who sits, or with a red light for somebody who speaks.
struct InkActivityHat: View {
    let doing: InkActivityWords.Doing

    var body: some View {
        ZStack(alignment: .top) {
            if doing == .sitting {
                Path { path in
                    path.move(to: CGPoint(x: 8, y: 9))
                    path.addLine(to: CGPoint(x: 16, y: 9))
                    path.addLine(to: CGPoint(x: 21, y: 21))
                    path.addLine(to: CGPoint(x: 3, y: 21))
                }
                .fill(Color(red: 0.95, green: 0.945, blue: 0.91))
            }
            InkHat().fill(Color(red: 0.85, green: 0.25, blue: 0.18)).frame(width: 24, height: 12)
        }
        .frame(width: 24, height: doing == .sitting ? 21 : 12, alignment: .top)
        .overlay(alignment: .topTrailing) {
            if doing == .speaking { Circle().fill(Color(red: 1, green: 0.36, blue: 0.27)).frame(width: 5, height: 5).offset(x: 4, y: -2) }
        }
        .accessibilityLabel(doing.rawValue)
    }
}

extension InkActivityWords {
    /// The hat where the island is small, and the scene by night where it is held open.
    func island(_ tile: InkTile, of walk: Int) -> DynamicIsland {
        DynamicIsland {
            DynamicIslandExpandedRegion(.leading) { time.font(.system(size: 17).monospacedDigit()).padding(.leading, 6) }
            DynamicIslandExpandedRegion(.trailing) { Text(distance).font(.system(size: 15).monospacedDigit()).padding(.trailing, 6) }
            DynamicIslandExpandedRegion(.bottom) {
                // As wide as the island, and what is too high of it is sky.
                Color.clear
                    .frame(height: 104)
                    .overlay(alignment: .bottom) { InkTileView(tile, of: walk, isNight: true).fixedSize(horizontal: false, vertical: true) }
                    .clipped()
                    .mask(LinearGradient(
                        stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.3), .init(color: .black, location: 0.82), .init(color: .clear, location: 1)],
                        startPoint: .top, endPoint: .bottom))
                    .overlay(alignment: .top) { if let goal { Text(goal).font(.system(size: 13)).foregroundStyle(.white.opacity(0.8)) } }
                    .padding(.horizontal, -12)
                    .padding(.bottom, -14)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(goal.map { "\(doing.rawValue), \($0)" } ?? doing.rawValue)
            }
        } compactLeading: {
            InkActivityHat(doing: doing)
        } compactTrailing: {
            Group {
                if let since {
                    Text(timerInterval: since...Date.distantFuture, countsDown: false).multilineTextAlignment(.trailing).frame(width: 48)
                } else {
                    Text(distance)
                }
            }
            .font(.caption2.monospacedDigit())
        } minimal: {
            InkActivityHat(doing: doing)
        }
    }
}

/// On the watch the tile as it was before Ink has the two parts that the small Dynamic Island has, as when nothing was made for the watch.
struct WalkActivityFamilies<Large: View, Small: View>: View {
    @ViewBuilder let large: Large
    @ViewBuilder let small: Small

    @Environment(\.activityFamily) private var family

    var body: some View { if family == .small { small.padding(.horizontal) } else { large } }
}
