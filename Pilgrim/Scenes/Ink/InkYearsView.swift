import SwiftUI

/// The years as tall pictures, one beside the other, each seen whole at first and larger after a touch.
struct InkYearsView: View {
    /// As it was when they were opened, or the light picture would hang on the dark paper of the evening.
    @State private var paper: InkPaper
    let onClose: () -> Void

    @State private var years: InkYears
    @State private var chosen: Int
    @State private var isLarge = false
    @State private var hasWords = false
    @State private var shared: URL?
    @State private var isSharing = false
    @Environment(\.accessibilityReduceMotion) private var isStill

    init(journal: InkJournal, year: Int, onClose: @escaping () -> Void) {
        let years = InkYears(journal: journal)
        self.onClose = onClose
        _paper = State(initialValue: journal.paper)
        _years = State(initialValue: years)
        _chosen = State(initialValue: years.all.contains(year) ? year : years.all.last ?? year)
    }

    private var ink: Color { Color(uiColor: InkColors.ink(paper)) }
    private var quiet: Color { Color(uiColor: InkColors.quiet(paper)) }

    var body: some View {
        VStack(spacing: 0) {
            header
            TabView(selection: $chosen) {
                ForEach(years.all, id: \.self) { year in
                    page(year).tag(year).task(id: [chosen, years.reading]) { if chosen == year { await years.look(at: year, on: paper) } }
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            footer
        }
        .background(Color(uiColor: InkColors.paper(paper)).ignoresSafeArea())
        .onChange(of: chosen) { isLarge = false }
        .sheet(item: $shared) { ShareSheet(items: [$0]) }
        .accessibilityAction(.escape, onClose)
    }

    private var header: some View {
        ZStack {
            Text(String(chosen))
                .font(.custom("CormorantGaramond-SemiBold", size: 26, relativeTo: .title2))
                .foregroundStyle(ink)
                .contentTransition(.numericText())
                .accessibilityAddTraits(.isHeader)
            HStack {
                button("Close", "xmark", action: onClose).accessibilityIdentifier("ink_years_close")
                Spacer()
                button("Share", "square.and.arrow.up", action: share)
                    .disabled(!years.finished.contains(chosen) || isSharing)
                    .accessibilityIdentifier("ink_years_share")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.horizontal, Constants.UI.Padding.small)
    }

    private func button(_ name: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(name, systemImage: symbol, action: action)
            .labelStyle(.iconOnly)
            .font(Constants.Typography.button)
            .foregroundStyle(ink)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }

    // MARK: - One year

    private func page(_ year: Int) -> some View {
        GeometryReader { room in
            if let picture = years.pictures[year] {
                let shape = Double(picture.width) / Double(picture.height), whole = min(room.size.width - 40, (room.size.height - 24) * shape)
                let width = isLarge ? room.size.width : whole
                ScrollView(.vertical) {
                    Image(decorative: picture, scale: 1).resizable()
                        .id(ObjectIdentifier(picture))
                        .transition(.opacity)
                        .frame(width: width, height: width / shape)
                        .shadow(color: .black.opacity(0.16), radius: isLarge ? 0 : 9, y: isLarge ? 0 : 4)
                        .frame(maxWidth: .infinity, minHeight: room.size.height)
                        .contentShape(Rectangle())
                        .onTapGesture { withAnimation(isStill ? nil : .easeInOut(duration: 0.45)) { isLarge.toggle() } }
                }
                .scrollDisabled(!isLarge)
                .scrollIndicators(.hidden)
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isImage)
                .accessibilityLabel(spoken(year))
                .accessibilityIdentifier("ink_year_\(year)")
                .transition(.opacity)
            }
        }
        .animation(isStill ? nil : .easeInOut(duration: 0.7), value: years.pictures[year].map(ObjectIdentifier.init))
    }

    /// Such as "281 walks · 647.0 km".
    private func line(_ year: Int) -> String {
        guard let year = years.years[year] else { return " " }
        return "\(EmakiWords.count(year.walkCount)) · \(EmakiWords.distance(year.km, in: UserPreferences.distanceMeasurementType.safeValue))"
    }

    private func spoken(_ year: Int) -> String {
        let moons = years.years[year]?.moons.count ?? 0
        return "The year \(year) as one picture. \(line(year)). \(moons == 1 ? "One moon" : "\(moons) moons"), one above the other, on one trail"
    }

    private var footer: some View {
        VStack(spacing: 10) {
            Text(line(chosen)).font(Constants.Typography.caption).foregroundStyle(quiet)
            Toggle("Share with words", isOn: $hasWords)
                .font(Constants.Typography.caption)
                .foregroundStyle(ink)
                .tint(.stone)
                .fixedSize()
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.vertical, Constants.UI.Padding.small)
    }

    private func share() {
        isSharing = true
        Task {
            shared = await years.file(of: chosen, on: paper, words: hasWords ? (String(chosen), line(chosen)) : nil)
            isSharing = false
        }
    }
}
