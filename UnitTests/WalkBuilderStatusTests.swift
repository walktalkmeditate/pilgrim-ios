import XCTest
import Combine
@testable import Pilgrim

private class TestComponent: WalkBuilderComponent {
    required init(builder: WalkBuilder) {}
    func bind(builder: WalkBuilder) {}
}

final class WalkBuilderStatusTests: XCTestCase {

    // MARK: - Status Transitions

    func testInitialStatus_isWaiting() {
        let builder = WalkBuilder()
        XCTAssertEqual(builder.status, .waiting)
    }

    func testWaitingToRecording_rejected() {
        let builder = WalkBuilder()
        builder.setStatus(.recording)
        XCTAssertEqual(builder.status, .waiting)
    }

    func testReadyToRecording_accepted() {
        let builder = WalkBuilder()
        builder.setStatus(.ready)
        builder.setStatus(.recording)
        XCTAssertEqual(builder.status, .recording)
    }

    // MARK: - Component Readiness

    func testComponentReadiness_preparingThenReady_becomesReady() {
        let builder = WalkBuilder()
        let readinessSubject = PassthroughSubject<WalkBuilderComponentStatus, Never>()
        let input = WalkBuilder.Input(readiness: readinessSubject.eraseToAnyPublisher())
        _ = builder.tranform(input)

        readinessSubject.send(.preparing(TestComponent.self))
        XCTAssertEqual(builder.status, .waiting)

        readinessSubject.send(.ready(TestComponent.self))
        XCTAssertEqual(builder.status, .ready)
    }
}
