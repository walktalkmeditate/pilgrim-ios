import SwiftUI

extension Notification.Name {
    /// Somebody is about to put Path on their home screen, and all of its lights are painted for them.
    static let inkHomeAsked = Notification.Name("inkHomeAsked")
}

/// The way to the widget. No app may put it on a home screen by itself, so it shows what it will be and the three steps there.
struct InkHomeGuide: View {
    let paper: InkPaper
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var isStill
    @State private var note = InkHomeShelf.standard.note
    @State private var opened = Date()

    private var ink: Color { Color(uiColor: InkColors.ink(paper)) }
    private var quiet: Color { Color(uiColor: InkColors.quiet(paper)) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Constants.UI.Padding.normal) {
                Text("Path on your home screen")
                    .font(.custom("CormorantGaramond-SemiBold", size: 30, relativeTo: .title))
                    .foregroundStyle(ink)
                    .accessibilityAddTraits(.isHeader)
                Text("The same land, under tonight's moon. The walker comes down the trail as your day passes.")
                    .font(Constants.Typography.body)
                    .foregroundStyle(quiet)
                day
                    .aspectRatio(1000 / InkHomeSize.medium.tall, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .padding(.vertical, Constants.UI.Padding.small)
                step(.hold, "Hold an empty place on your home screen")
                step(.edit, "Tap Edit, then Add Widget")
                step(.choose, "Choose Pilgrim, and a size you like")
            }
            .padding(26)
        }
        .background(Color(uiColor: InkColors.paper(paper)).ignoresSafeArea())
        .overlay(alignment: .topTrailing) {
            Button("Done") { dismiss() }
                .font(Constants.Typography.button)
                .foregroundStyle(ink)
                .padding(.horizontal, 22)
                .frame(minHeight: 44)
        }
        .accessibilityIdentifier("ink_home_guide")
        // Whoever followed the steps and touched the widget wants to see Path.
        .onReceive(NotificationCenter.default.publisher(for: .pilgrimOpenHome)) { _ in dismiss() }
        .onAppear { NotificationCenter.default.post(name: .inkHomeAsked, object: nil) }
        .task {
            // The first pictures may still be on their way.
            while !Task.isCancelled {
                note = InkHomeShelf.standard.note
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    /// A day in twenty seconds, from morning until the walker sits by the water.
    @ViewBuilder
    private var day: some View {
        if InkHomeView.isReady(note, .medium) {
            TimelineView(.periodic(from: opened, by: isStill ? 3600 : 2)) { time in
                let hour = isStill ? 0 : (time.date.timeIntervalSince(opened) / 2).rounded(.down).truncatingRemainder(dividingBy: 10)
                let start = Calendar.current.startOfDay(for: opened)
                InkHomeView(
                    moment: InkHomeMoment(at: isStill ? opened : start.addingTimeInterval((6 + hour * 1.8) * 3600), awake), note: awake, rings: 0, size: .medium)
                    .allowsHitTesting(false)
            }
        } else {
            Color(uiColor: InkColors.card(paper))
        }
    }

    private var awake: InkHomeNote {
        var note = note
        note.walkingSince = nil
        return note
    }

    // MARK: - The steps

    private enum Step { case hold, edit, choose }

    private func step(_ step: Step, _ words: LocalizedStringKey) -> some View {
        HStack(spacing: Constants.UI.Padding.normal) {
            drawing(step).frame(width: 64, height: 92).accessibilityHidden(true)
            Text(words).font(Constants.Typography.body).foregroundStyle(ink)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    /// A phone with a few icons, and what one does on it.
    private func drawing(_ step: Step) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color(uiColor: InkColors.card(paper)))
            RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(quiet.opacity(0.6), lineWidth: 1.4)
            VStack(spacing: 6) {
                if step == .choose {
                    RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color(red: 0.36, green: 0.51, blue: 0.67))
                        .overlay(alignment: .topTrailing) { Circle().fill(.white.opacity(0.9)).frame(width: 7, height: 7).padding(5) }
                        .overlay(alignment: .bottomLeading) { InkHat().fill(Color(red: 0.72, green: 0.2, blue: 0.16)).frame(width: 12, height: 7).padding(6) }
                        .frame(width: 50, height: 25)
                } else {
                    icons
                }
                icons
                Spacer(minLength: 0)
            }
            .padding(.top, step == .edit ? 21 : 13)
            switch step {
            case .hold:
                ZStack {
                    Circle().stroke(Color(red: 0.72, green: 0.2, blue: 0.16).opacity(0.45), lineWidth: 1.4).frame(width: 27, height: 27)
                    Circle().fill(Color(red: 0.72, green: 0.2, blue: 0.16)).frame(width: 13, height: 13)
                }
                .offset(y: 24)
            case .edit:
                Capsule().fill(Color(red: 0.72, green: 0.2, blue: 0.16)).frame(width: 21, height: 9).offset(x: -15, y: -34)
            case .choose:
                EmptyView()
            }
        }
    }

    private var icons: some View {
        HStack(spacing: 6) {
            ForEach(0..<4, id: \.self) { _ in RoundedRectangle(cornerRadius: 3, style: .continuous).fill(quiet.opacity(0.35)).frame(width: 8, height: 8) }
        }
    }
}

private struct InkHat: Shape {
    func path(in box: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: box.midX, y: box.minY))
            path.addLine(to: CGPoint(x: box.maxX, y: box.maxY))
            path.addLine(to: CGPoint(x: box.minX, y: box.maxY))
            path.closeSubpath()
        }
    }
}
