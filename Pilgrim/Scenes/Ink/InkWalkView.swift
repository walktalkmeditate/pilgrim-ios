import SwiftUI

/// One walk, opened: its water as large as the page, then its words and seal, then the numbers.
struct InkWalkView: View {
    let scene: InkScene
    let walk: Walk
    let journal: InkJournal
    /// Goes up when something about the walk may have changed.
    let renewals: Int
    /// Where the way back leads.
    var way = "Journal"
    let onClose: () -> Void
    let onOpenSummary: () -> Void

    @StateObject private var voices: InkVoices
    @State private var image: CGImage?
    @State private var seal: UIImage?
    /// How much of the paper lies behind the way back, once words pass under it.
    @State private var cover = 0.0
    @Environment(\.accessibilityReduceMotion) private var isStill
    @AccessibilityFocusState private var isAtTop: Bool

    init(
        scene: InkScene, walk: Walk, journal: InkJournal, renewals: Int, way: String = "Journal", onClose: @escaping () -> Void, onOpenSummary: @escaping () -> Void
    ) {
        (self.scene, self.walk, self.journal, self.renewals, self.way) = (scene, walk, journal, renewals, way)
        (self.onClose, self.onOpenSummary) = (onClose, onOpenSummary)
        _voices = StateObject(wrappedValue: InkVoices(Self.recordings(of: walk)))
    }

    private static func recordings(of walk: Walk) -> [InkVoices.Recording] {
        walk.voiceRecordings.sorted { $0.startDate < $1.startDate }.map { ($0.fileRelativePath, $0.duration, $0.transcription) }
    }

    private var ink: Color { Color(uiColor: InkColors.ink(scene.paper)) }
    private var quiet: Color { Color(uiColor: InkColors.quiet(scene.paper)) }
    /// Until there is a sky the words stand on paper.
    private var isDarkAbove: Bool { image == nil ? scene.paper != .light : scene.isDarkAbove }
    private var above: Color { Color(uiColor: InkColors.ink(isDarkAbove ? .dark : .light)) }
    private var intention: String? { walk.comment.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.flatMap { $0.isEmpty ? nil : $0 } }

