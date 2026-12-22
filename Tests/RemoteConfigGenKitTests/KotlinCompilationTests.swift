@testable import RemoteConfigGenKit
import Testing

struct KotlinCompilationTests {
    // kills: output that looks right as text but is rejected by the compiler
    @Test(
        "the generated Kotlin compiles",
        .enabled(if: KotlinCompiler.isAvailable, "kotlinc is not runnable"),
        .timeLimit(.minutes(5)),
    )
    func generatedSourceCompiles() async throws {
        let escapedPrefix = "q\\\"$x_${y}\r\n\t_"
        let fixture = try GenerationFixture(
            parameters: [
                "object": "BOOLEAN",
                "val": "BOOLEAN",
                "key": "BOOLEAN",
                "name": "BOOLEAN",
                "ordinal": "BOOLEAN",
                "fun": "STRING",
                "class": "NUMBER",
                "in": "JSON",
                "data_flag": "BOOLEAN",
                "\(escapedPrefix)enabled": "STRING",
            ],
            namespaces: [
                .init(name: "data", keyPrefix: "data_", additionalKeys: ["data_is"]),
                .init(name: "Escaped", keyPrefix: escapedPrefix),
            ],
        )
        defer { fixture.remove() }
        try await fixture.run(
            GenerateOptions(language: .kotlin(package: "com.example.data"), output: "Keys.kt"),
        )

        let result = try KotlinCompiler.run([
            fixture.url("Keys.kt").path,
            "-d",
            fixture.url("classes").path,
        ])

        #expect(result.status == 0, "\(result.log)")
    }
}
