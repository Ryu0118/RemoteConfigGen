import FileManagerProtocol
import Foundation

/// Performs the `generate` command: load the config, parse the template, partition keys,
/// generate code, and write the file, in that order.
public struct GenerateRunner: Sendable {
    private let workingDirectory: URL
    private let fileManager: any FileManagerProtocol
    private let configLoader: ConfigLoader
    private let templateLoader: RemoteConfigTemplateLoader
    private let typeMapper = TypeMapper()

    public init(workingDirectory: URL, fileManager: some FileManagerProtocol = FileManager.default) {
        self.workingDirectory = workingDirectory
        self.fileManager = fileManager
        configLoader = ConfigLoader(fileManager: fileManager)
        templateLoader = RemoteConfigTemplateLoader(fileManager: fileManager)
    }

    /// Runs the full sequence from loading `remote-config-gen.yml` through writing the output file.
    public func run(options: GenerateOptions = GenerateOptions()) async throws -> GenerateResult {
        try options.validate()
        let config = try configLoader.load(from: workingDirectory)
        let templatePath = workingDirectory.appending(path: config.input)
        let template = try templateLoader.load(from: templatePath)
        let parameters = template.parameters
            .map { key, parameter in
                Parameter(
                    key: key,
                    valueType: typeMapper.normalizedValueType(for: parameter.valueType),
                )
            }
            .sorted { $0.key < $1.key }

        let partition = try partition(parameters: parameters, namespaces: config.additionalNamespaces)
        let source = try source(
            language: options.language,
            defaults: defaultDefinitions(from: partition.defaultParameters),
            additionalNamespaces: partition.additionalNamespaces,
        )

        let destination = destination(configuredOutput: config.output, override: options.output)
        try fileManager.createDirectory(
            at: destination.deletingLastPathComponent(),
            withIntermediateDirectories: true,
        )
        let path = destination.path(percentEncoded: false)
        guard fileManager.createFile(atPath: path, contents: Data(source.utf8)) else {
            throw RemoteConfigGenError.writeFailed(path: destination)
        }

        return GenerateResult(parameterCount: template.parameters.count, writtenFiles: [destination])
    }

    private func source(
        language: OutputLanguage,
        defaults: [EnumSourceBuilder.Definition],
        additionalNamespaces: [EnumSourceBuilder.Definition],
    ) throws -> String {
        switch language {
        case .swift:
            EnumSourceBuilder.build(defaults: defaults, additionalNamespaces: additionalNamespaces)
        case let .kotlin(package):
            try KotlinSourceBuilder.build(package: package, definitions: defaults + additionalNamespaces)
        }
    }

    /// Only the command-line override can be absolute. `output` in the configuration has always been
    /// relative to the config directory, even with a leading slash.
    private func destination(configuredOutput: String, override: String?) -> URL {
        guard let override else { return workingDirectory.appending(path: configuredOutput) }
        return override.hasPrefix("/") ? URL(filePath: override) : workingDirectory.appending(path: override)
    }

    private func partition(
        parameters: [Parameter],
        namespaces: [String: GeneratorConfig.NamespaceConfig],
    ) throws -> Partition {
        var remainingKeys = Set(parameters.map(\.key))
        var emittedKeys = Set<String>()
        var additionalDefinitions: [EnumSourceBuilder.Definition] = []

        for (namespace, config) in namespaces.sorted(by: { $0.key < $1.key }) {
            let matchingParameters = parameters.filter { parameter in
                matchesKeyPrefix(parameter.key, keyPrefix: config.keyPrefix)
            }
            guard !matchingParameters.isEmpty else {
                throw RemoteConfigGenError.additionalNamespaceHasNoMatchingKeys(
                    namespace: namespace,
                    keyPrefix: config.keyPrefix,
                )
            }
            guard Set(matchingParameters.map(\.valueType)).count == 1 else {
                throw RemoteConfigGenError.additionalNamespaceHasMixedValueTypes(namespace: namespace)
            }

            for parameter in matchingParameters {
                guard remainingKeys.remove(parameter.key) != nil else {
                    throw RemoteConfigGenError.additionalNamespaceOverlaps(namespace: namespace, key: parameter.key)
                }
                emittedKeys.insert(parameter.key)
            }

            var keys = matchingParameters.map(\.key)
            for additionalKey in config.additionalKeys {
                guard !parameters.contains(where: { $0.key == additionalKey }) else {
                    throw RemoteConfigGenError.duplicateAdditionalKey(key: additionalKey)
                }
                guard emittedKeys.insert(additionalKey).inserted else {
                    throw RemoteConfigGenError.additionalNamespaceOverlaps(namespace: namespace, key: additionalKey)
                }
                keys.append(additionalKey)
            }

            let cases = keys
                .sorted()
                .map { key in
                    EnumSourceBuilder.Case(
                        name: IdentifierNaming.camelCase(from: key, stripPrefix: config.keyPrefix),
                        rawValue: key,
                        keyPrefix: config.keyPrefix,
                    )
                }
            additionalDefinitions.append(.init(name: namespace, cases: cases))
        }

        let defaultParameters = parameters.filter { remainingKeys.contains($0.key) }
        return Partition(
            defaultParameters: defaultParameters,
            additionalNamespaces: additionalDefinitions,
        )
    }

    private func defaultDefinitions(from parameters: [Parameter]) -> [EnumSourceBuilder.Definition] {
        KeyGroup.allCases.compactMap { group in
            let cases = parameters
                .filter { $0.valueType == group.valueType }
                .map { parameter in
                    EnumSourceBuilder.Case(
                        name: IdentifierNaming.camelCase(from: parameter.key),
                        rawValue: parameter.key,
                        keyPrefix: nil,
                    )
                }
            guard !cases.isEmpty else { return nil }
            return .init(name: group.enumName, cases: cases)
        }
    }

    private func matchesKeyPrefix(_ key: String, keyPrefix: String?) -> Bool {
        guard let keyPrefix else { return true }
        return key.hasPrefix(keyPrefix)
    }
}

private extension GenerateRunner {
    struct Parameter: Sendable {
        let key: String
        let valueType: RemoteConfigValueType
    }

    struct Partition {
        let defaultParameters: [Parameter]
        let additionalNamespaces: [EnumSourceBuilder.Definition]
    }

    enum KeyGroup: CaseIterable {
        case boolean
        case string
        case number
        case json

        var valueType: RemoteConfigValueType {
            switch self {
            case .boolean: .boolean
            case .string: .string
            case .number: .number
            case .json: .json
            }
        }

        var enumName: String {
            switch self {
            case .boolean: "BooleanKeys"
            case .string: "StringKeys"
            case .number: "NumberKeys"
            case .json: "JSONKeys"
            }
        }
    }
}

/// Result of `GenerateRunner.run()`, including the template parameter count and written files.
public struct GenerateResult: Equatable, Sendable {
    /// Number of parameters in the Remote Config template.
    public let parameterCount: Int
    /// URLs of the generated files that were actually written.
    public let writtenFiles: [URL]
}
