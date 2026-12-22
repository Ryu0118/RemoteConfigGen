/// Kotlin identifier and string literal rules.
enum KotlinNaming {
    /// Keywords that cannot be used as identifiers without backticks.
    private static let hardKeywords: Set<String> = [
        "as", "break", "class", "continue", "do", "else", "false", "for", "fun", "if", "in",
        "interface", "is", "null", "object", "package", "return", "super", "this", "throw",
        "true", "try", "typealias", "typeof", "val", "var", "when", "while",
    ]

    /// Whether `name` is an ASCII identifier that needs no backticks.
    static func isIdentifier(_ name: String) -> Bool {
        name.wholeMatch(of: /[A-Za-z_][A-Za-z0-9_]*/) != nil && !hardKeywords.contains(name)
    }

    /// Whether every dot-separated part of `name` is an identifier.
    static func isPackageName(_ name: String) -> Bool {
        name.split(separator: ".", omittingEmptySubsequences: false).allSatisfy { isIdentifier(String($0)) }
    }

    /// `newCheckoutFlow` -> `NEW_CHECKOUT_FLOW`, `HTTPServer` -> `HTTP_SERVER`
    ///
    /// Reads the key itself, because the Swift case name has already lost the case of its first letter.
    static func constantName(from key: String, stripPrefix: String?) -> String {
        var key = key
        if let stripPrefix, key.hasPrefix(stripPrefix) {
            key.removeFirst(stripPrefix.count)
        }
        return key.split(separator: "_").map(upperSnakeCase).joined(separator: "_")
    }

    /// A double-quoted literal in which `value` is neither terminated early nor interpolated.
    static func stringLiteral(_ value: String) -> String {
        var escaped = ""
        for scalar in value.unicodeScalars {
            switch scalar {
            case "\\": escaped += "\\\\"
            case "\"": escaped += "\\\""
            case "$": escaped += "\\$"
            case "\n": escaped += "\\n"
            case "\r": escaped += "\\r"
            case "\t": escaped += "\\t"
            default: escaped.unicodeScalars.append(scalar)
            }
        }
        return "\"\(escaped)\""
    }

    private static func upperSnakeCase(_ word: Substring) -> String {
        let characters = Array(word)
        var result = ""
        for (index, character) in characters.enumerated() {
            if index > 0, character.isUppercase, startsWord(characters, at: index) {
                result.append("_")
            }
            result.append(contentsOf: character.uppercased())
        }
        return result
    }

    /// An uppercase letter starts a word after a lowercase letter or digit, or as the last capital
    /// of an acronym that is followed by a lowercase letter.
    private static func startsWord(_ characters: [Character], at index: Int) -> Bool {
        let previous = characters[index - 1]
        if previous.isLowercase || previous.isNumber {
            return true
        }
        let isFollowedByLowercase = index + 1 < characters.count && characters[index + 1].isLowercase
        return previous.isUppercase && isFollowedByLowercase
    }
}
