import Foundation

/// Runs the `kotlinc` found on `PATH`.
enum KotlinCompiler {
    /// A version manager shim can be on `PATH` without a usable compiler behind it, so this runs it.
    static let isAvailable = (try? run(["-version"]).status) == 0

    static func run(_ arguments: [String]) throws -> (status: Int32, log: String) {
        let logFile = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).log")
        try Data().write(to: logFile)
        defer { try? FileManager.default.removeItem(at: logFile) }
        let handle = try FileHandle(forWritingTo: logFile)

        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/env")
        process.arguments = ["kotlinc"] + arguments
        process.currentDirectoryURL = FileManager.default.temporaryDirectory
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        process.waitUntilExit()
        try handle.close()

        return try (process.terminationStatus, String(contentsOf: logFile, encoding: .utf8))
    }
}
