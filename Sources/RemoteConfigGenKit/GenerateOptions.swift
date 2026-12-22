/// Language of the generated key enums.
public enum OutputLanguage: Equatable, Sendable {
    /// Swift enums with `String` raw values.
    case swift
    /// Kotlin enum classes declared in `package`.
    case kotlin(package: String)
}

/// Options of a single `generate` run that are not part of `remote-config-gen.yml`.
public struct GenerateOptions: Equatable, Sendable {
    /// Language of the generated file.
    public var language: OutputLanguage
    /// Overrides `output` of `remote-config-gen.yml`. Relative paths are resolved against the
    /// config directory; absolute paths are used as is.
    public var output: String?

    public init(language: OutputLanguage = .swift, output: String? = nil) {
        self.language = language
        self.output = output
    }

    /// Validates raw command-line values.
    public init(language: String, kotlinPackage: String?, output: String?) throws {
        switch language {
        case "swift":
            guard kotlinPackage == nil else {
                throw RemoteConfigGenError.invalidOptions(reason: "--kotlin-package requires --language kotlin.")
            }
            self.init(language: .swift, output: output)
        case "kotlin":
            guard let kotlinPackage else {
                throw RemoteConfigGenError.invalidOptions(reason: "--language kotlin requires --kotlin-package.")
            }
            self.init(language: .kotlin(package: kotlinPackage), output: output)
        default:
            throw RemoteConfigGenError.invalidOptions(
                reason: "--language must be swift or kotlin, but was \"\(language)\".",
            )
        }
        try validate()
    }

    /// Kotlin requires `output` because the `output` of `remote-config-gen.yml` is the Swift file.
    func validate() throws {
        guard case let .kotlin(package) = language else { return }
        guard KotlinNaming.isPackageName(package) else {
            throw RemoteConfigGenError.invalidOptions(reason: "\"\(package)\" is not a valid Kotlin package name.")
        }
        guard let output, !output.isEmpty else {
            throw RemoteConfigGenError.invalidOptions(
                reason: "Kotlin requires --output, because `output` in remote-config-gen.yml is the Swift file.",
            )
        }
    }
}
