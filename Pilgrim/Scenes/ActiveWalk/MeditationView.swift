import SwiftUI
import Combine

struct MeditationView: View {

    let soundManagement: SoundManagement
    /// How long the walker being honored sat here. A caption under the
    /// elapsed time, never a countdown: this sitting has its own length.
    let suggestedSitting: SuggestedSitting?
    let onDismiss: (Date) -> Void

    /// `here` is where the walker is now, for the water to sit by with Ink on.
    init(
        soundManagement: SoundManagement, suggestedSitting: SuggestedSitting?, near here: (latitude: Double, longitude: Double)? = nil,
        onDismiss: @escaping (Date) -> Void
    ) {
        (self.soundManagement, self.suggestedSitting, self.onDismiss) = (soundManagement, suggestedSitting, onDismiss)
        _place = State(initialValue: UserPreferences.inkEnabled.value ? InkSittingPlace(near: here) : nil)
    }

    @State private var place: InkSittingPlace?

    @State private var phase: BreathPhase = .inhale
    @State private var breath = InkBreath.still
    @State private var isNamed = false
    @State private var circleScale: CGFloat = 0.45
    @State private var isActive = true
    @State private var isClosing = false
    @State private var closingPhase: ClosingPhase = .none
    @State private var contentOpacity: Double = 1
    @State private var fadeOverlay: Double = 0
    @State private var warmthAmount: Double = 0
    @State private var isHolding = false
    @State private var holdIntensity: Double = 0
    @State private var closingPhrase = ""
    @State private var showMeditationOptions = false
    @State private var meditationGuide: MeditationGuideManagement?
    @State private var selectedGuidePackId: String?
    @State private var showSoundscapePicker = false
    @State private var selectedRhythmId: Int = UserPreferences.breathRhythm.value
    @State private var breathCount: Int = 0
    @State private var milestoneFlash: Double = 0
    @State private var breathGeneration: Int = 0
    @State private var hasDismissed = false
    @State private var closingEndDate: Date?
    @State private var particles: [MeditationParticle] = []
    @State private var rippleRings: [RippleRing] = []
    @State private var voiceRings: [VoiceRing] = []
    @State private var voiceRingPulse = false
    @State private var breathSpeedMultiplier: Double = 1.0
    @State private var voiceSoften: Double = 0
    @State private var voicePlayingCancellable: AnyCancellable?
    @StateObject private var clock = SessionClock()
    @ObservedObject private var soundscapePlayer = SoundscapePlayer.shared
    @ObservedObject private var manifestService = VoiceGuideManifestService.shared
    @ObservedObject private var downloadManager = VoiceGuideDownloadManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var rhythm: BreathRhythm {
        guard selectedRhythmId >= 0 && selectedRhythmId < BreathRhythm.all.count else { return BreathRhythm.all[0] }
        return BreathRhythm.all[selectedRhythmId]
    }

