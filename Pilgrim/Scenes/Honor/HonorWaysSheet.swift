import SwiftUI

/// "Choose a way": accepted shares, one of your own walks again, or a pasted link.
struct HonorWaysSheet: View {

    let ownWalks: [Walk]
    let importState: HonorImportState
    let onChoose: (Way) -> Void
    let onPaste: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var pasted = ""
    @State private var showOwnWalks = false
    @State private var showPilgrimages = false
    @State private var acceptedWays: [Way] = []
    /// Computed alongside `acceptedWays` in `onAppear`, not read live from
    /// `WayStore` in `wayRow`: the `TextField` above re-evaluates this body
    /// on every keystroke, and `hasMedia` is a filesystem stat per call.
    @State private var unwalkableAlert = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if acceptedWays.isEmpty {
                        Text("no ways yet. Accept a shared walk, or walk one of yours again.")
                            .font(Constants.Typography.caption)
                            .foregroundColor(.fog)
                    }
                    ForEach(acceptedWays, id: \.id) { way in
                        Button { onChoose(way) } label: { wayRow(way) }
                    }
                } header: {
                    Text("Shared with you").font(Constants.Typography.caption)
                }

                Section {
                    Button { showOwnWalks = true } label: {
                        settingNavRow(label: "Walk one of yours again")
                    }
                } header: {
                    Text("Your own walks").font(Constants.Typography.caption)
                }

                Section {
                    Button { showPilgrimages = true } label: {
                        settingNavRow(label: "Walk a pilgrimage")
                    }
                } header: {
                    Text("A pilgrimage").font(Constants.Typography.caption)
                } footer: {
                    Text("A route from the open-pilgrimages dataset, walked one stage at a time.")
                        .font(Constants.Typography.caption)
                }

                Section {
                    TextField("paste a walk link", text: $pasted)
                        .font(Constants.Typography.body)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Open") { onPaste(pasted) }
                        .font(Constants.Typography.button)
                        .disabled(HonorLink.parse(text: pasted) == nil || importState == .fetching)
                    // The field above stays editable in every state, so a
                    // mistyped link is corrected where it was typed.
                    if let line = HonorImportCopy.line(for: importState) {
                        Text(line)
                            .font(Constants.Typography.caption)
                            .foregroundColor(isFailure ? .rust : .fog)
                    }
                } header: {
                    Text("From a shared walk").font(Constants.Typography.caption)
                } footer: {
                    Text("A walk someone shared with you, from walk.pilgrimapp.org.")
                        .font(Constants.Typography.caption)
                }
            }
            .navigationTitle("Choose a way")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Choose a way")
                        .font(Constants.Typography.heading)
                        .foregroundColor(.ink)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .font(Constants.Typography.button)
                        .foregroundColor(.stone)
                }
            }
            .sheet(isPresented: $showOwnWalks) {
                OwnWalkPicker(walks: ownWalks) { walk in
                    guard let way = OwnWalkWayBuilder.make(from: walk) else {
                        unwalkableAlert = true
                        return
                    }
                    onChoose(way)   // dismisses the parent sheet, which takes this nested one with it
                }
                .alert("Can't walk this one again", isPresented: $unwalkableAlert) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text("This walk doesn't have enough of a route to follow. Try another.")
                }
            }
            .sheet(isPresented: $showPilgrimages) {
                // Same handoff as the own-walk picker: choosing dismisses the
                // parent sheet, which takes this nested one with it.
                PilgrimageCatalogView(onChoose: onChoose)
            }
            .onAppear {
                for id in WayStore.shared.sweepExpired(now: Date()) { WayMediaDownloader.shared.cancel(wayId: id) }
                acceptedWays = WayStore.shared.list().filter { if case .share = $0.source { return true } else { return false } }
            }
        }
    }

    private var isFailure: Bool {
        if case .failed = importState { return true }
        return false
    }

    private func detail(for way: Way) -> String {
        let lead = WayStageLine.line(for: way)
            ?? DateFormatter.localizedString(from: way.departedAt, dateStyle: .medium, timeStyle: .none)
        let rest = way.hasReturnedToTrail(at: Date()) ? "voices returned to the trail" : HonorOverviewModel.countsLine(way: way)
        return "\(lead) · \(rest)"
    }

    @ViewBuilder
    private func wayRow(_ way: Way) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(way.title)
                .font(Constants.Typography.body)
                .foregroundColor(.ink)
            Text(detail(for: way))
                .font(Constants.Typography.caption)
                .foregroundColor(.fog)
        }
    }
}

struct OwnWalkPicker: View {
    let onPick: (Walk) -> Void
    @Environment(\.dismiss) private var dismiss

    /// Computed in `init` from the passed array's stored `distance`
    /// attribute, not in `onAppear`: faulting every walk's `routeData` per
    /// body pass is the O(walks) main-thread cost `HomeViewModel` already
    /// avoids with bulk queries, and `onAppear` ran a frame late, flashing
    /// the empty state before the filter landed.
    private let eligible: [Walk]

    init(walks: [Walk], onPick: @escaping (Walk) -> Void) {
        eligible = walks.filter(Self.isWalkable)
        self.onPick = onPick
    }

    /// An archived walk keeps its distance but not its route.
    static func isWalkable(_ walk: WalkInterface) -> Bool {
        walk.distance > 0 && !(walk.uuid.map(UserPreferences.isArchivedWalk(uuid:)) ?? false)
    }

    var body: some View {
        NavigationStack {
            List {
                if eligible.isEmpty {
                    Text("walk somewhere first. Any walk with a route can be walked again.")
                        .font(Constants.Typography.caption)
                        .foregroundColor(.fog)
                }
                ForEach(eligible, id: \.id) { walk in
                    Button { onPick(walk) } label: { walkRow(walk) }
                }
            }
            .navigationTitle("Walk again")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Walk again")
                        .font(Constants.Typography.heading)
                        .foregroundColor(.ink)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .font(Constants.Typography.button)
                        .foregroundColor(.stone)
                }
            }
        }
    }

    @ViewBuilder
    private func walkRow(_ walk: Walk) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title(for: walk))
                .font(Constants.Typography.body)
                .foregroundColor(.ink)
            Text(StatsHelper.string(for: walk.distance, unit: UnitLength.meters, type: .distance))
                .font(Constants.Typography.caption)
                .foregroundColor(.fog)
        }
    }

    private func title(for walk: Walk) -> String {
        if let comment = walk.comment?.trimmingCharacters(in: .whitespacesAndNewlines), !comment.isEmpty {
            return comment
        }
        return DateFormatter.localizedString(from: walk.startDate, dateStyle: .medium, timeStyle: .none)
    }
}
