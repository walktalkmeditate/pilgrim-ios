import XCTest
@testable import Pilgrim

final class GoshuinMilestonesTests: XCTestCase {

    /// Newest first, as the book fetches them.
    private func book(of count: Int) -> [TempWalk] {
        (0..<count).map { daysAgo in
            WalkDataFactory.makeWalk(
                uuid: UUID(),
                startDate: DateFactory.makeDate(2024, 6, 25, 9, 0, 0).addingTimeInterval(-Double(daysAgo) * 86_400))
        }
    }

    func testFirstWalkIsTheOldestAndStaysOnItsSeal() {
        let walks = book(of: 3)
        let first = walks.map { GoshuinMilestones.detect(walk: $0, allWalks: walks).contains(.firstWalk) }
        XCTAssertEqual(first, [false, false, true])
    }

    func testEveryTenthWalkIsCountedFromTheOldest() {
        let walks = book(of: 21)
        let tens = walks.enumerated().flatMap { index, walk in
            GoshuinMilestones.detect(walk: walk, allWalks: walks).compactMap { milestone -> String? in
                guard case .nthWalk(let number) = milestone else { return nil }
                return "\(index): \(number)"
            }
        }
        XCTAssertEqual(tens, ["1: 20", "11: 10"])
    }

    func testTheSharedPictureCountsFromTheOldestToo() {
        let inputs = book(of: 10).map { SealInput(walk: $0) }
        XCTAssertTrue(GoshuinMilestones.detect(input: inputs[0], allInputs: inputs).contains(.nthWalk(10)))
        XCTAssertFalse(GoshuinMilestones.detect(input: inputs[0], allInputs: inputs).contains(.firstWalk))
        XCTAssertTrue(GoshuinMilestones.detect(input: inputs[9], allInputs: inputs).contains(.firstWalk))
    }

    // MARK: - Seeking thresholds

    func testFirstUnknown_awardedToTheWalkWithTheFirstArrival() {
        let m = GoshuinMilestones.seekingMilestones(arrivalsInWalk: 2, arrivalsBefore: 0)
        XCTAssertTrue(m.contains(.firstUnknown))
        XCTAssertFalse(m.contains(.unknownsFound(10)))
    }

    func testNoArrivals_earnsNothing() {
        XCTAssertTrue(GoshuinMilestones.seekingMilestones(arrivalsInWalk: 0, arrivalsBefore: 5).isEmpty)
    }

    func testThresholdCrossing_awardedOnceToTheCrossingWalk() {
        let crossing = GoshuinMilestones.seekingMilestones(arrivalsInWalk: 2, arrivalsBefore: 9)
        XCTAssertTrue(crossing.contains(.unknownsFound(10)))
        XCTAssertFalse(crossing.contains(.firstUnknown))

        let after = GoshuinMilestones.seekingMilestones(arrivalsInWalk: 1, arrivalsBefore: 11)
        XCTAssertFalse(after.contains(.unknownsFound(10)))
    }

    func testExactLanding_onThreshold_stillAwards() {
        let m = GoshuinMilestones.seekingMilestones(arrivalsInWalk: 1, arrivalsBefore: 24)
        XCTAssertTrue(m.contains(.unknownsFound(25)))
    }

    func testSeekingLabels() {
        XCTAssertEqual(GoshuinMilestones.label(for: .firstUnknown), "First Unknown")
        XCTAssertEqual(GoshuinMilestones.label(for: .unknownsFound(25)), "25 Unknowns")
    }

    // MARK: - Primary milestone (stable caption)

    func testPrimaryMilestone_isStableAndRanked() {
        let crowded: Set<GoshuinMilestones.Milestone> = [
            .longestWalk, .firstOfSeason("Summer"), .unknownsFound(10),
            .unknownsFound(25), .nthWalk(10), .firstWalk
        ]
        XCTAssertEqual(GoshuinMilestones.primaryMilestone(of: crowded), .firstWalk)
        XCTAssertEqual(
            GoshuinMilestones.primaryMilestone(of: [.unknownsFound(10), .unknownsFound(25), .longestWalk]),
            .unknownsFound(25),
            "the largest crossing is the headline"
        )
        XCTAssertNil(GoshuinMilestones.primaryMilestone(of: []))
    }

