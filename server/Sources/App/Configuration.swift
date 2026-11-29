import Core
public import Foundation

struct ServerConfiguration: Sendable {
    var auth: AuthConfiguration
    var host: String
    var port: Int
    /// Endpoint intercepted by the Worker and forwarded to the D1 binding.
    var d1Endpoint: String
    /// Endpoint intercepted by the Worker and forwarded to the `send_email` binding. `nil` drops mail.
    var mailEndpoint: String?

    static func load(environment: [String: String] = ProcessInfo.processInfo.environment) throws -> ServerConfiguration {
        let rpID = environment["RP_ID"] ?? "localhost"
        let origin = environment["ORIGIN"] ?? "https://\(rpID)"
        let mailEndpoint = environment["MAIL_ENDPOINT"].flatMap { $0.isEmpty ? nil : $0 }
        return ServerConfiguration(
            auth: AuthConfiguration(rpID: rpID, origin: origin),
            host: environment["HOST"] ?? "0.0.0.0",
            port: Int(environment["PORT"] ?? "8080") ?? 8080,
            d1Endpoint: environment["D1_ENDPOINT"] ?? "http://d1.internal/batch",
            mailEndpoint: mailEndpoint
        )
    }
}
