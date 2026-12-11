// swift-tools-version:6.4

import PackageDescription

let upcomingFeatures: [SwiftSetting] = [
  .enableUpcomingFeature("ExistentialAny"),
  .enableUpcomingFeature("InternalImportsByDefault"),
  .enableUpcomingFeature("MemberImportVisibility"),
  .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
  .enableUpcomingFeature("InferIsolatedConformances"),
]

let package = Package(
  name: "PasskeyServer",
  platforms: [.macOS(.v15)],
  products: [
    .executable(name: "passkey-server", targets: ["App"]),
    .library(name: "Domain", targets: ["Domain"]),
    .library(name: "Application", targets: ["Application"]),
    .library(name: "DataSource", targets: ["DataSource"]),
    .library(name: "Infrastructure", targets: ["Infrastructure"]),
    .library(name: "Presentation", targets: ["Presentation"]),
  ],
  dependencies: [
    .package(url: "https://github.com/hummingbird-project/hummingbird.git", exact: "2.29.0"),
    .package(
      url: "https://github.com/kantacky/swift-webauthn.git", branch: "kantacky/support-eddsa"),
    .package(url: "https://github.com/swift-server/async-http-client.git", exact: "1.37.1"),
    .package(url: "https://github.com/apple/swift-crypto.git", exact: "5.2.0"),
    .package(url: "https://github.com/apple/swift-log.git", exact: "1.18.0"),
    .package(url: "https://github.com/apple/swift-nio.git", exact: "2.106.0"),
    .package(url: "https://github.com/apple/swift-http-types.git", exact: "1.8.0"),
    .package(url: "https://github.com/apple/swift-openapi-generator.git", exact: "1.14.4"),
    .package(url: "https://github.com/apple/swift-openapi-runtime.git", exact: "1.13.4"),
    .package(url: "https://github.com/swift-server/swift-openapi-hummingbird.git", exact: "2.0.1"),
  ],
  // 依存の向き: Presentation → Application → Domain ← Infrastructure → DataSource
  // App が全体を組み立てる。
  targets: [
    .executableTarget(
      name: "App",
      dependencies: [
        "Application", "DataSource", "Domain", "Infrastructure", "Presentation",
        .product(name: "Hummingbird", package: "hummingbird"),
        .product(name: "Logging", package: "swift-log"),
      ],
      swiftSettings: upcomingFeatures
    ),
    // エンティティと、外側が実装するリポジトリ・ゲートウェイの protocol。外部ライブラリに依存しない
    .target(
      name: "Domain",
      swiftSettings: upcomingFeatures
    ),
    // ユースケース
    .target(
      name: "Application",
      dependencies: [
        "Domain",
        .product(name: "Crypto", package: "swift-crypto"),
        .product(name: "Logging", package: "swift-log"),
        .product(name: "WebAuthn", package: "swift-webauthn"),
      ],
      swiftSettings: upcomingFeatures
    ),
    // D1・メール送信の HTTP クライアントと同梱データ
    .target(
      name: "DataSource",
      dependencies: [
        "Domain",
        .product(name: "AsyncHTTPClient", package: "async-http-client"),
        .product(name: "NIOCore", package: "swift-nio"),
        .product(name: "NIOHTTP1", package: "swift-nio"),
      ],
      resources: [.copy("AAGUID/Resources/aaguid.json")],
      swiftSettings: upcomingFeatures
    ),
    // Domain の protocol の実装
    .target(
      name: "Infrastructure",
      dependencies: [
        "DataSource", "Domain",
        .product(name: "Logging", package: "swift-log"),
      ],
      swiftSettings: upcomingFeatures
    ),
    // HTTP API（OpenAPI から生成したハンドラ）
    .target(
      name: "Presentation",
      dependencies: [
        "Application", "Domain",
        .product(name: "Hummingbird", package: "hummingbird"),
        .product(name: "HTTPTypes", package: "swift-http-types"),
        .product(name: "Logging", package: "swift-log"),
        .product(name: "NIOCore", package: "swift-nio"),
        .product(name: "OpenAPIHummingbird", package: "swift-openapi-hummingbird"),
        .product(name: "OpenAPIRuntime", package: "swift-openapi-runtime"),
        .product(name: "WebAuthn", package: "swift-webauthn"),
      ],
      swiftSettings: upcomingFeatures,
      plugins: [.plugin(name: "OpenAPIGenerator", package: "swift-openapi-generator")]
    ),
    // テスト用のフェイク（ソフトウェア認証器・時計・メール受信箱）
    .target(
      name: "TestSupport",
      dependencies: [
        "Application", "DataSource", "Domain", "Infrastructure", "Presentation",
        .product(name: "Crypto", package: "swift-crypto"),
        .product(name: "HummingbirdTesting", package: "hummingbird"),
        .product(name: "Logging", package: "swift-log"),
        .product(name: "WebAuthn", package: "swift-webauthn"),
      ],
      path: "Tests/TestSupport",
      swiftSettings: upcomingFeatures
    ),
    .testTarget(
      name: "DomainTests",
      dependencies: ["Domain"],
      swiftSettings: upcomingFeatures
    ),
    .testTarget(
      name: "ApplicationTests",
      dependencies: [
        "Application", "Domain", "Infrastructure", "TestSupport",
        .product(name: "WebAuthn", package: "swift-webauthn"),
      ],
      swiftSettings: upcomingFeatures
    ),
    .testTarget(
      name: "DataSourceTests",
      dependencies: ["DataSource", "Domain"],
      swiftSettings: upcomingFeatures
    ),
    .testTarget(
      name: "InfrastructureTests",
      dependencies: [
        "Application", "DataSource", "Domain", "Infrastructure", "TestSupport",
        .product(name: "Logging", package: "swift-log"),
      ],
      swiftSettings: upcomingFeatures
    ),
    .testTarget(
      name: "PresentationTests",
      dependencies: [
        "Application", "Domain", "Infrastructure", "Presentation", "TestSupport",
        .product(name: "HummingbirdTesting", package: "hummingbird"),
      ],
      swiftSettings: upcomingFeatures
    ),
    .testTarget(
      name: "IntegrationTests",
      dependencies: [
        "Application", "DataSource", "Domain", "Infrastructure", "Presentation", "TestSupport",
        .product(name: "HummingbirdTesting", package: "hummingbird"),
      ],
      swiftSettings: upcomingFeatures
    ),
  ]
)
