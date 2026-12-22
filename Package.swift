// swift-tools-version: 6.0
// Only for `swift test`: builds the vault code without the app. The app itself is built by Kit/build.sh.
import PackageDescription

let package = Package(
    name: "ios-gocryptfs-vault",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(url: "https://github.com/apple/swift-crypto.git", "3.0.0"..<"4.0.0"),
    ],
    targets: [
        .target(
            name: "vault",
            dependencies: [
                .product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux])),
                .product(name: "_CryptoExtras", package: "swift-crypto", condition: .when(platforms: [.linux])),
            ],
            path: "Sources/vault"
        ),
        .testTarget(
            name: "vault_tests",
            dependencies: ["vault"],
            path: "Tests/vault_tests",
            resources: [.copy("gocryptfs_vault")]
        ),
    ],
    swiftLanguageModes: [.v5]
)
