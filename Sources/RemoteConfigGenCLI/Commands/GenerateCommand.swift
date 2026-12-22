import ArgumentParser
import FileManagerProtocol
import Foundation
import Logging
import RemoteConfigGenKit

extension RemoteConfigGenCommand {
    struct GenerateCommand: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "generate",
            abstract: "Read remote-config-gen.yml in the current directory and generate Swift or Kotlin bindings.",
        )

        @Option(name: .long, help: "Directory containing remote-config-gen.yml. Defaults to the current directory.")
        var configDirectory: String?

        @Option(name: .long, help: "Output language: swift or kotlin.")
        var language: String = "swift"

        @Option(name: .long, help: "Kotlin package of the generated file, e.g. com.example.config (Kotlin only).")
        var kotlinPackage: String?

        @Option(name: .long, help: "Overrides `output` of remote-config-gen.yml. Required for Kotlin.")
        var output: String?

        func run() async throws {
            let options = try GenerateOptions(language: language, kotlinPackage: kotlinPackage, output: output)
            let logger = Logger(label: "com.ryu0118.remoteconfiggen")
            let fileManager: any FileManagerProtocol = FileManager.default
            let workingDirectory = URL(filePath: configDirectory ?? fileManager.currentDirectoryPath)
            let result = try await GenerateRunner(workingDirectory: workingDirectory, fileManager: fileManager)
                .run(options: options)

            if result.writtenFiles.isEmpty {
                let message = "Read \(result.parameterCount) parameter(s) from the Remote Config template, "
                    + "but generated no files."
                logger.warning("\(message)")
            } else {
                for file in result.writtenFiles {
                    logger.info("Generated \(file.path(percentEncoded: false))")
                }
            }
        }
    }
}
