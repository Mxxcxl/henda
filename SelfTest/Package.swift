// swift-tools-version:5.9
// Dev-only: Verifiziert die Core-Logik ohne Xcode/iOS-SDK.
//   cd SelfTest && swift run vital-selftest
import PackageDescription

let package = Package(
    name: "VitalSelfTest",
    platforms: [
        .macOS(.v14),
    ],
    dependencies: [
        .package(path: "../Core"),
    ],
    targets: [
        .executableTarget(
            name: "vital-selftest",
            dependencies: [
                .product(name: "VitalCore", package: "Core"),
            ]
        ),
    ]
)
