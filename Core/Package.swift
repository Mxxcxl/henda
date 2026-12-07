// swift-tools-version:5.9
// Macht die plattformneutrale Core-Schicht als Bibliothek `VitalCore`
// verfügbar – genutzt vom Self-Test-Paket (../SelfTest). Die iOS-App bindet
// dieselben Quellen direkt über project.yml (xcodegen) ein und ignoriert
// dieses Manifest.
import PackageDescription

let package = Package(
    name: "VitalCore",
    platforms: [
        .macOS(.v14),
        .iOS(.v17),
    ],
    products: [
        .library(name: "VitalCore", targets: ["VitalCore"]),
    ],
    targets: [
        .target(
            name: "VitalCore",
            path: ".",
            exclude: ["Package.swift"]
        ),
    ]
)
