// swift-tools-version:6.0
//
// SLIKEngine: the RekapSLIK engine (iDeb PDF -> RekapDocument -> xlsx). Milestone M0.
// Ported from poc/swift (the approved Swift proof of concept); no code is shared with poc/.
//
// PDFium: pdfium.xcframework is RekapSLIK's own copy of the build used by Rekap Rekening
// (pdfium-binaries by bblanchon, chromium/8138, MIT licence in PDFIUM-LICENSE.txt), with the macOS
// (arm64 + x86_64), iOS device (arm64) and iOS simulator (arm64 + x86_64) slices (backlog B-06).
// The PDFium code stays gated with `#if canImport(pdfium)`.
import PackageDescription

let package = Package(
    name: "SLIKEngine",
    platforms: [.macOS(.v14), .iOS("18.5")],
    products: [
        .library(name: "SLIKEngine", targets: ["SLIKEngine"]),
    ],
    targets: [
        .binaryTarget(name: "pdfium", path: "pdfium.xcframework"),
        .target(
            name: "SLIKEngine",
            dependencies: ["pdfium"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "SLIKEngineTests",
            dependencies: ["SLIKEngine"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
    ]
)
