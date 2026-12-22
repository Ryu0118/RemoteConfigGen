@testable import RemoteConfigGenKit

/// A fixture whose ordering differs between raw keys, constant names, and declaration order.
enum GoldenFixtures {
    static let parameterCount = 15

    static func mixed() throws -> GenerationFixture {
        try GenerationFixture(
            parameters: [
                "show_ads": "BOOLEAN",
                "showZoom": "BOOLEAN",
                "maintenanceMode": "BOOLEAN",
                "v2Enabled": "BOOLEAN",
                "theme": "PARAMETER_VALUE_TYPE_UNSPECIFIED",
                "darker": String?.none,
                "dark_mode": "STRING",
                "HTTPServer": "STRING",
                "maxUploadSizeMb": "NUMBER",
                "http2Port": "NUMBER",
                "parseJSONData": "JSON",
                "blocked_words": "JSON",
                "zulu_userID": "BOOLEAN",
                "zulu_object": "BOOLEAN",
                "alpha_retryCount": "NUMBER",
            ],
            namespaces: [
                .init(name: "Zulu", keyPrefix: "zulu_", additionalKeys: ["zulu_apple"]),
                .init(name: "Alpha", keyPrefix: "alpha_", additionalKeys: ["alpha_max", "alpha_backoff"]),
            ],
        )
    }
}
