import AppKit
import CryptoKit
import Foundation
import UniformTypeIdentifiers

enum IconVerificationError: Error {
    case usage
    case missingAsset
    case genericIcon
    case unexpectedRegistration
}

func digest(_ image: NSImage) throws -> SHA256.Digest {
    image.size = NSSize(width: 256, height: 256)
    guard let bitmap = image.tiffRepresentation else { throw IconVerificationError.missingAsset }
    return SHA256.hash(data: bitmap)
}

func verify() throws {
    guard CommandLine.arguments.count == 2 else { throw IconVerificationError.usage }
    let url = URL(fileURLWithPath: CommandLine.arguments[1]).standardizedFileURL
    guard let bundle = Bundle(url: url),
          let identifier = bundle.bundleIdentifier,
          let iconName = bundle.object(forInfoDictionaryKey: "CFBundleIconFile") as? String,
          let resource = bundle.url(forResource: (iconName as NSString).deletingPathExtension, withExtension: "icns"),
          let icon = NSImage(contentsOf: resource),
          icon.isValid else { throw IconVerificationError.missingAsset }



    let workspace = NSWorkspace.shared
    let resolved = try digest(workspace.icon(forFile: url.path))
    let generic = try digest(workspace.icon(for: .applicationBundle))
    guard resolved != generic else { throw IconVerificationError.genericIcon }
    let registered = workspace.urlForApplication(withBundleIdentifier: identifier)?.standardizedFileURL.resolvingSymlinksInPath()
    guard registered == url.resolvingSymlinksInPath() else {
        FileHandle.standardError.write(Data("LaunchServices prefers: \(registered?.path ?? "none")\n".utf8))
        throw IconVerificationError.unexpectedRegistration
    }
    print("App icon verified: \(iconName), LaunchServices resolves the installed bundle.")
}

do {
    try verify()
} catch {
    FileHandle.standardError.write(Data("Icon verification failed: \(error)\n".utf8))
    exit(1)
}
