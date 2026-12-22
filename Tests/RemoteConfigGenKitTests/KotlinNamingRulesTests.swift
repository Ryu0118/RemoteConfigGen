@testable import RemoteConfigGenKit
import Testing

struct KotlinNamingRulesTests {
    struct NameCase: CustomTestStringConvertible {
        let key: String
        let constant: String
        var prefix: String?

        var testDescription: String {
            "\(key.debugDescription) -> \(constant)"
        }
    }

    struct EscapeCase: CustomTestStringConvertible {
        let prefix: String
        let literalPrefix: String

        var testDescription: String {
            prefix.debugDescription
        }
    }

    /// Fills every default group so that namespace names can clash with each of them.
    private static let allGroups: [String: String?] = [
        "flag": "BOOLEAN",
        "label": "STRING",
        "count": "NUMBER",
        "payload": "JSON",
        "custom_flag": "BOOLEAN",
    ]

    // kills: splitting every capital (`H_T_T_P`), deriving from `hTTPServer`, or missing digit boundaries
    @Test("constant names are UPPER_SNAKE_CASE with the word boundaries of the Swift case", arguments: [
        NameCase(key: "new_checkout_flow_enabled", constant: "NEW_CHECKOUT_FLOW_ENABLED"),
        NameCase(key: "maintenanceMode", constant: "MAINTENANCE_MODE"),
        NameCase(key: "MaintenanceMode", constant: "MAINTENANCE_MODE"),
        NameCase(key: "single", constant: "SINGLE"),
        NameCase(key: "URL", constant: "URL"),
        NameCase(key: "HTTPServer", constant: "HTTP_SERVER"),
        NameCase(key: "parseJSONData", constant: "PARSE_JSON_DATA"),
        NameCase(key: "userID", constant: "USER_ID"),
        NameCase(key: "v2Enabled", constant: "V2_ENABLED"),
        NameCase(key: "v2_enabled", constant: "V2_ENABLED"),
        NameCase(key: "oauth2Token", constant: "OAUTH2_TOKEN"),
        NameCase(key: "HTTP2Server", constant: "HTTP2_SERVER"),
        NameCase(key: "sha256", constant: "SHA256"),
    ])
    func constantNames(testCase: NameCase) async throws {
        let fixture = try GenerationFixture(parameters: [testCase.key: "BOOLEAN"])
        defer { fixture.remove() }

        let source = try await fixture.generateKotlin()

        #expect(source.contains("        \(testCase.constant)(\"\(testCase.key)\"),\n"))
    }

    // kills: validating the raw key instead of the name left after removing the prefix
    @Test("characters removed with the prefix do not have to be identifier characters", arguments: [
        NameCase(key: "custom_primaryAction", constant: "PRIMARY_ACTION", prefix: "custom_"),
        NameCase(key: "exp.newCheckout", constant: "NEW_CHECKOUT", prefix: "exp."),
        NameCase(key: "custom-retry_count", constant: "RETRY_COUNT", prefix: "custom-"),
        NameCase(key: "2024_sale", constant: "SALE", prefix: "2024_"),
        NameCase(key: "\u{5B9F}\u{9A13}_enabled", constant: "ENABLED", prefix: "\u{5B9F}\u{9A13}_"),
    ])
    func prefixIsRemovedBeforeValidation(testCase: NameCase) async throws {
        let fixture = try GenerationFixture(
            parameters: [testCase.key: "BOOLEAN"],
            namespaces: [.init(name: "Custom", keyPrefix: testCase.prefix)],
        )
        defer { fixture.remove() }

        let source = try await fixture.generateKotlin()

        #expect(source.contains("        \(testCase.constant)(\"\(testCase.key)\"),\n"))
    }

