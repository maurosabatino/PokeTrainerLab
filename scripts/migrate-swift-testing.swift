import Foundation
import SwiftParser
import SwiftSyntax
import SwiftSyntaxBuilder

// One-time, deterministic converter for uncomplicated XCTest suites.
// Compile using Xcode's bundled SwiftSyntax modules (no network dependency).
// Unsupported assertion forms are reported instead of silently discarded.
final class Migration: SyntaxRewriter {
    var unsupported: [String] = []
    var testCount = 0

    override func visit(_ node: FunctionCallExprSyntax) -> ExprSyntax {
        let rewritten = super.visit(node)
        guard let call = rewritten.as(FunctionCallExprSyntax.self),
              let reference = call.calledExpression.as(DeclReferenceExprSyntax.self) else { return rewritten }
        let name = reference.baseName.text
        guard name.hasPrefix("XCTAssert") || ["XCTUnwrap", "XCTFail"].contains(name) else { return rewritten }
        let positional = call.arguments.filter { $0.label == nil }.map { $0.expression.trimmedDescription }
        let labeled = Dictionary(uniqueKeysWithValues: call.arguments.compactMap { arg in
            arg.label.map { ($0.text, arg.expression.trimmedDescription) }
        })
        let binary: [String: String] = ["XCTAssertEqual": "==", "XCTAssertNotEqual": "!=", "XCTAssertGreaterThan": ">", "XCTAssertLessThan": "<", "XCTAssertGreaterThanOrEqual": ">=", "XCTAssertLessThanOrEqual": "<="]
        func comment(after count: Int) -> String {
            positional.count > count ? ", Comment(rawValue: \(positional[count]))" : ""
        }
        func location() -> String {
            guard let file = labeled["file"], let line = labeled["line"] else { return "" }
            return ", sourceLocation: SourceLocation(fileID: #fileID, filePath: String(describing: \(file)), line: Int(\(line)), column: 1)"
        }
        var output: String?
        if let op = binary[name], positional.count >= 2 {
            if let accuracy = labeled["accuracy"], name == "XCTAssertEqual" {
                // Equal infinities are equal; otherwise enforce the tolerance.
                // Capture each operand once so expressions with effects keep semantics.
                output = "#expect(isApproximatelyEqual(\(positional[0]), \(positional[1]), accuracy: \(accuracy))\(comment(after: 2))\(location()))"
            } else {
                output = "#expect((\(positional[0])) \(op) (\(positional[1]))\(comment(after: 2))\(location()))"
            }
        } else if ["XCTAssertTrue", "XCTAssert", "XCTAssertFalse", "XCTAssertNil", "XCTAssertNotNil"].contains(name), let value = positional.first {
            let expression: String
            switch name {
            case "XCTAssertFalse": expression = "!(\(value))"
            case "XCTAssertNil": expression = "(\(value)) == nil"
            case "XCTAssertNotNil": expression = "(\(value)) != nil"
            default: expression = value
            }
            output = "#expect(\(expression)\(comment(after: 1))\(location()))"
        } else if name == "XCTUnwrap", let value = positional.first {
            output = "#require(\(value)\(comment(after: 1))\(location()))"
        } else if name == "XCTFail" {
            let message = positional.first.map { "Comment(rawValue: \($0))" } ?? "Comment(rawValue: \"Unexpected failure\")"
            output = "Issue.record(\(message)\(location()))"
        } else if name == "XCTAssertThrowsError", let value = positional.first {
            if let handler = call.trailingClosure {
                let binding = handler.signature?.trimmedDescription ?? "error in"
                // Existing handler assertions are themselves converted; use matching closure.
                output = "#expect(\(comment(after: 1).dropFirst(2))) { _ = \(value) } throws: { \(binding)\n\(handler.statements.description)\nreturn true\n}"
            } else {
                output = "#expect(throws: (any Error).self\(comment(after: 1))\(location())) { _ = \(value) }"
            }
        } else if name == "XCTAssertNoThrow", let value = positional.first {
            output = "#expect(throws: Never.self\(comment(after: 1))\(location())) { _ = \(value) }"
        }
        guard let output else { unsupported.append(name); return rewritten }
        return ExprSyntax(stringLiteral: output)
            .with(\.leadingTrivia, call.leadingTrivia)
            .with(\.trailingTrivia, call.trailingTrivia)
    }
}

for path in CommandLine.arguments.dropFirst() {
    let url = URL(fileURLWithPath: path)
    let original = try String(contentsOf: url, encoding: .utf8)
    guard original.contains("import XCTest") else { continue }
    let excluded = ["XCUIApplication", "XCTAttachment", "XCTMetric", "XCTSkip", "XCTNSPredicateExpectation", "XCTWaiter", "override func setUp", "override func tearDown", "continueAfterFailure", "measure {", "measure("]
    if excluded.contains(where: original.contains) {
        print("MANUAL \(path)"); continue
    }
    let migration = Migration()
    var result = migration.rewrite(Parser.parse(source: original)).description
    guard migration.unsupported.isEmpty else { print("UNSUPPORTED \(path): \(migration.unsupported)"); continue }
    result = result.replacingOccurrences(of: "import XCTest", with: original.contains("import Foundation") ? "import Testing" : "import Foundation\nimport Testing")
    result = result.replacingOccurrences(of: #"(?m)^([ \t]*)(final )?class (\w+): XCTestCase\s*\{"#, with: "$1@Suite(.serialized)\n$1final class $3 {", options: .regularExpression)
    result = result.replacingOccurrences(of: #"(?m)^([ \t]*)(func test\w*\(\))"#, with: "$1@Test\n$1$2", options: .regularExpression)
    result = result.replacingOccurrences(of: #"(?m)^([ \t]*)return (Issue\.record\(.+\))$"#, with: "$1$2\n$1return", options: .regularExpression)
    result = result.replacingOccurrences(of: #"return (Issue\.record\(.+\)) \}"#, with: "$1; return }", options: .regularExpression)
    guard !result.contains(": XCTestCase"), !result.contains("XCTAssert"), !result.contains("XCTUnwrap("), !result.contains("XCTFail(") else {
        print("MANUAL remaining XCTest \(path)"); continue
    }
    try result.write(to: url, atomically: true, encoding: .utf8)
    print("MIGRATED \(path)")
}