    // MARK: - detect() aggregation (arrivalsBefore ordering, exclusion, ties)

    private func seekWalk(uuid: UUID, daysAgo: Int, arrivals: Int) -> TempWalk {
        let start = DateFactory.makeDate(2024, 6, 15, 9, 0, 0)
            .addingTimeInterval(-Double(daysAgo) * 86_400)
        return WalkDataFactory.makeWalk(
            uuid: uuid,
            startDate: start,
            waypoints: (0..<arrivals).map { index in
                TempWaypoint(
                    uuid: nil,
                    latitude: Double(index),
                    longitude: 0,
                    label: SeekPersistence.arrivalWaypointLabel(clearingOrdinal: index + 1),
                    icon: SeekPersistence.arrivalWaypointIcon,
                    timestamp: start.addingTimeInterval(Double(index + 1) * 600)
                )
            }
        )
    }

    private func seekMilestones(for walk: TempWalk, in all: [WalkInterface]) -> Set<GoshuinMilestones.Milestone> {
        GoshuinMilestones.detect(
            walk: walk,
            allWalks: all,
            arrivalCounts: GoshuinMilestones.arrivalCounts(for: all)
        )
    }

    func testDetect_firstUnknown_goesToTheEarliestArrivalWalk() {
        let earlier = seekWalk(uuid: UUID(), daysAgo: 2, arrivals: 1)
        let later = seekWalk(uuid: UUID(), daysAgo: 0, arrivals: 1)
        let all: [WalkInterface] = [earlier, later]

        XCTAssertTrue(seekMilestones(for: earlier, in: all).contains(.firstUnknown))
        XCTAssertFalse(
            seekMilestones(for: later, in: all).contains(.firstUnknown),
            "the earlier walk's arrivals must count as before the later walk"
        )
    }

    func testDetect_ownArrivalsNeverCountAsBefore() {
        let only = seekWalk(uuid: UUID(), daysAgo: 1, arrivals: 2)
        XCTAssertTrue(
            seekMilestones(for: only, in: [only]).contains(.firstUnknown),
            "a walk's own arrivals must not inflate its arrivalsBefore"
        )
    }

    func testDetect_identicalStartDates_awardFirstUnknownExactlyOnce() {
        let first = seekWalk(uuid: UUID(uuidString: "00000000-0000-0000-0000-00000000000A")!, daysAgo: 1, arrivals: 1)
        let second = seekWalk(uuid: UUID(uuidString: "00000000-0000-0000-0000-00000000000B")!, daysAgo: 1, arrivals: 1)
        let all: [WalkInterface] = [first, second]

        let awards = [
            seekMilestones(for: first, in: all).contains(.firstUnknown),
            seekMilestones(for: second, in: all).contains(.firstUnknown)
        ]
        XCTAssertEqual(awards.filter { $0 }.count, 1, "a startDate tie must resolve to exactly one first unknown")
    }

    // MARK: - detect() aggregation (honor)

    private func honorWalk(uuid: UUID, daysAgo: Int, arrivals: Int) -> TempWalk {
        let start = DateFactory.makeDate(2024, 6, 15, 9, 0, 0)
            .addingTimeInterval(-Double(daysAgo) * 86_400)
        return WalkDataFactory.makeWalk(
            uuid: uuid,
            startDate: start,
            waypoints: (0..<arrivals).map { index in
                TempWaypoint(
                    uuid: nil,
                    latitude: Double(index),
                    longitude: 0,
                    label: HonorPersistence.arrivalWaypointLabel(wayTitle: "A Way"),
                    icon: HonorPersistence.arrivalWaypointIcon,
                    timestamp: start.addingTimeInterval(Double(index + 1) * 600)
                )
            }
        )
    }

