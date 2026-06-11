import Foundation

struct ExpansionMetadataPreloadResult: Hashable {
    let metadata: [ExpansionComputedMetadata]
    let failures: [ExpansionMetadataPreloadFailure]
}
