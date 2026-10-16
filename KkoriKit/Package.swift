// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "KkoriKit",
    defaultLocalization: "ko",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "KkoriDomain", targets: ["KkoriDomain"]),
        .library(name: "KkoriPersistence", targets: ["KkoriPersistence"]),
    ],
    targets: [
        .target(name: "KkoriDomain"),
        .target(name: "KkoriPersistence", dependencies: ["KkoriDomain"]),
        .testTarget(name: "KkoriDomainTests", dependencies: ["KkoriDomain"]),
        .testTarget(name: "KkoriPersistenceTests", dependencies: ["KkoriPersistence"]),
    ]
)