    var body: some View {
        ZStack {
            if let place {
                InkSittingStage(
                    place: place, breath: breath, fallen: Int(clock.elapsed / InkFall.every), isListening: voiceSoften > 0, isClosing: closingPhase != .none)
            } else {
                background
                particleLayer
                rippleLayer
                voiceRingLayer
            }

            VStack(spacing: 0) {
                if place == nil { Spacer() }

                breathingPlace
                    .overlay(alignment: .bottom) { meditationOptionsAffordance }
                    .onLongPressGesture(minimumDuration: 1.0) {
                        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                        showMeditationOptions = true
                    }
                    .accessibilityElement()
                    .accessibilityLabel(place == nil ? "Breathing circle" : "The moon on the water")
                    .accessibilityValue(name ?? "")
                    .accessibilityHint("Follows your breath pacing")
                    .accessibilityAction(named: "Meditation options") { showMeditationOptions = true }

                if closingPhase == .summary {
                    closingSummary
                        .padding(.top, place == nil ? 32 : 0)
                        .transition(.opacity)
                } else {
                    if !rhythm.isNone {
                        breathCountLabel
                            .padding(.top, place == nil ? 16 : 0)
                    }

                    sessionTimer
                        .padding(.top, place == nil ? 8 : 2)

                    if let suggestedSitting {
                        sittingCaption(suggestedSitting.caption)
                            .padding(.top, 6)
                    }

                    soundscapeLabel
                        .padding(.top, place == nil ? 8 : 4)
                }

                if place == nil { Spacer() } else { Spacer(minLength: 0).layoutPriority(-2) }

                if !isClosing {
                    doneButton
                        .padding(.bottom, place == nil ? 40 : 18)
                        .transition(.opacity)
                }
            }
            .opacity(contentOpacity)
            .ignoresSafeArea(edges: place == nil ? [] : .top)
        }
        .overlay((place == nil ? Color.parchment : Color(uiColor: InkColors.paper(place?.sitting?.paper ?? .light))).opacity(fadeOverlay).ignoresSafeArea(edges: place == nil ? [] : .all))
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            startBreathCycle()
            if place == nil { spawnParticles() }
            autoStartGuideIfEnabled()
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            voicePlayingCancellable?.cancel()
            voicePlayingCancellable = nil
            meditationGuide?.stopGuiding()
            meditationGuide = nil
            isClosing = false
            isActive = false
            clock.stop()
            if !hasDismissed {
                hasDismissed = true
                onDismiss(closingEndDate ?? Date())
            }
        }
        .sheet(isPresented: $showMeditationOptions) {
            meditationOptionsSheet
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Color.parchment.opacity(0.95))
        }
        .sheet(isPresented: $showSoundscapePicker) {
            SoundscapePickerSheet(isPresented: $showSoundscapePicker)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Color.parchment.opacity(0.95))
        }
        .statusBarHidden()
        .animation(.easeInOut(duration: 1.5), value: closingPhase)
        .animation(.easeInOut(duration: 0.5), value: isClosing)
    }

    // MARK: - Background

    private var background: some View {
        ZStack {
            Color.parchment
            Color.orange.opacity(warmthAmount * 0.06)
        }
        .ignoresSafeArea()
        .animation(.linear(duration: 30), value: warmthAmount)
    }

    // MARK: - Particles

    @State private var particleGlow = false

    private var particleLayer: some View {
        GeometryReader { geo in
            ForEach(particles) { particle in
                Circle()
                    .fill(Color.fog.opacity(particleGlow ? particle.opacity * 1.5 : particle.opacity * 0.5))
                    .frame(width: particle.size, height: particle.size)
                    .position(
                        x: geo.size.width * particle.x,
                        y: geo.size.height * particle.y
                    )
                    .blur(radius: 1)
            }
        }
        .allowsHitTesting(false)
        .animation(
            reduceMotion ? nil : .easeInOut(duration: 6).repeatForever(autoreverses: true),
            value: particleGlow
        )
    }

    private func spawnParticles() {
        for i in 0..<8 {
            particles.append(MeditationParticle(
                id: i,
                x: CGFloat.random(in: 0.2...0.8),
                y: CGFloat.random(in: 0.25...0.65),
                size: CGFloat.random(in: 2...4),
                opacity: Double.random(in: 0.08...0.2)
            ))
        }
        particleGlow = true
        startWarmthProgression()
    }

    private func startWarmthProgression() {
        withAnimation(.linear(duration: 300)) {
            warmthAmount = 1.0
        }
    }

    // MARK: - Ripple Rings

    private var rippleLayer: some View {
        GeometryReader { geo in
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height * 0.35)
            ForEach(rippleRings) { ring in
                Circle()
                    .stroke(Color.moss.opacity(ring.opacity), lineWidth: 0.5)
                    .frame(width: ring.size, height: ring.size)
                    .position(center)
            }
        }
        .allowsHitTesting(false)
    }

    private var voiceRingLayer: some View {
        GeometryReader { geo in
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height * 0.35)
            let pulseScale: CGFloat = voiceRingPulse ? 1.04 : 0.97
            let pulseOpacity: Double = voiceRingPulse ? 1.0 : 0.6
            ForEach(voiceRings) { ring in
                Circle()
                    .stroke(Color.moss.opacity(ring.opacity * pulseOpacity), lineWidth: 1)
                    .frame(width: ring.size, height: ring.size)
                    .scaleEffect(pulseScale + ring.irregularity * 0.02)
                    .position(center)
            }
        }
        .allowsHitTesting(false)
        .animation(
            reduceMotion ? nil : .easeInOut(duration: 2.5).repeatForever(autoreverses: true),
            value: voiceRingPulse
        )
    }

    private func emitRipple() {
        guard !rhythm.isNone, place == nil else { return }
        if rippleRings.count > 3 { rippleRings.removeFirst() }
        let ring = RippleRing(id: UUID(), size: 160 * circleScale, opacity: 0.3)
        rippleRings.append(ring)
        let ringId = ring.id

        withAnimation(.easeOut(duration: 3.0)) {
            if let idx = rippleRings.firstIndex(where: { $0.id == ringId }) {
                rippleRings[idx].size = 400
                rippleRings[idx].opacity = 0
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
            rippleRings.removeAll { $0.id == ringId }
        }
    }

    // MARK: - Breathing Circle

    /// The circle, or with Ink on the painted water, which lies behind everything and is only touched and read here.
    @ViewBuilder
    private var breathingPlace: some View {
        if let place {
            GeometryReader { _ in Color.clear.contentShape(Rectangle()) }
                // In the sky, where nothing else stands.
                .overlay(alignment: .top) {
                    if let name {
                        Text(name)
                            .font(.custom("CormorantGaramond-SemiBold", size: 21, relativeTo: .body))
                            .foregroundColor(Color(uiColor: InkColors.ink(place.isDarkAbove ? .dark : .light)))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                            .padding(.top, UIScreen.main.bounds.height * 0.1)
                            .opacity(isNamed ? 1 : 0)
                            .accessibilityHidden(true)
                    }
                }
                .frame(maxHeight: UIScreen.main.bounds.height * InkSittingStage.words(in: UIScreen.main.bounds.size))
                .layoutPriority(-1)
                .task(id: place.image == nil) {
                    guard place.image != nil else { return }
                    withAnimation(.easeIn(duration: 1.5).delay(0.8)) { isNamed = true }
                    try? await Task.sleep(for: .seconds(9))
                    withAnimation(.easeOut(duration: 2.5)) { isNamed = false }
                }
        } else {
            breathingCircle
                .opacity(closingPhase == .none ? 1 : 0)
                .scaleEffect(closingPhase == .dissolving ? 0.1 : 1)
        }
    }

    private var name: String? {
        place?.walkedAt.map { walked in
            let isThisYear = Calendar.current.isDate(walked, equalTo: Date(), toGranularity: .year)
            return "By the water of \(walked.formatted(isThisYear ? .dateTime.month(.wide).day() : .dateTime.month(.wide).day().year()))"
        }
    }

    /// Fog is quiet on paper, and could not be read on a painting.
    private func faint(_ amount: Double) -> Color {
        guard let place else { return Color.fog.opacity(amount) }
        return Color(uiColor: InkColors.quiet(place.isDark ? .dark : .light)).opacity(min(1, amount + 0.45))
    }

    private var breathingCircle: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color.moss.opacity(0.5 - voiceSoften * 0.15),
                            Color.moss.opacity(0.15 - voiceSoften * 0.05),
                            Color.moss.opacity(0.0)
                        ],
                        center: .center,
                        startRadius: 20,
                        endRadius: 160
                    )
                )
                .frame(width: 320, height: 320)
                .scaleEffect(circleScale)

            let glowAmount = isHolding ? holdIntensity : 0

            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color.moss.opacity(0.7 + glowAmount * 0.2),
                            Color.moss.opacity(0.3 + glowAmount * 0.1)
                        ],
                        center: .center,
                        startRadius: 0,
                        endRadius: 80
                    )
                )
                .frame(width: 160, height: 160)
                .scaleEffect(circleScale)
                .animation(
                    reduceMotion ? nil : .easeInOut(duration: 2.0).repeatForever(autoreverses: true),
                    value: isHolding
                )

            Circle()
                .stroke(Color.moss.opacity(0.25 + glowAmount * 0.15 + milestoneFlash * 0.4), lineWidth: 1 + glowAmount * 0.5 + milestoneFlash * 1.5)
                .frame(width: 200, height: 200)
                .scaleEffect(circleScale * 1.3)
                .opacity(Double(circleScale))
        }
    }

    // MARK: - Options Affordance

    /// A small, always-visible ellipsis at the foot of the breathing circle.
    /// The 1s long-press on the circle is undiscoverable and unusable for
    /// Switch Access / motor-impaired users who can't sustain it; this real
    /// Button opens the same options sheet on a single tap. Hidden from
    /// VoiceOver because the circle's accessibilityAction already exposes it.
    private var meditationOptionsAffordance: some View {
        Button {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            showMeditationOptions = true
        } label: {
            Image(systemName: "ellipsis")
                .font(Constants.Typography.caption)
                .foregroundColor(faint(0.4))
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .offset(y: place == nil ? 30 : 2)
        .opacity(closingPhase == .none ? 1 : 0)
        .accessibilityHidden(true)
    }

    // MARK: - Labels

    private var breathCountLabel: some View {
        Text("\(breathCount)")
            .font(Constants.Typography.caption)
            .foregroundColor(faint(0.4))
            .monospacedDigit()
            .accessibilityLabel("\(breathCount) breaths")
    }

    /// Always-visible soundscape affordance. When a soundscape is
    /// selected, tap toggles mute (which the guide follows) and long-
    /// press opens the picker. When "None" is selected, there's nothing
    /// to mute, so a plain tap opens the picker instead — otherwise the
    /// user would have no way to change the selection after clearing it.
    private var soundscapeLabel: some View {
        let name = selectedSoundscapeName
        return Button {
            if name != nil {
                soundscapePlayer.toggleMute()
            } else {
                showSoundscapePicker = true
            }
        } label: {
            Group {
                if let name {
                    if soundscapePlayer.isMuted {
                        Text("♪ Paused")
                            .foregroundColor(faint(0.2))
                            .strikethrough(color: faint(0.2))
                    } else {
                        Text("♪ \(name)")
                            .foregroundColor(faint(0.35))
                    }
                } else {
                    Text("♪ Silence")
                        .foregroundColor(faint(0.25))
                }
            }
            .font(Constants.Typography.caption)
        }
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 1.0).onEnded { _ in
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                showSoundscapePicker = true
            }
        )
        .accessibilityLabel(soundscapeAccessibilityLabel)
        .accessibilityHint(name != nil ? "Double tap to mute or unmute" : "Double tap to choose a soundscape")
        .accessibilityAction(named: "Choose soundscape") { showSoundscapePicker = true }
        .animation(.easeInOut(duration: 0.3), value: soundscapePlayer.isMuted)
        .animation(.easeInOut(duration: 0.3), value: soundscapePlayer.currentAsset?.id)
    }

    private var soundscapeAccessibilityLabel: String {
        guard let name = selectedSoundscapeName else { return "Soundscape: silence" }
        return soundscapePlayer.isMuted ? "Soundscape \(name), paused" : "Soundscape \(name), playing"
    }

    private var selectedSoundscapeName: String? {
        if let playing = soundscapePlayer.currentAsset?.displayName {
            return playing
        }
        if let id = UserPreferences.selectedSoundscapeId.value {
            return AudioManifestService.shared.asset(byId: id)?.displayName
        }
        return nil
    }

    private func sittingCaption(_ text: String) -> some View {
        Text(text)
            .font(Constants.Typography.caption)
            .foregroundColor(faint(0.4))
            .accessibilityLabel(text)
    }

    private var sessionTimer: some View {
        Text(formatTime(clock.elapsed))
            .font(Constants.Typography.statValue)
            .foregroundColor(faint(1))
            .monospacedDigit()
            .accessibilityLabel("Session time \(formatTime(clock.elapsed))")
    }

    // MARK: - Closing Summary

    private static let closingPhrases = [
        "Be at peace",
        "Stillness carries forward",
        "The path continues",
        "Return gently",
        "Carry this calm with you"
    ]

    private var closingSummary: some View {
        VStack(spacing: 16) {
            Text(formatTime(clock.elapsed))
                .font(Constants.Typography.timer)
                .foregroundColor(place == nil ? Color.ink : faint(1))

            Text(closingPhrase)
                .font(Constants.Typography.body)
                .foregroundColor(faint(1))
        }
        .padding(.bottom, 48)
    }

    // MARK: - Done Button

    private var doneButton: some View {
        Button(action: beginClosingCeremony) {
            Text("Done")
                .font(Constants.Typography.button)
                .foregroundColor(faint(1))
                .padding(.horizontal, 48)
                .padding(.vertical, 14)
                .background(
                    Capsule()
                        .stroke(faint(0.3), lineWidth: 1)
                )
        }
        .disabled(isClosing)
    }

    // MARK: - Closing Ceremony

    private func beginClosingCeremony() {
        guard !isClosing else { return }
        // Capture end-of-meditation synchronously at Done-tap. The ceremony
        // plays for 6.5s before onDismiss fires; recording Date() at dismiss
        // time inflates the walk's meditation interval by the ceremony's
        // full duration. closingEndDate mirrors it so the onDisappear
        // fallback reports the same moment if iOS tears down the view mid-
        // ceremony.
        let endDate = Date()
        closingEndDate = endDate
        voicePlayingCancellable?.cancel()
        voicePlayingCancellable = nil
        meditationGuide?.stopGuiding()
        meditationGuide = nil

        isClosing = true
        isActive = false
        clock.stop()
        closingPhrase = Self.closingPhrases.randomElement() ?? "Be at peace"

        soundManagement.onMeditationEnd()

        closingPhase = .dissolving

        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            guard self.isClosing else { return }
            self.closingPhase = .summary
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) {
            guard self.isClosing else { return }
            self.closingPhase = .fadeOut
            withAnimation(.easeInOut(duration: 1.5)) {
                self.fadeOverlay = 1
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 6.5) {
            guard self.isClosing, !self.hasDismissed else { return }
            self.hasDismissed = true
            self.onDismiss(endDate)
        }
    }

    // MARK: - Voice Playback

    private func onVoiceStart() {
        breathSpeedMultiplier = 2.0
        withAnimation(.easeInOut(duration: 2.0)) {
            voiceSoften = 1.0
        }
        emitVoiceRings()
        voiceRingPulse = true
    }

    private func onVoiceEnd() {
        breathSpeedMultiplier = 1.0
        voiceRingPulse = false
        withAnimation(.easeInOut(duration: 3.0)) {
            voiceSoften = 0
        }
        fadeOutVoiceRings()
    }

    private func emitVoiceRings() {
        guard place == nil else { return }
        voiceRings.removeAll()
        for i in 0..<4 {
            let ring = VoiceRing(
                id: UUID(),
                size: CGFloat(300 + i * 50),
                opacity: 0.12 - Double(i) * 0.02,
                irregularity: CGFloat.random(in: -1...1)
            )
            voiceRings.append(ring)
        }
    }

    private func fadeOutVoiceRings() {
        withAnimation(.easeOut(duration: 1.5)) {
            for i in voiceRings.indices {
                voiceRings[i].opacity = 0
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            voiceRings.removeAll()
        }
    }

    // MARK: - Breath Cycle

    private func startBreathCycle() {
        breathGeneration += 1
        rippleRings.removeAll()
        isHolding = false

        if rhythm.isNone {
            phase = .inhale
            breath = .still
            withAnimation(.easeInOut(duration: 2.0)) {
                circleScale = 0.7
            }
            return
        }
        breathIn()
    }

    private func turn(to next: BreathPhase, lasting seconds: Double) {
        phase = next
        breath = InkBreath(phase: next, began: CACurrentMediaTime(), lasts: seconds)
    }

    private func breathIn() {
        guard isActive else { return }
        let gen = breathGeneration
        if phase == .exhale || phase == .holdOut {
            breathCount += 1
            checkMilestone()
        }
        let duration = rhythm.inhale * breathSpeedMultiplier
        turn(to: .inhale, lasting: duration)
        withAnimation(.easeInOut(duration: duration)) {
            circleScale = 1.0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
            guard self.isActive, self.breathGeneration == gen else { return }
            self.emitRipple()
            if self.rhythm.holdIn > 0 {
                self.holdAfterInhale()
            } else {
                self.breathOut()
            }
        }
    }

    private static let milestoneSeconds: Set<Int> = [300, 600, 900, 1200, 1800]

    private func checkMilestone() {
        let elapsed = Int(clock.elapsed)
        for m in Self.milestoneSeconds {
            if elapsed >= m && elapsed < m + 20 {
                withAnimation(.easeInOut(duration: 1.5)) { milestoneFlash = 1.0 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                    withAnimation(.easeOut(duration: 1.5)) { self.milestoneFlash = 0 }
                }
                return
            }
        }
    }

    private func holdAfterInhale() {
        guard isActive else { return }
        let gen = breathGeneration
        turn(to: .holdIn, lasting: rhythm.holdIn * breathSpeedMultiplier)
        holdIntensity = 1.0
        isHolding = true
        let duration = rhythm.holdIn * breathSpeedMultiplier
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
            guard self.isActive, self.breathGeneration == gen else { return }
            self.isHolding = false
            self.breathOut()
        }
    }

    private func breathOut() {
        guard isActive else { return }
        let gen = breathGeneration
        let duration = rhythm.exhale * breathSpeedMultiplier
        turn(to: .exhale, lasting: duration)
        withAnimation(.easeInOut(duration: duration)) {
            circleScale = 0.45
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
            guard self.isActive, self.breathGeneration == gen else { return }
            if self.rhythm.holdOut > 0 {
                self.holdAfterExhale()
            } else {
                self.breathIn()
            }
        }
    }

    private func holdAfterExhale() {
        guard isActive else { return }
        let gen = breathGeneration
        turn(to: .holdOut, lasting: rhythm.holdOut * breathSpeedMultiplier)
        holdIntensity = 0.6
        isHolding = true
        let duration = rhythm.holdOut * breathSpeedMultiplier
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
            guard self.isActive, self.breathGeneration == gen else { return }
            self.isHolding = false
            self.breathIn()
        }
    }

    private func formatTime(_ seconds: TimeInterval) -> String {
        let total = Int(max(0, seconds))
        let m = total / 60
        let s = total % 60
        return String(format: "%d:%02d", m, s)
    }
}

