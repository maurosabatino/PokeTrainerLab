import Foundation
import Testing
@testable import PokeTrainerLab

@Suite(.serialized)
final class HelpSectionTests {
    @Test
    func testGuideTopicsAreCompleteAndUnique() {
        let topics = HelpTopic.all
        #expect((topics.count) == 9)
        #expect((Set(topics.map(\.id)).count) == (topics.count))
        for topic in topics {
            #expect(!(topic.title.isEmpty), Comment(rawValue: topic.id))
            #expect(!(topic.body.isEmpty), Comment(rawValue: topic.id))
            #expect(!(topic.systemImage.isEmpty), Comment(rawValue: topic.id))
        }
        #expect((topics.last?.id) == "changelog")
    }
}
