import Foundation
@testable import RemoteConfigGenKit
import Testing

/// A throwaway config directory holding `remote-config-gen.yml` and a Remote Config template.
struct GenerationFixture {
    struct Namespace {
        let name: String
        var keyPrefix: String?
        var additionalKeys: [String] = []
    }

    static let ymlOutput = "Generated/RemoteConfigKeys.swift"
    static let kotlinOutput = "Generated/RemoteConfigKeys.kt"
    static let kotlinOptions = GenerateOptions(
        language: .kotlin(package: "com.example.remoteconfig"),
        output: kotlinOutput,
    )

    let directory: URL

    /// - Parameter parameters: Remote Config key to `valueType`. A `nil` type omits the field.
    init(parameters: [String: String?], namespaces: [Namespace] = []) throws {
        directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try write(Self.config(namespaces: namespaces), to: "remote-config-gen.yml")
        try write(Self.template(parameters: parameters), to: "remoteconfig.json")
    }

    /// A JSON string literal is also a valid YAML double-quoted scalar.
    private static func quoted(_ text: String) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        return try #require(String(bytes: encoder.encode(text), encoding: .utf8))
    }

    private static func config(namespaces: [Namespace]) throws -> String {
        var lines = [
            "input: \"remoteconfig.json\"",
            "output: \"\(ymlOutput)\"",
        ]
        if !namespaces.isEmpty {
            lines.append("additional_namespaces:")
        }
        for namespace in namespaces {
            try lines.append("  \(quoted(namespace.name)):")
            if let keyPrefix = namespace.keyPrefix {
                try lines.append("    key_prefix: \(quoted(keyPrefix))")
            }
            let keys = try namespace.additionalKeys.map(quoted).joined(separator: ", ")
            lines.append("    additional_keys: [\(keys)]")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func template(parameters: [String: String?]) throws -> String {
        let entries = parameters.mapValues { valueType in
            valueType.map { ["valueType": $0] } ?? [:]
        }
        let data = try JSONSerialization.data(withJSONObject: ["parameters": entries])
        return try #require(String(bytes: data, encoding: .utf8))
    }

    func url(_ relativePath: String) -> URL {
        directory.appending(path: relativePath)
    }

    func write(_ text: String, to relativePath: String) throws {
        let file = url(relativePath)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true,
        )
        try text.write(to: file, atomically: true, encoding: .utf8)
    }

    func read(_ relativePath: String) throws -> String {
        try String(contentsOf: url(relativePath), encoding: .utf8)
    }

    func exists(_ relativePath: String) -> Bool {
        FileManager.default.fileExists(atPath: url(relativePath).path)
    }

    @discardableResult
    func run(_ options: GenerateOptions = GenerateOptions()) async throws -> GenerateResult {
        try await GenerateRunner(workingDirectory: directory).run(options: options)
    }

    func generateKotlin() async throws -> String {
        try await run(Self.kotlinOptions)
        return try read(Self.kotlinOutput)
    }

    /// Runs Kotlin generation, requires it to fail with `invalidKotlinName`, and returns the reason.
    func invalidKotlinNameReason() async throws -> String {
        let error = try await #require(throws: RemoteConfigGenError.self) {
            try await run(Self.kotlinOptions)
        }
        guard case let .invalidKotlinName(reason) = error else {
            Issue.record("expected invalidKotlinName, got \(error)")
            return ""
        }
        return reason
    }

    func remove() {
        try? FileManager.default.removeItem(at: directory)
    }
}
