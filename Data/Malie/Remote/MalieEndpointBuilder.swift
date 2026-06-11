import Foundation

struct MalieEndpointBuilder {
    private let baseURL: URL

    init(
        baseURL: URL = URL(string: "https://cdn.malie.io/file/malie-io/tcgl/export/")!
    ) {
        self.baseURL = baseURL
    }

    func indexURL() -> URL {
        baseURL.appendingPathComponent("index.json")
    }

    func setURL(resourcePath: String) -> URL {
        baseURL.appendingPathComponent(resourcePath)
    }
}