// MARK: - Meditation Options Sheet

extension MeditationView {

    private var meditationOptionsSheet: some View {
        VStack(spacing: 16) {
            Text(showsVoiceGuideSection ? "Meditation Options" : "Breath Rhythm")
                .font(Constants.Typography.heading)
                .foregroundColor(Color.ink.opacity(0.8))
                .padding(.top, 12)

            ScrollView {
                VStack(spacing: 6) {
                    if showsVoiceGuideSection {
                        voiceGuideSection
                        Divider()
                            .padding(.horizontal, 20)
                            .padding(.vertical, 8)
                    }
                    breathRhythmSection
                }
                .padding(.horizontal, 16)
                .padding(.bottom, Constants.UI.Padding.big)
            }
        }
    }

    private var showsVoiceGuideSection: Bool {
        UserPreferences.voiceGuideEnabled.value &&
        manifestService.packs.contains(where: \.hasMeditationGuide)
    }

    // MARK: - Voice Guide Section

    private var voiceGuideSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("VOICE GUIDE")
                .font(Constants.Typography.caption)
                .foregroundColor(Color.fog.opacity(0.4))
                .tracking(1)
                .padding(.leading, 4)

            Button {
                selectedGuidePackId = nil
                meditationGuide?.stopGuiding()
                meditationGuide = nil
                voicePlayingCancellable?.cancel()
                voicePlayingCancellable = nil
                UserPreferences.meditationGuideEnabled.value = false
            } label: {
                guideRow(name: "Off", subtitle: "Meditate in silence", isSelected: selectedGuidePackId == nil)
            }

