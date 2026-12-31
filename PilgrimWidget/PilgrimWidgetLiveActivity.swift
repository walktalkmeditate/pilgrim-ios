import ActivityKit
import WidgetKit
import SwiftUI

// Typography note (accepted-with-reason — AF74):
//
// The app's brand fonts are Cormorant Garamond (serif display/body) and
// Lato (timer/stat/caption), registered in the main app via UIAppFonts.
// The PilgrimWidget extension does NOT bundle these font files and adding
// them would require hand-editing the .pbxproj to give the extension its
// own copy of the resources plus a UIAppFonts entry — project-file surgery
// with real risk of breaking the build, on a memory-constrained extension.
//
// Committed fallback (per the v1.7.0 plan): approximate the brand roles
// with system fonts — `.system(design: .serif)` for Cormorant Garamond
// roles (the mantra / intention text) and plain `.system` for Lato roles
// (timers, distance/duration numbers and their labels). This keeps the
// widget legible and close to brand while avoiding the embedding risk.
struct PilgrimWidgetLiveActivity: Widget {

    // Lock-screen Live Activity is composited on the system's own
    // (typically dark) chrome, so these are fixed brand values rather than
    // adaptive — parchment-dark surface, ink-dark text, fog-light label.
    private static let parchment = Color(red: 0.110, green: 0.098, blue: 0.078)
    private static let ink = Color(red: 0.941, green: 0.922, blue: 0.882)
    private static let fog = Color(red: 0.420, green: 0.388, blue: 0.349)
    private static let moss = Color(red: 0.584, green: 0.659, blue: 0.533)
    private static let rust = Color(red: 0.769, green: 0.494, blue: 0.388)
    private static let stone = Color(red: 0.722, green: 0.592, blue: 0.431)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WalkActivityAttributes.self) { context in
            if let tile = context.state.tile, let walk = context.attributes.scroll {
                InkActivityView(tile: tile, walk: walk, words: InkActivityWords(context.state, isImperial: context.attributes.isImperial))
                    .widgetURL(context.state.finished.map(InkHomeLink.walk))
            } else {
                WalkActivityFamilies {
                    lockScreenView(context: context)
                } small: {
                    HStack {
                        compactLeadingView(context.state)
                        Spacer()
                        compactTrailingView(context.state, imperial: context.attributes.isImperial)
                    }
                }
            }
        } dynamicIsland: { context in
            if let tile = context.state.tile, let walk = context.attributes.scroll {
                return InkActivityWords(context.state, isImperial: context.attributes.isImperial).island(tile, of: walk)
            }
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(Self.formatDistance(context.state.distanceMeters, imperial: context.attributes.isImperial),
                          systemImage: "figure.walk")
                        .font(.caption)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if let start = context.state.walkTimerStart {
                        Text(timerInterval: start...Date.distantFuture, countsDown: false)
                            .font(.caption.monospacedDigit())
                            .multilineTextAlignment(.trailing)
                    } else {
                        Text(Self.formatDuration(context.state.activeDurationSeconds))
                            .font(.caption.monospacedDigit())
                    }
                }
                DynamicIslandExpandedRegion(.center) {
                    if let intention = context.attributes.intention {
                        Text(intention)
                            .font(.system(.caption2, design: .serif))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    expandedBottomBar(context.state)
                }
            } compactLeading: {
                compactLeadingView(context.state)
            } compactTrailing: {
                compactTrailingView(context.state, imperial: context.attributes.isImperial)
            } minimal: {
                Image(systemName: "figure.walk")
            }
        }
        // For Apple Watch and CarPlay.
        .supplementalActivityFamilies([.small])
    }

    // MARK: - Compact Dynamic Island

    @ViewBuilder
    private func compactLeadingView(_ state: WalkActivityAttributes.ContentState) -> some View {
        if state.isMeditating {
            Image(systemName: "circle.circle")
                .foregroundColor(Self.moss)
        } else if state.isRecordingVoice {
            Image(systemName: "mic.fill")
                .foregroundColor(Self.rust)
        } else {
            Image(systemName: "figure.walk")
                .foregroundColor(Self.stone)
        }
    }

    @ViewBuilder
    private func compactTrailingView(_ state: WalkActivityAttributes.ContentState, imperial: Bool) -> some View {
        if let start = state.meditationTimerStart {
            Text(timerInterval: start...Date.distantFuture, countsDown: false)
                .font(.caption2.monospacedDigit())
                .multilineTextAlignment(.trailing)
                .frame(width: 48)
        } else if let start = state.talkTimerStart {
            Text(timerInterval: start...Date.distantFuture, countsDown: false)
                .font(.caption2.monospacedDigit())
                .multilineTextAlignment(.trailing)
                .frame(width: 48)
        } else if let seek = state.seek, !seek.isComplete {
            Text(Self.seekDistanceText(bucket: seek.distanceBucketMeters, imperial: imperial))
                .font(.caption2.monospacedDigit())
                .foregroundColor(Self.stone)
        } else {
            Text(Self.formatDistance(state.distanceMeters, imperial: imperial))
                .font(.caption2.monospacedDigit())
        }
    }

    // MARK: - Expanded Dynamic Island

    @ViewBuilder
    private func expandedBottomBar(_ state: WalkActivityAttributes.ContentState) -> some View {
        HStack(spacing: 16) {
            if let start = state.meditationTimerStart {
                HStack(spacing: 4) {
                    Image(systemName: "circle.circle")
                    Text(timerInterval: start...Date.distantFuture, countsDown: false)
                        .multilineTextAlignment(.leading)
                }
                .font(.caption2.monospacedDigit())
                .foregroundColor(Self.moss)
            }
            if let start = state.talkTimerStart {
                HStack(spacing: 4) {
                    Image(systemName: "mic.fill")
                    Text(timerInterval: start...Date.distantFuture, countsDown: false)
                        .multilineTextAlignment(.leading)
                }
                .font(.caption2.monospacedDigit())
                .foregroundColor(Self.rust)
            }
        }
    }

    // MARK: - Lock Screen

    @ViewBuilder
    private func lockScreenView(context: ActivityViewContext<WalkActivityAttributes>) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    if let start = context.state.walkTimerStart {
                        Text(timerInterval: start...Date.distantFuture, countsDown: false)
                            .font(.system(.title2, design: .rounded).monospacedDigit())
                            .foregroundColor(Self.ink)
                            .multilineTextAlignment(.leading)
                    } else {
                        Text(Self.formatDuration(context.state.activeDurationSeconds))
                            .font(.system(.title2, design: .rounded).monospacedDigit())
                            .foregroundColor(Self.ink)
                    }
                    Text("Duration")
                        .font(.system(.caption2))
                        .foregroundColor(Self.fog)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text(Self.formatDistance(context.state.distanceMeters, imperial: context.attributes.isImperial))
                        .font(.system(.title2, design: .rounded).monospacedDigit())
                        .foregroundColor(Self.ink)
                    Text("Distance")
                        .font(.system(.caption2))
                        .foregroundColor(Self.fog)
                }

                if context.state.isMeditating || context.state.isRecordingVoice {
                    stateIndicator(context.state)
                }
            }

            if context.state.meditationTimerStart != nil || context.state.talkTimerStart != nil {
                activityTimerBar(context.state)
            }

            if let seek = context.state.seek {
                seekGlanceBar(seek, imperial: context.attributes.isImperial)
            }

            if let honor = context.state.honor {
                HStack(spacing: 6) {
                    Image(systemName: "signpost.right").font(.caption).foregroundColor(Self.stone)
                    Text(honor.isArrived ? honor.arrivedLine
                         : honor.isOnWay ? Self.honorDistanceText(bucket: honor.distanceRemainingBucketMeters, imperial: context.attributes.isImperial)
                         : "off the way")
                        .font(.system(.caption, design: .serif)).foregroundColor(Self.ink)
                    Spacer()
                }
            }
        }
        .padding()
        .background(Self.parchment)
    }

    // MARK: - Seek Glance

    // Static per-state rendering only: the ring glyph steps by distance
    // bucket, no timers or animation in the widget process.
    @ViewBuilder
    private func seekGlanceBar(_ seek: SeekGlanceState, imperial: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: seekRingSymbol(seek))
                .font(.caption)
                .foregroundColor(Self.stone)
            if seek.isComplete {
                Text("seeking complete")
                    .font(.system(.caption, design: .serif))
                    .foregroundColor(Self.fog)
            } else {
                Text(Self.seekDistanceText(bucket: seek.distanceBucketMeters, imperial: imperial))
                    .font(.system(.caption, design: .rounded).monospacedDigit())
                    .foregroundColor(Self.ink)
                if let hint = seek.directionHint {
                    Text(hint.rawValue)
                        .font(.system(.caption, design: .serif))
                        .foregroundColor(Self.fog)
                }
            }
            Spacer()
        }
    }

    private func seekRingSymbol(_ seek: SeekGlanceState) -> String {
        if seek.isComplete { return "circle.fill" }
        switch seek.distanceBucketMeters {
        case 1000...: return "circle.dashed"
        case 300..<1000: return "smallcircle.circle"
        case 100..<300: return "target"
        default: return "smallcircle.filled.circle"
        }
    }

    static func seekDistanceText(bucket: Int, imperial: Bool) -> String {
        if bucket >= 2000 { return imperial ? "1.2 mi +" : "2 km +" }
        if bucket < 100 { return "close" }
        if imperial {
            return String(format: "~%.1f mi", Double(bucket) / 1609.344)
        }
        if bucket >= 1000 {
            return String(format: "~%.1f km", Double(bucket) / 1000)
        }
        return "~\(bucket) m"
    }

    /// The seek row reads a bucket as a bare distance, where the two end
    /// buckets are words ("close") or already carry a suffix ("2 km +").
    /// The honor row appends "to go", which turns those into "close to go"
    /// and "2 km + to go". Only the middle buckets compose — the ends get
    /// their own phrasing.
    static func honorDistanceText(bucket: Int, imperial: Bool) -> String {
        if bucket < 100 { return "almost there" }
        if bucket >= 2000 { return imperial ? "1.2 mi+ to go" : "2 km+ to go" }
        return "\(seekDistanceText(bucket: bucket, imperial: imperial)) to go"
    }

    @ViewBuilder
    private func stateIndicator(_ state: WalkActivityAttributes.ContentState) -> some View {
        if state.isMeditating {
            Image(systemName: "circle.circle")
                .foregroundColor(Self.moss)
        } else if state.isRecordingVoice {
            Image(systemName: "mic.fill")
                .foregroundColor(Self.rust)
        }
    }

    @ViewBuilder
    private func activityTimerBar(_ state: WalkActivityAttributes.ContentState) -> some View {
        HStack(spacing: 0) {
            if let start = state.meditationTimerStart {
                HStack(spacing: 4) {
                    Image(systemName: "circle.circle")
                        .font(.caption2)
                    Text(timerInterval: start...Date.distantFuture, countsDown: false)
                        .font(.system(.caption, design: .rounded).monospacedDigit())
                        .multilineTextAlignment(.leading)
                }
                .foregroundColor(Self.moss)
            }
            if state.meditationTimerStart != nil && state.talkTimerStart != nil {
                Spacer()
            }
            if let start = state.talkTimerStart {
                HStack(spacing: 4) {
                    Image(systemName: "mic.fill")
                        .font(.caption2)
                    Text(timerInterval: start...Date.distantFuture, countsDown: false)
                        .font(.system(.caption, design: .rounded).monospacedDigit())
                        .multilineTextAlignment(.leading)
                }
                .foregroundColor(Self.rust)
            }
        }
    }

    // MARK: - Formatting

    static func formatDuration(_ seconds: TimeInterval) -> String {
        let total = Int(max(0, seconds))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%d:%02d", m, s)
    }

    static func formatDistance(_ meters: Double, imperial: Bool) -> String {
        if imperial {
            let miles = meters / 1609.344
            return String(format: "%.2f mi", miles)
        }
        let km = meters / 1000
        return String(format: "%.2f km", km)
    }
}

