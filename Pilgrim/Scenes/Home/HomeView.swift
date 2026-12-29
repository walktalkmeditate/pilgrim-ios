import SwiftUI
import CoreStore

struct HomeView: View {

    @ObservedObject var viewModel: HomeViewModel
    let onWalkAgain: (WalkInterface) -> Void
    /// The journal's summary sheet is the second road into the Honor
    /// overview, so it owes the coordinator the same promote-on-dismiss the
    /// post-walk summary does (AF60).
    let onSummaryDismiss: () -> Void
    @State private var selectedWalk: Walk?
    @State private var showGoshuin = false
    @State private var unitKey: String = UserPreferences.distanceMeasurementType.safeValue.symbol
    @State private var isWalkExpanded = false
    @State private var isInk = UserPreferences.inkEnabled.value
    @State private var isShown = false
    @EnvironmentObject private var appearance: AppearanceManager
    @State private var renewals = 0

    var body: some View {
        NavigationStack {
            journal
            .toolbar {
                ToolbarItem(placement: .principal) {
                    if !isInk {
                        Text("Pilgrim Log")
                            .font(Constants.Typography.heading)
                            .foregroundColor(.ink)
                    }
                }
                #if DEBUG
                if !CommandLine.arguments.contains("--store-screenshots") {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Menu {
                            Button("Seed 32 walks") { seedDebugData() }
                            Button("Clear all walks", role: .destructive) { clearDebugData() }
                        } label: {
                            Image(systemName: "ladybug")
                                .foregroundColor(.ink)
                        }
                    }
                }
                #endif
            }
            .navigationBarTitleDisplayMode(.inline)
            .overlay(alignment: .bottomTrailing) {
                if !isInk && !viewModel.walks.isEmpty && !isWalkExpanded {
                    GoshuinFAB(
                        latestWalk: viewModel.walks.first,
                        action: { showGoshuin = true }
                    )
                    .padding(.trailing, Constants.UI.Padding.normal)
                    .padding(.bottom, Constants.UI.Padding.big)
                    .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: isWalkExpanded)
            .sheet(item: $selectedWalk, onDismiss: onSummaryDismiss) { walk in
                WalkSummaryView(walk: walk, onWalkAgain: onWalkAgain)
            }
            .sheet(isPresented: $showGoshuin) {
                GoshuinView(
                    walks: viewModel.walks,
                    onSelectWalk: { uuid in
                        selectedWalk = viewModel.walk(for: uuid)
                    }
                )
            }
            .onChange(of: selectedWalk) { old, new in
                if old != nil && new == nil {
                    viewModel.loadWalks()
                }
            }
            .onReceive(UserPreferences.inkEnabled.publisher.receive(on: DispatchQueue.main)) { newValue in
                isInk = newValue
                // The view that would close its card is about to go.
                isWalkExpanded = false
            }
            .onReceive(viewModel.$walks) { _ in renewals += 1 }
            // The painting has its own stars, and the app's would dim its words. Told from here, because the painted Journal
            // may be built anew, and then the old one leaves after the new one came.
            .onChange(of: isInk && isShown) { appearance.isOverPainting = $1 }
            .onDisappear { isShown = false }
            .onAppear {
                isShown = true
                unitKey = UserPreferences.distanceMeasurementType.safeValue.symbol
                viewModel.loadWalks()
            }
        }
    }

    @ViewBuilder
    private var journal: some View {
        if isInk {
            InkJournalView(
                walk: { viewModel.walk(for: $0) }, onOpenWalk: { selectedWalk = viewModel.walk(for: $0) }, onOpenSeals: { showGoshuin = true }, latestWalk: viewModel.walks.first,
                renewals: renewals)
                .id(unitKey)
                .toolbarBackground(.hidden, for: .navigationBar)
        } else {
            InkScrollView(
                snapshots: viewModel.walkSnapshots,
                onTapWalk: { id in
                    selectedWalk = viewModel.walk(for: id)
                },
                onExpandedChange: { isWalkExpanded = $0 }
            )
            .id(unitKey)
            .canvasBackground()
        }
    }

    #if DEBUG
    private func seedDebugData() {
        DebugDataSeeder.seed { count in
            print("[Debug] Seeded \(count) walks")
            viewModel.loadWalks()
        }
    }

    private func clearDebugData() {
        DataManager.deleteAll { success, _ in
            if success {
                print("[Debug] Cleared all walks")
                viewModel.loadWalks()
            }
        }
    }
    #endif
}

extension Walk: Identifiable {
    private static let nilSentinel = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
    public var id: UUID { uuid ?? Self.nilSentinel }
}