    private func honorMilestones(for walk: TempWalk, in all: [WalkInterface]) -> Set<GoshuinMilestones.Milestone> {
        GoshuinMilestones.detect(
            walk: walk,
            allWalks: all,
            honorArrivalCounts: GoshuinMilestones.honorArrivalCounts(for: all)
        )
    }

    func testDetect_firstHonor_goesToTheEarliestArrivalWalk() {
        let earlier = honorWalk(uuid: UUID(), daysAgo: 2, arrivals: 1)
        let later = honorWalk(uuid: UUID(), daysAgo: 0, arrivals: 1)
        let all: [WalkInterface] = [earlier, later]

        XCTAssertTrue(honorMilestones(for: earlier, in: all).contains(.firstHonor))
        XCTAssertFalse(
            honorMilestones(for: later, in: all).contains(.firstHonor),
            "the earlier walk's honor arrivals must count as before the later walk"
        )
    }

    // MARK: - Combined counts

    func testArrivalAndHonorCountsMatchTheSeparatePasses() {
        let seekID = UUID(), honorID = UUID(), neitherID = UUID(), bothID = UUID()
        let seekOnly = seekWalk(uuid: seekID, daysAgo: 3, arrivals: 2)
        let honorOnly = honorWalk(uuid: honorID, daysAgo: 2, arrivals: 3)
        let neither = WalkDataFactory.makeWalk(uuid: neitherID, startDate: DateFactory.makeDate(2024, 6, 14, 9, 0, 0))
        let both = WalkDataFactory.makeWalk(
            uuid: bothID,
            startDate: DateFactory.makeDate(2024, 6, 13, 9, 0, 0),
            waypoints: [
                TempWaypoint(uuid: nil, latitude: 0, longitude: 0,
                             label: SeekPersistence.arrivalWaypointLabel(clearingOrdinal: 1),
                             icon: SeekPersistence.arrivalWaypointIcon,
                             timestamp: DateFactory.makeDate(2024, 6, 13, 9, 10, 0)),
                TempWaypoint(uuid: nil, latitude: 0, longitude: 0,
                             label: HonorPersistence.arrivalWaypointLabel(wayTitle: "A Way"),
                             icon: HonorPersistence.arrivalWaypointIcon,
                             timestamp: DateFactory.makeDate(2024, 6, 13, 9, 20, 0)),
                TempWaypoint(uuid: nil, latitude: 0, longitude: 0, label: "A place", icon: "mappin",
                             timestamp: DateFactory.makeDate(2024, 6, 13, 9, 30, 0))
            ]
        )
        let all: [WalkInterface] = [seekOnly, honorOnly, neither, both]

        let combined = GoshuinMilestones.arrivalAndHonorCounts(for: all)

        XCTAssertEqual(combined.arrivals, GoshuinMilestones.arrivalCounts(for: all),
                       "the one-pass reading must agree with the seek-only pass exactly")
        XCTAssertEqual(combined.honorArrivals, GoshuinMilestones.honorArrivalCounts(for: all),
                       "the one-pass reading must agree with the honor-only pass exactly")
        XCTAssertEqual(combined.arrivals[seekID], 2)
        XCTAssertEqual(combined.honorArrivals[honorID], 3)
        XCTAssertEqual(combined.arrivals[bothID], 1)
        XCTAssertEqual(combined.honorArrivals[bothID], 1)
        XCTAssertNil(combined.arrivals[neitherID], "a walk with no arrivals must not appear in either map")
        XCTAssertNil(combined.honorArrivals[neitherID])
    }

    // MARK: - Primary milestone (seek vs. honor tie-break)

    func testPrimaryMilestone_seekOutranksHonorAtEqualN() {
        XCTAssertEqual(
            GoshuinMilestones.primaryMilestone(of: [.firstUnknown, .firstHonor]),
            .firstUnknown,
            "a walk carrying both once-ever moments must resolve deterministically"
        )
        XCTAssertEqual(
            GoshuinMilestones.primaryMilestone(of: [.unknownsFound(10), .honorsWalked(10)]),
            .unknownsFound(10),
            "a walk crossing both thresholds at once must resolve deterministically"
        )
    }
}
