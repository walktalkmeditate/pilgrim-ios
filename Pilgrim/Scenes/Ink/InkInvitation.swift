import SwiftUI

/// One quiet invitation in the Journal with Ink off, with one of the walker's own walks as it would be painted. It is there for one
/// visit and never comes again, whatever the walker does with it.
struct InkInvitation: ViewModifier {
    /// Newest first.
    let walks: [Walk]
    let isHidden: Bool

    @State private var stamp: CGImage?
    @State private var isShown = false
    /// Where the finger will touch, in the window.
    @State private var door = CGRect.zero
    @EnvironmentObject private var appearance: AppearanceManager
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var isStill

    /// Long enough to have been seen.
    private static let glance = 2.0

    static func isDue(walks: Int, isOn: Bool = UserPreferences.inkEnabled.value, wasInvited: Bool = UserPreferences.inkInvited.value) -> Bool {
        walks >= 3 && !isOn && !wasInvited
    }

    /// Pictures and tests of the Journal as it was want it as it was.
    private static let isAllowed = !CommandLine.arguments.contains("--demo-mode") || CommandLine.arguments.contains("--ink-invitation")

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottomLeading) { if isShown, !isHidden { card.transition(.opacity) } }
            .task(id: walks.count) { await invite() }
            .onDisappear { if UserPreferences.inkInvited.value { isShown = false } }
    }

    private func invite() async {
        guard Self.isAllowed, Self.isDue(walks: walks.count) else { return }
        if !isShown, let walk = walks.first(where: { !$0.routeData.isEmpty })?.uuid {
            stamp = await InkFinishing.stamp(of: walk, on: InkPaper(appearance, scheme))
        }
        guard !Task.isCancelled, Self.isDue(walks: walks.count) else { return }
        withAnimation(isStill ? nil : .easeIn(duration: 0.8)) { isShown = true }
        // Whoever left before that has not seen it, and the glance begins anew.
        try? await Task.sleep(for: .seconds(Self.glance))
        if !Task.isCancelled { UserPreferences.inkInvited.value = true }
    }

    private func close() {
        UserPreferences.inkInvited.value = true
        withAnimation(isStill ? nil : .easeOut(duration: 0.3)) { isShown = false }
    }

    private func turnOn() {
        UserPreferences.inkInvited.value = true
        InkSwitch.turn(isOn: true, at: CGPoint(x: door.midX, y: door.midY)) {
            isShown = false
            UserPreferences.inkEnabled.value = true
        }
    }

    private var card: some View {
        HStack(spacing: 12) {
            if let stamp {
                Image(decorative: stamp, scale: 1).resizable().scaledToFill()
                    .frame(width: 62, height: 88)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Your walks can be painted in ink.")
                    .font(Constants.Typography.body)
                    .foregroundColor(.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Show me", action: turnOn)
                    .font(Constants.Typography.button)
                    .foregroundColor(.stone)
                    .frame(minHeight: 36)
                    .contentShape(Rectangle())
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { door = $0 }
                    .accessibilityHint("Turns on Ink. You can turn it off in Settings")
                    .accessibilityIdentifier("ink_invitation_show")
            }
            Button("Close", systemImage: "xmark", action: close)
                .labelStyle(.iconOnly)
                .font(Constants.Typography.caption)
                .foregroundColor(.fog)
                .frame(width: 36, height: 44)
                .contentShape(Rectangle())
                .frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(10)
        .background(Color.parchmentSecondary, in: RoundedRectangle(cornerRadius: Constants.UI.CornerRadius.normal))
        .shadow(color: .black.opacity(0.1), radius: 8, y: 3)
        .fixedSize(horizontal: false, vertical: true)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.leading, Constants.UI.Padding.normal)
        // The seal hangs in the other corner.
        .padding(.trailing, 96)
        .padding(.bottom, Constants.UI.Padding.big)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ink_invitation")
    }
}
