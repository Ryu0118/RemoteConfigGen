@testable import RemoteConfigGenKit
import Testing

struct GenerateOptionsTests {
    /// https://kotlinlang.org/docs/keyword-reference.html#hard-keywords (identifier-shaped entries)
    private static let hardKeywords = [
        "as", "break", "class", "continue", "do", "else", "false", "for", "fun", "if", "in", "interface",
        "is", "null", "object", "package", "return", "super", "this", "throw", "true", "try", "typealias",
        "typeof", "val", "var", "when", "while",
    ]

    private func expectInvalidOptions(
        language: String,
        kotlinPackage: String?,
        output: String?,
        sourceLocation: SourceLocation = #_sourceLocation,
    ) {
        let error = #expect(throws: RemoteConfigGenError.self, sourceLocation: sourceLocation) {
            try GenerateOptions(language: language, kotlinPackage: kotlinPackage, output: output)
        }
        guard let error else { return }
        guard case .invalidOptions = error else {
            Issue.record("expected invalidOptions, got \(error)", sourceLocation: sourceLocation)
            return
        }
    }

    // kills: a default language other than Swift, or a default output override
    @Test("the default options are Swift with no output override")
    func defaults() {
        let options = GenerateOptions()

        #expect(options.language == .swift)
        #expect(options.output == nil)
    }

    // kills: the raw initializer dropping the output override or requiring it for Swift
    @Test("valid raw Swift values are accepted", arguments: [nil, "Generated/Keys.swift"])
    func validSwiftValues(output: String?) throws {
        let options = try GenerateOptions(language: "swift", kotlinPackage: nil, output: output)

        #expect(options == GenerateOptions(language: .swift, output: output))
    }

    // kills: over-rejecting soft keywords, keyword substrings, other letter case, digits or underscores
    @Test("valid Kotlin packages are accepted and kept verbatim", arguments: [
        "app",
        "com.example.remoteconfig",
        "_internal.v2",
        "com.Example_1",
        "com.example.data",
        "com.example.enum.open.by.get",
        "com.In.Object",
        "com.example.inner.classes",
        "com._",
    ])
    func validPackages(package: String) throws {
        let options = try GenerateOptions(language: "kotlin", kotlinPackage: package, output: "Keys.kt")

        #expect(options == GenerateOptions(language: .kotlin(package: package), output: "Keys.kt"))
    }

    // kills: case-insensitive or trimming language parsing, or falling back to Swift for unknown values
    @Test("languages other than swift and kotlin are rejected", arguments: [
        "", "Swift", "Kotlin", "KOTLIN", "kt", "java", " kotlin", "kotlin\n",
    ])
    func unknownLanguage(language: String) {
        expectInvalidOptions(language: language, kotlinPackage: nil, output: "Keys.kt")
        expectInvalidOptions(language: language, kotlinPackage: "com.example", output: "Keys.kt")
    }

    // kills: Kotlin generation falling back to the yml output, which is the Swift file
    @Test("Kotlin requires both the package and the output", arguments: [
        (String?.none, String?.some("Keys.kt")),
        (String?.some("com.example"), String?.none),
        (String?.none, String?.none),
    ])
    func kotlinRequiresPackageAndOutput(kotlinPackage: String?, output: String?) {
        expectInvalidOptions(language: "kotlin", kotlinPackage: kotlinPackage, output: output)
    }

    // kills: silently ignoring a Kotlin package passed for Swift
    @Test("Swift rejects a Kotlin package", arguments: ["com.example", ""])
    func swiftRejectsKotlinPackage(kotlinPackage: String) {
        expectInvalidOptions(language: "swift", kotlinPackage: kotlinPackage, output: nil)
        expectInvalidOptions(language: "swift", kotlinPackage: kotlinPackage, output: "Keys.swift")
    }

    // kills: empty-segment splitting, Unicode letter checks, trimming, and `$` matching before a newline
    @Test("malformed Kotlin packages are rejected", arguments: [
        "", ".", "com.", ".com", "com..example",
        "1com", "com.1example", "com.exa-mple", "com.exa mple", "com/example", "com.*", "com.a$b",
        " com.example", "com.example ", "com.example\n",
        "com.ex\u{e4}mple", "com.\u{4F8B}", "com.\u{FF41}pp", "com.`in`",
    ])
    func malformedPackage(package: String) {
        expectInvalidOptions(language: "kotlin", kotlinPackage: package, output: "Keys.kt")
    }

    // kills: an incomplete hard keyword list, or checking only the first or last segment
    @Test("hard keywords are rejected in any package segment", arguments: hardKeywords)
    func hardKeywordPackage(keyword: String) {
        for package in [keyword, "com.\(keyword).app", "com.example.\(keyword)"] {
            expectInvalidOptions(language: "kotlin", kotlinPackage: package, output: "Keys.kt")
        }
    }
}
