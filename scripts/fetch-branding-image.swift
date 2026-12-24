import Foundation
import ImageIO

// Use the same native transport and decoder as the app, without custom headers.
// A denied request is reported to the calling generator, not retried.
let arguments = CommandLine.arguments
guard arguments.count == 3, let url = URL(string: arguments[1]), url.scheme == "https" else {
    exit(2)
}
let configuration = URLSessionConfiguration.ephemeral
configuration.timeoutIntervalForRequest = 25
configuration.timeoutIntervalForResource = 30
let session = URLSession(configuration: configuration)
let (data, response) = try await session.data(from: url)
guard let http = response as? HTTPURLResponse else { exit(3) }
guard http.statusCode == 200 else {
    FileHandle.standardError.write(Data("HTTP \(http.statusCode)\n".utf8))
    exit(http.statusCode == 403 || http.statusCode == 429 ? 4 : 3)
}
guard http.url?.host == url.host, data.count <= 8 * 1024 * 1024,
      let source = CGImageSourceCreateWithData(data as CFData, nil),
      CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) != nil else {
    exit(5)
}
try data.write(to: URL(fileURLWithPath: arguments[2]), options: .atomic)
