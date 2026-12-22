import CoreStore
import XCTest
@testable import Pilgrim

final class EmakiLedgerTests: XCTestCase {
    private var file: EmakiLedgerFile!

    override func setUp() {
        file = EmakiLedgerFile(url: .temporaryDirectory.appending(path: "emaki-\(UUID().uuidString)/ledger.json"))
    }

    override func tearDown() { try? FileManager.default.removeItem(at: file.url.deletingLastPathComponent()) }

    private var sample: EmakiLedger {
        var ledger = EmakiLedger()
        ledger[330] = .init(scene: .lakes, visitor: .owl, walks: [.init(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, isDark: true, place: 0)], brush: 1)
        return ledger
    }

    func testWrittenLedger_readsBack() throws {
        try file.write(sample)
        XCTAssertEqual(file.read(), sample)
    }

    func testMissingOrDamagedFile_isAnEmptyLedger() throws {
        XCTAssertEqual(file.read(), EmakiLedger())
        try file.write(sample)
        try Data("not a ledger".utf8).write(to: file.url)
        XCTAssertEqual(file.read(), EmakiLedger())
    }

    func testDelete_removesTheFileAndForgivesAMissingOne() throws {
        try file.write(sample)
        try file.delete()
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.url.path))
        XCTAssertNoThrow(try file.delete())
    }

    func testDeletingEverything_deletesTheLedger() throws {
        let stack = DataManager.dataStack, standard = DataManager.emakiShelf, emptied = expectation(description: "deleted")
        defer { (DataManager.dataStack, DataManager.emakiShelf) = (stack, standard) }
        DataManager.dataStack = DataStack(PilgrimV7.schema)
        try DataManager.dataStack.addStorageAndWait(InMemoryStore())
        DataManager.emakiShelf = EmakiShelf(folder: file.url.deletingLastPathComponent().appending(path: "pictures"), ledgerFile: file)
        try file.write(sample)
        DataManager.deleteAll { success, _ in
            XCTAssertTrue(success)
            emptied.fulfill()
        }
        wait(for: [emptied], timeout: 5)
        XCTAssertEqual(file.read(), EmakiLedger())
    }
}
