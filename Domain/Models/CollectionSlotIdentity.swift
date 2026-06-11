import Foundation

struct CollectionSlotIdentity: Hashable {
    let setCode: String
    let collectorNumber: String
    let functionalCardID: String

    var rawValue: String {
        [
            setCode,
            collectorNumber,
            functionalCardID
        ]
        .joined(separator: "_")
    }
}