    // kills: missing escapes, wrong escape order, and per-Character escaping that misses CRLF
    @Test("keys are escaped as Kotlin string literals", arguments: [
        EscapeCase(prefix: "a\\_", literalPrefix: #"a\\_"#),
        EscapeCase(prefix: "a\"_", literalPrefix: #"a\"_"#),
        EscapeCase(prefix: "a$_", literalPrefix: #"a\$_"#),
        EscapeCase(prefix: "${a}_", literalPrefix: #"\${a}_"#),
        EscapeCase(prefix: "a\n_", literalPrefix: #"a\n_"#),
        EscapeCase(prefix: "a\r_", literalPrefix: #"a\r_"#),
        EscapeCase(prefix: "a\t_", literalPrefix: #"a\t_"#),
        EscapeCase(prefix: "a\r\n_", literalPrefix: #"a\r\n_"#),
        EscapeCase(prefix: "a\\\"\\$_", literalPrefix: #"a\\\"\\\$_"#),
    ])
    func escaping(testCase: EscapeCase) async throws {
        let fixture = try GenerationFixture(
            parameters: ["\(testCase.prefix)enabled": "BOOLEAN"],
            namespaces: [.init(name: "Custom", keyPrefix: testCase.prefix)],
        )
        defer { fixture.remove() }

        let source = try await fixture.generateKotlin()

        #expect(source.contains("        ENABLED(\"\(testCase.literalPrefix)enabled\"),\n"))
    }

    // kills: sanitising bad characters instead of failing, or accepting non-ASCII letters and digits
    @Test("keys that cannot form an ASCII identifier are rejected", arguments: [
        "2fa", "2_factor", "new-checkout", "new.checkout", "has space", "flag!", "a$b",
        "\u{30E1}\u{30F3}\u{30C6}", "caf\u{e9}", "\u{FF41}\u{FF42}\u{FF43}",
    ])
    func invalidConstantName(key: String) async throws {
        let fixture = try GenerationFixture(parameters: [key: "BOOLEAN"])
        defer { fixture.remove() }

        let reason = try await fixture.invalidKotlinNameReason()

        #expect(reason.contains(key))
    }

    // kills: emitting an empty or digit-leading constant once the prefix is removed
    @Test("an empty or digit-leading name after the prefix is rejected", arguments: ["custom_", "custom_2fa"])
    func invalidNameAfterPrefix(key: String) async throws {
        let fixture = try GenerationFixture(
            parameters: [key: "BOOLEAN"],
            namespaces: [.init(name: "Custom", keyPrefix: "custom_")],
        )
        defer { fixture.remove() }

        let reason = try await fixture.invalidKotlinNameReason()

        #expect(reason.contains(key))
    }

    // kills: validating only template parameters
    @Test("additional keys are validated too")
    func invalidAdditionalKey() async throws {
        let fixture = try GenerationFixture(
            parameters: ["custom_ok": "BOOLEAN"],
            namespaces: [.init(name: "Custom", keyPrefix: "custom_", additionalKeys: ["custom_new-item"])],
        )
        defer { fixture.remove() }

        let reason = try await fixture.invalidKotlinNameReason()

        #expect(reason.contains("custom_new-item"))
    }

    // kills: detecting collisions on Swift case names (`hTTPServer` and `httpServer` differ) or not at all
    @Test("two keys with the same constant name in one enum are rejected", arguments: [
        ("foo_bar", "fooBar"),
        ("v2_enabled", "v2Enabled"),
        ("HTTPServer", "httpServer"),
        ("maintenance_mode", "MaintenanceMode"),
    ])
    func constantCollision(first: String, second: String) async throws {
        let fixture = try GenerationFixture(parameters: [first: "BOOLEAN", second: "BOOLEAN"])
        defer { fixture.remove() }

        let reason = try await fixture.invalidKotlinNameReason()

        #expect(reason.contains(first) || reason.contains(second))
    }

    // kills: checking collisions before additional keys are merged into the namespace
    @Test("a template key and an additional key cannot share a constant name")
    func collisionWithAdditionalKey() async throws {
        let fixture = try GenerationFixture(
            parameters: ["custom_foo_bar": "BOOLEAN"],
            namespaces: [.init(name: "Custom", keyPrefix: "custom_", additionalKeys: ["custom_fooBar"])],
        )
        defer { fixture.remove() }

        let reason = try await fixture.invalidKotlinNameReason()

        #expect(reason.contains("custom_foo_bar") || reason.contains("custom_fooBar"))
    }

    // kills: collision detection that ignores word boundaries
    @Test("names differing only by a word boundary do not collide")
    func wordBoundaryIsNotACollision() async throws {
        let fixture = try GenerationFixture(parameters: ["foobar": "BOOLEAN", "fooBar": "BOOLEAN"])
        defer { fixture.remove() }

        let source = try await fixture.generateKotlin()

        #expect(source.contains("        FOO_BAR(\"fooBar\"),\n        FOOBAR(\"foobar\"),\n"))
    }

    // kills: collision detection shared across enums
    @Test("the same constant name may appear in different enums")
    func sameNameInDifferentEnums() async throws {
        let fixture = try GenerationFixture(
            parameters: ["foo_bar": "BOOLEAN", "fooBar": "STRING", "custom_fooBar": "BOOLEAN"],
            namespaces: [.init(name: "Custom", keyPrefix: "custom_")],
        )
        defer { fixture.remove() }

        let source = try await fixture.generateKotlin()

        #expect(source.contains("FOO_BAR(\"foo_bar\"),"))
        #expect(source.contains("FOO_BAR(\"fooBar\"),"))
        #expect(source.contains("FOO_BAR(\"custom_fooBar\"),"))
    }

    // kills: missing identifier, keyword, `String` shadowing, or case-insensitive default group checks
    @Test("namespace names that break the generated Kotlin are rejected", arguments: [
        "my-flags", "1st", "two words", "a.b", "\u{8A2D}\u{5B9A}",
        "object", "class", "val", "fun", "in", "true", "null", "typeof",
        "String",
        "BooleanKeys", "booleankeys", "STRINGKEYS", "numberKeys", "JSONKeys", "JsonKeys",
    ])
    func invalidNamespaceName(name: String) async throws {
        let fixture = try GenerationFixture(
            parameters: Self.allGroups,
            namespaces: [.init(name: name, keyPrefix: "custom_")],
        )
        defer { fixture.remove() }

        let reason = try await fixture.invalidKotlinNameReason()

        #expect(reason.contains(name))
    }

    // kills: treating an empty name as valid
    @Test("an empty namespace name is rejected")
    func emptyNamespaceName() async throws {
        let fixture = try GenerationFixture(
            parameters: Self.allGroups,
            namespaces: [.init(name: "", keyPrefix: "custom_")],
        )
        defer { fixture.remove() }

        _ = try await fixture.invalidKotlinNameReason()
    }

    // kills: comparing namespaces with each other case-sensitively
    @Test("namespaces differing only by case are rejected")
    func namespacesDifferingByCase() async throws {
        let fixture = try GenerationFixture(
            parameters: ["a_flag": "BOOLEAN", "b_flag": "BOOLEAN"],
            namespaces: [
                .init(name: "Custom", keyPrefix: "a_"),
                .init(name: "custom", keyPrefix: "b_"),
            ],
        )
        defer { fixture.remove() }

        let reason = try await fixture.invalidKotlinNameReason()

        #expect(reason.lowercased().contains("custom"))
    }

    // kills: accepting a name made only of underscores, which Kotlin reserves
    @Test("a namespace named only with underscores is rejected", arguments: ["_", "__"])
    func underscoreOnlyNamespace(name: String) async throws {
        let fixture = try GenerationFixture(
            parameters: Self.allGroups,
            namespaces: [.init(name: name, keyPrefix: "custom_")],
        )
        defer { fixture.remove() }

        let reason = try await fixture.invalidKotlinNameReason()

        #expect(reason.contains(name))
    }

    // kills: rejecting any name that merely starts with an underscore
    @Test("underscores next to other characters are accepted", arguments: ["_a", "__1"])
    func namespaceWithUnderscoresAndOtherCharacters(name: String) async throws {
        let fixture = try GenerationFixture(
            parameters: Self.allGroups,
            namespaces: [.init(name: name, keyPrefix: "custom_")],
        )
        defer { fixture.remove() }

        let source = try await fixture.generateKotlin()

        #expect(source.contains("public enum class \(name)(public val key: String) {"))
    }

    // kills: rejecting soft keywords or other letter case, or comparing `String` case-insensitively
    @Test("harmless namespace names are accepted", arguments: [
        "string", "Object", "data", "enum", "_Internal", "Strings", "Boolean",
    ])
    func validNamespaceName(name: String) async throws {
        let fixture = try GenerationFixture(
            parameters: Self.allGroups,
            namespaces: [.init(name: name, keyPrefix: "custom_")],
        )
        defer { fixture.remove() }

        let source = try await fixture.generateKotlin()

        #expect(source.contains("public enum class \(name)(public val key: String) {"))
    }
}
