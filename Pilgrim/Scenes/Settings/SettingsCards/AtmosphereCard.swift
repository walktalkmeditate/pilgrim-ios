import SwiftUI
import Combine

struct AtmosphereCard: View {
    /// With Ink on, the themes are chosen by their pictures.
    var inkViews: InkViews?

    @Environment(\.inkPaper) private var inkPaper
    /// Where the switch is, in the window.
    @State private var inkRow = CGRect.zero
    @State private var appearanceMode = UserPreferences.appearanceMode.value
    @State private var inkEnabled = UserPreferences.inkEnabled.value
    @State private var soundsEnabled = UserPreferences.soundsEnabled.value
    @State private var modeCancellable: AnyCancellable?
    @State private var isHomeShown = false

    var body: some View {
        VStack(alignment: .leading, spacing: Constants.UI.Padding.small) {
            cardHeader(title: "Atmosphere", subtitle: "Look and feel")

            settingToggle(
                label: "Ink",
                description: "Paint Path and Journal from your walks",
                isOn: $inkEnabled
            ) { newValue in
                guard newValue != UserPreferences.inkEnabled.value else { return }
                InkSwitch.turn(isOn: newValue, at: CGPoint(x: inkRow.maxX - 26, y: inkRow.midY)) {
                    UserPreferences.inkEnabled.value = newValue
                    // Who has found it needs no invitation.
                    UserPreferences.inkInvited.value = true
                }
            }
            .accessibilityIdentifier("ink_toggle")
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { inkRow = $0 }

            if let inkPaper {
                Button { isHomeShown = true } label: { settingNavRow(label: "Path on your home screen") }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("ink_home_row")
                    .sheet(isPresented: $isHomeShown) { InkHomeGuide(paper: inkPaper) }
            }

            Divider()

            if inkPaper != nil, let inkViews { themes(inkViews) } else { appearanceRow }

            Divider()

            settingToggle(
                label: "Sounds",
                description: "Bells, haptics, and ambient soundscapes",
                isOn: $soundsEnabled
            ) { newValue in
                UserPreferences.soundsEnabled.value = newValue
            }

            if soundsEnabled {
                NavigationLink {
                    SoundSettingsView()
                } label: {
                    settingNavRow(label: "Bells & Soundscapes")
                }
            }
        }
        .settingsCard()
        .animation(.easeInOut(duration: 0.2), value: soundsEnabled)
        .onAppear {
            soundsEnabled = UserPreferences.soundsEnabled.value
            inkEnabled = UserPreferences.inkEnabled.value
            appearanceMode = UserPreferences.appearanceMode.value
            modeCancellable = UserPreferences.appearanceMode.publisher
                .receive(on: DispatchQueue.main)
                .sink { newValue in
                    appearanceMode = newValue
                }
        }
        .onDisappear {
            modeCancellable?.cancel()
            modeCancellable = nil
        }
    }

    private var appearanceRow: some View {
        NavigationLink(destination: AppearanceView()) {
            HStack {
                Text("Appearance")
                    .font(Constants.Typography.body)
                    .foregroundColor(.ink)
                Spacer()
                HStack(spacing: 6) {
                    Image(systemName: glyph(for: appearanceMode))
                        .font(.body)
                        .foregroundColor(.fog)
                    Text(label(for: appearanceMode))
                        .font(Constants.Typography.body)
                        .foregroundColor(.fog)
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.fog)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func themes(_ views: InkViews) -> some View {
        VStack(alignment: .leading, spacing: Constants.UI.Padding.small) {
            Text("Appearance")
                .font(Constants.Typography.body)
                .foregroundColor(.ink)
            InkThemes(views: views, mode: Binding(get: { appearanceMode }, set: { UserPreferences.appearanceMode.value = $0 }))
        }
        .padding(.vertical, Constants.UI.Padding.xs)
    }

    private func glyph(for mode: String) -> String {
        switch mode {
        case "light":         return "sun.max"
        case "dark":          return "moon"
        case "constellation": return "sparkles"
        default:              return "circle.righthalf.filled"
        }
    }

    private func label(for mode: String) -> String {
        switch mode {
        case "light":         return "Light"
        case "dark":          return "Dark"
        case "constellation": return "Constellation"
        default:              return "Auto"
        }
    }
}