            ForEach(manifestService.packs.filter(\.hasMeditationGuide)) { pack in
                let isDownloaded = VoiceGuideFileStore.shared.isMeditationDownloaded(pack)
                let isDownloading = downloadManager.activeDownloads.contains(pack.id)

                Button {
                    if isDownloaded {
                        selectGuidePack(pack)
                    } else if !isDownloading {
                        downloadManager.downloadPack(pack)
                    }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(pack.name)
                                .font(Constants.Typography.body)
                                .foregroundColor(Color.ink.opacity(isDownloaded ? 0.9 : 0.4))
                            if !isDownloaded {
                                if isDownloading, let progress = downloadManager.downloadProgress[pack.id] {
                                    SwiftUI.ProgressView(value: progress)
                                        .tint(.moss)
                                } else {
                                    Text("Not downloaded")
                                        .font(Constants.Typography.caption)
                                        .foregroundColor(Color.fog.opacity(0.35))
                                }
                            } else {
                                Text(pack.tagline)
                                    .font(Constants.Typography.caption)
                                    .foregroundColor(Color.fog.opacity(0.35))
                            }
                        }
                        Spacer()
                        if selectedGuidePackId == pack.id {
                            Image(systemName: "checkmark")
                                .font(.caption)
                                .foregroundColor(.moss)
                        } else if !isDownloaded && !isDownloading {
                            Image(systemName: "arrow.down.circle")
                                .font(.caption)
                                .foregroundColor(Color.fog.opacity(0.3))
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(
                        selectedGuidePackId == pack.id
                            ? Color.moss.opacity(0.08)
                            : Color.clear
                    )
                    .cornerRadius(Constants.UI.CornerRadius.small)
                }
            }
        }
    }

    private func guideRow(name: String, subtitle: String, isSelected: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(name)
                    .font(Constants.Typography.body)
                    .foregroundColor(Color.ink.opacity(0.9))
                Text(subtitle)
                    .font(Constants.Typography.caption)
                    .foregroundColor(Color.fog.opacity(0.35))
            }
            Spacer()
            if isSelected {
                Image(systemName: "checkmark")
                    .font(.caption)
                    .foregroundColor(.moss)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(isSelected ? Color.moss.opacity(0.08) : Color.clear)
        .cornerRadius(Constants.UI.CornerRadius.small)
    }

    private func autoStartGuideIfEnabled() {
        guard UserPreferences.voiceGuideEnabled.value,
              UserPreferences.meditationGuideEnabled.value,
              let packId = UserPreferences.selectedVoiceGuidePackId.value,
              let pack = manifestService.packs.first(where: { $0.id == packId }),
              pack.hasMeditationGuide,
              VoiceGuideFileStore.shared.isMeditationDownloaded(pack) else { return }
        selectGuidePack(pack)
    }

    private func selectGuidePack(_ pack: VoiceGuidePack) {
        meditationGuide?.stopGuiding()
        voicePlayingCancellable?.cancel()
        selectedGuidePackId = pack.id
        UserPreferences.meditationGuideEnabled.value = true
        let mgmt = MeditationGuideManagement()
        mgmt.startGuiding(pack: pack)
        mgmt.follow(muted: soundscapePlayer.$isMuted.eraseToAnyPublisher())
        meditationGuide = mgmt
        voicePlayingCancellable = mgmt.$isVoicePlaying
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [self] playing in
                if playing { onVoiceStart() } else { onVoiceEnd() }
            }
    }

    // MARK: - Breath Rhythm Section

    private var breathRhythmSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            if showsVoiceGuideSection {
                Text("BREATH RHYTHM")
                    .font(Constants.Typography.caption)
                    .foregroundColor(Color.fog.opacity(0.4))
                    .tracking(1)
                    .padding(.leading, 4)
            }
            ForEach(BreathRhythm.all) { r in
                Button {
                    selectedRhythmId = r.id
                    UserPreferences.breathRhythm.value = r.id
                    isActive = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        isActive = true
                        startBreathCycle()
                    }
                    showMeditationOptions = false
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                Text(r.name)
                                    .font(Constants.Typography.body)
                                    .foregroundColor(Color.ink.opacity(0.9))
                                    .minimumScaleFactor(0.7)
                                    .lineLimit(1)
                                Text(r.label)
                                    .font(Constants.Typography.caption)
                                    .foregroundColor(Color.fog.opacity(0.4))
                                    .minimumScaleFactor(0.7)
                                    .lineLimit(1)
                            }
                            Text(r.description)
                                .font(Constants.Typography.caption)
                                .foregroundColor(Color.fog.opacity(0.35))
                        }
                        Spacer()
                        if selectedRhythmId == r.id {
                            Image(systemName: "checkmark")
                                .font(.caption)
                                .foregroundColor(.moss)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(
                        selectedRhythmId == r.id
                            ? Color.moss.opacity(0.08)
                            : Color.clear
                    )
                    .cornerRadius(Constants.UI.CornerRadius.small)
                }
            }
        }
    }
}

// MARK: - Supporting Types

private class SessionClock: ObservableObject {
    @Published var elapsed: TimeInterval = 0
    private let startDate = Date()
    private var timer: Timer?

    init() {
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.elapsed = Date().timeIntervalSince(self.startDate)
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    deinit { stop() }
}

private enum ClosingPhase {
    case none, dissolving, summary, fadeOut
}

struct MeditationParticle: Identifiable {
    let id: Int
    var x: CGFloat
    var y: CGFloat
    var size: CGFloat
    var opacity: Double
}

struct RippleRing: Identifiable {
    let id: UUID
    var size: CGFloat
    var opacity: Double
}

struct VoiceRing: Identifiable {
    let id: UUID
    var size: CGFloat
    var opacity: Double
    var irregularity: CGFloat
}
