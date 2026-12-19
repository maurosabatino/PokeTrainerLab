import XCTest
@testable import PokeTrainerLab

final class HelpSectionTests: XCTestCase {
    func testGuideTopicsAreCompleteAndUnique() {
        let topics = HelpTopic.all
        XCTAssertEqual(topics.count, 9)
        XCTAssertEqual(Set(topics.map(\.id)).count, topics.count)
        for topic in topics {
            XCTAssertFalse(topic.title.isEmpty, topic.id)
            XCTAssertFalse(topic.body.isEmpty, topic.id)
            XCTAssertFalse(topic.systemImage.isEmpty, topic.id)
        }
        XCTAssertEqual(topics.last?.id, "changelog")
    }
}
