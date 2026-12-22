import Foundation
@testable import RemoteConfigGenKit
import Testing

/// Paths are checked as plain strings so that the assertions do not share any URL encoding with the generator.
struct PathHandlingTests {
    enum Location: CaseIterable {
        case ymlOutput
        case relativeOverride
        case absoluteOverride
        case ymlInput
        case configDirectory
    }

    private static let oddDirectory = "dir with space #1 %20 \u{65E5}\u{672C}\u{8A9E}"
    private static let oddFile = "my file #2 %20 \u{30AD}\u{30FC}"

    private let root = FileManager.default.temporaryDirectory
        .appending(path: UUID().uuidString)
        .path(percentEncoded: false)

    // kills: percent-encoding or decoding a path, or treating `#` as a URL fragment
    @Test("paths with spaces, non-ASCII text, `#` and `%20` are used as written", arguments: Location.allCases)
    func pathsAreUsedAsWritten(location: Location) async throws {
        defer { try? FileManager.default.removeItem(atPath: root) }
        let odd = "\(Self.oddDirectory)/\(Self.oddFile)"
        let config = location == .configDirectory ? "\(root)/\(Self.oddDirectory)" : "\(root)/config"
        let input = location == .ymlInput ? "\(odd).json" : "template.json"
        let ymlOutput = location == .ymlOutput ? "\(odd).swift" : "Keys.swift"
        let override: String? = switch location {
        case .relativeOverride: "\(odd).swift"
        case .absoluteOverride: "\(root)/elsewhere/\(odd).swift"
        case .ymlOutput, .ymlInput, .configDirectory: nil
        }
        try writeProject(in: config, input: input, output: ymlOutput)

        let result = try await generate(in: config, options: GenerateOptions(output: override))

        let expected = location == .absoluteOverride
            ? "\(root)/elsewhere/\(odd).swift"
            : "\(config)/\(override ?? ymlOutput)"
        #expect(try String(contentsOfFile: expected, encoding: .utf8).contains("case flag"))
        #expect(result.writtenFiles.map(canonicalPath) == [canonicalPath(URL(filePath: expected))])
    }

    // kills: treating a yml `output` that starts with `/` as absolute, even when that directory exists
    @Test("a yml output starting with a slash is relative to the config directory", arguments: [false, true])
    func ymlOutputWithLeadingSlash(namesAnExistingDirectory: Bool) async throws {
        defer { try? FileManager.default.removeItem(atPath: root) }
        let config = "\(root)/config"
        let outside = "\(root)/outside"
        try FileManager.default.createDirectory(atPath: outside, withIntermediateDirectories: true)
        let output = namesAnExistingDirectory ? "\(outside)/Keys.swift" : "/Generated/Keys.swift"
        try writeProject(in: config, input: "template.json", output: output)

        let result = try await generate(in: config, options: GenerateOptions())

        let expected = config + output
        #expect(FileManager.default.fileExists(atPath: expected))
        #expect(!FileManager.default.fileExists(atPath: "\(outside)/Keys.swift"))
        #expect(result.writtenFiles.map(canonicalPath) == [canonicalPath(URL(filePath: expected))])
    }

    private func writeProject(in config: String, input: String, output: String) throws {
        let inputPath = "\(config)/\(input)"
        try FileManager.default.createDirectory(
            atPath: (inputPath as NSString).deletingLastPathComponent,
            withIntermediateDirectories: true,
        )
        try #"{"parameters": {"flag": {"valueType": "BOOLEAN"}}}"#
            .write(toFile: inputPath, atomically: true, encoding: .utf8)
        try "input: \"\(input)\"\noutput: \"\(output)\"\n"
            .write(toFile: "\(config)/remote-config-gen.yml", atomically: true, encoding: .utf8)
    }

    private func generate(in config: String, options: GenerateOptions) async throws -> GenerateResult {
        let directory = URL(filePath: config, directoryHint: .isDirectory)
        return try await GenerateRunner(workingDirectory: directory).run(options: options)
    }

    private func canonicalPath(_ url: URL) -> String {
        url.resolvingSymlinksInPath().path(percentEncoded: false)
    }
}