#Preview("Notification", as: .content, using: WalkActivityAttributes(
    walkStartDate: Date().addingTimeInterval(-3600),
    intention: "Walk slowly today",
    isImperial: false
)) {
    PilgrimWidgetLiveActivity()
} contentStates: {
    WalkActivityAttributes.ContentState(
        activeDurationSeconds: 3661,
        walkTimerStart: Date().addingTimeInterval(-3661),
        distanceMeters: 4200,
        meditationTimerStart: nil,
        talkTimerStart: nil,
        isMeditating: false,
        isRecordingVoice: false
    )
    WalkActivityAttributes.ContentState(
        activeDurationSeconds: 1200,
        walkTimerStart: Date().addingTimeInterval(-1200),
        distanceMeters: 1500,
        meditationTimerStart: Date().addingTimeInterval(-480),
        talkTimerStart: nil,
        isMeditating: true,
        isRecordingVoice: false
    )
    WalkActivityAttributes.ContentState(
        activeDurationSeconds: 1800,
        walkTimerStart: Date().addingTimeInterval(-1800),
        distanceMeters: 2100,
        meditationTimerStart: nil,
        talkTimerStart: Date().addingTimeInterval(-195),
        isMeditating: false,
        isRecordingVoice: true
    )
    WalkActivityAttributes.ContentState(
        activeDurationSeconds: 900,
        walkTimerStart: Date().addingTimeInterval(-900),
        distanceMeters: 1100,
        meditationTimerStart: nil,
        talkTimerStart: nil,
        isMeditating: false,
        isRecordingVoice: false,
        seek: SeekGlanceState(distanceBucketMeters: 400, directionHint: .ahead, isComplete: false)
    )
}
