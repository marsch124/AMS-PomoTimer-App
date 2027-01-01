import XCTest
@testable import PomoCore

final class TagChoicesTests: XCTestCase {
    func testSuggestedThenUsedThenTheRestWithoutDoubles() {
        let list = Tags.choices(known: ["garden", "work"], extra: ["garden", "choir"])
        XCTAssertEqual(list, Tags.suggested + ["garden", "choir"])
        XCTAssertEqual(Tags.choices(known: (1...40).map { "t\($0)" }, extra: []).count, 48)
    }
}