    var body: some View {
        GeometryReader { screen in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    painting(width: screen.size.width, top: screen.safeAreaInsets.top)
                    details
                        .padding(.horizontal, 26)
                        .padding(.bottom, screen.safeAreaInsets.bottom + Constants.UI.Padding.big)
                }
            }
            .scrollIndicators(.hidden)
            .onScrollGeometryChange(for: Double.self) { min(1, max(0, $0.contentOffset.y / 50)) } action: { cover = $1 }
            .ignoresSafeArea()
        }
        .background(Color(uiColor: InkColors.paper(scene.paper)).ignoresSafeArea())
        .overlay(alignment: .top) { if isDarkAbove, scene.paper == .light { mist } }
        .overlay(alignment: .topLeading) { back }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onClose)
        .accessibilityIdentifier("ink_opened_walk")
        .task(id: scene) {
            // The one that is there is better than none.
            if let painted = await journal.image(of: scene) { image = painted }
        }
        .task(id: scene.paper) {
            seal = await InkSealPrint.image(of: walk, onDark: scene.paper != .light)
        }
        .onChange(of: renewals) { voices.read(Self.recordings(of: walk)) }
        .onAppear { isAtTop = true }
        .onDisappear { voices.stop() }
    }

    /// The clock stays dark in the light theme, so over a night sky a little mist lies behind it.
    private var mist: some View {
        GeometryReader { screen in
            LinearGradient(
                stops: [.init(color: .white.opacity(0.55), location: 0), .init(color: .white.opacity(0.42), location: 0.6), .init(color: .clear, location: 1)],
                startPoint: .top, endPoint: .bottom)
                .frame(height: screen.safeAreaInsets.top + 12)
                .ignoresSafeArea(edges: .top)
        }
        .allowsHitTesting(false)
        .transition(.opacity)
    }

    // MARK: - The painting, and the words in its sky

    private func painting(width: CGFloat, top: CGFloat) -> some View {
        let unit = width / EmakiCanvas.w
        return ZStack(alignment: .topLeading) {
            if let image {
                Image(decorative: image, scale: 1).resizable()
                    // Into the paper the words below stand on.
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0.9), .init(color: .clear, location: 0.99)], startPoint: .top, endPoint: .bottom))
                    .transition(.opacity)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(when).font(Constants.Typography.caption)
                Text(intention ?? dayAlone)
                    .font(.custom("CormorantGaramond-SemiBold", size: (intention?.count ?? 0) > 70 ? 22 : 30, relativeTo: .title))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($isAtTop)
            }
            .foregroundStyle(above)
            .padding(.top, top + 52)
            .padding(.leading, 26)
            .frame(width: 700 * unit, alignment: .leading)
            if scene.hasBirds, !voices.isEmpty {
                // The same as the button below, for whoever touches the birds.
                Button(action: voices.toggle) { Color.clear.contentShape(Rectangle()) }
                    .frame(width: InkScene.birds.width * unit, height: max(44, InkScene.birds.height * unit))
                    .offset(x: InkScene.birds.minX * unit, y: InkScene.birds.minY * unit)
                    .accessibilityHidden(true)
            }
        }
        .frame(width: width, height: EmakiCanvas.h * unit, alignment: .topLeading)
        .animation(isStill ? nil : .easeIn(duration: 0.5), value: image == nil)
    }

    private var when: String {
        let day = walk.startDate.formatted(.dateTime.weekday(.wide).month(.wide).day().year())
        guard let condition = walk.weatherCondition.flatMap(WeatherCondition.init), let temperature = walk.weatherTemperature else { return day }
        return "\(day)\n\(condition.label), \(WeatherSnapshot.formatTemperature(temperature, imperial: isImperial))"
    }

    private var dayAlone: String { walk.startDate.formatted(.dateTime.month(.wide).day()) }
    private var isImperial: Bool { UserPreferences.distanceMeasurementType.safeValue == .miles }

    private var back: some View {
        Button(action: onClose) {
            Label(way, systemImage: "chevron.left")
                .font(Constants.Typography.button)
                .foregroundStyle(cover < 0.5 ? above : ink)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.leading, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            let paper = Color(uiColor: InkColors.paper(scene.paper))
            VStack(spacing: 0) {
                paper
                LinearGradient(colors: [paper, paper.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 18)
            }
            .padding(.bottom, -14)
            .opacity(cover)
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
        }
        .accessibilityIdentifier("ink_close_walk")
    }

    // MARK: - What was said, the seal and the numbers

    @ViewBuilder
    private var details: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(alignment: .center, spacing: 18) {
                Group {
                    if let seal { Image(uiImage: seal).resizable() } else { Color.clear }
                }
                .frame(width: 92, height: 92)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 8) {
                    Text(voices.words.map { "“\($0)”" } ?? silence)
                        .font(.custom("CormorantGaramond-Regular", size: 19, relativeTo: .body))
                        .foregroundStyle(ink)
                        .fixedSize(horizontal: false, vertical: true)
                    if !voices.isEmpty { listen }
                }
            }
            Divider().overlay(quiet.opacity(0.4))
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    ForEach(numbers.indices, id: \.self) { index in
                        if index > 0 { Spacer(minLength: 14) }
                        number(numbers[index])
                    }
                }
                VStack(alignment: .leading, spacing: 10) { ForEach(numbers.indices, id: \.self) { number(numbers[$0]) } }
            }
            Button {
                // The summary lies over this page and has a player of its own.
                voices.stop()
                onOpenSummary()
            } label: {
                Text("See the whole walk")
                    .font(Constants.Typography.button)
                    .foregroundStyle(ink)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(quiet.opacity(0.6)))
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("ink_whole_walk")
        }
    }

    private var silence: String { voices.isEmpty ? "You kept this one to yourself." : "What you said on this walk is here to listen to." }

    private var listen: some View {
        Button(action: voices.toggle) {
            Label(voices.isPlaying ? "Pause" : "Listen, \(WalkDotView.formatDuration(max(60, voices.minutes)))", systemImage: voices.isPlaying ? "pause.fill" : "play.fill")
                .font(Constants.Typography.button)
                .foregroundStyle(quiet)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .accessibilityHint("Plays what you said on this walk")
        .accessibilityIdentifier("ink_listen")
    }

    private var numbers: [(value: String, name: String)] {
        let km = walk.distance / 1000, seconds = walk.activeDuration
        var numbers = [(EmakiWords.distance(km, in: UserPreferences.distanceMeasurementType.safeValue), "walked"), (WalkDotView.formatDuration(seconds), "on the way")]
        let length = isImperial ? km / 1.609344 : km
        if length >= 0.1, seconds > 0 {
            let pace = Int(seconds / length)
            numbers.append((String(format: "%d:%02d", pace / 60, pace % 60), isImperial ? "per mile" : "per km"))
        }
        if walk.meditateDuration >= 60 { numbers.append((WalkDotView.formatDuration(walk.meditateDuration), "sitting")) }
        return numbers
    }

    private func number(_ number: (value: String, name: String)) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(number.value).font(Constants.Typography.statValue).foregroundStyle(ink)
            Text(number.name).font(Constants.Typography.caption).foregroundStyle(quiet)
        }
        .accessibilityElement(children: .combine)
    }
}
