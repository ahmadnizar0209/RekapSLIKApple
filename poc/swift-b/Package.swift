// swift-tools-version:6.0
import PackageDescription

// RekapSLIK Swift proof of concept (Step 4), variant B.
// PDFium: own copy of the macOS slice of Rekap Rekening's pdfium.xcframework
// (pdfium-binaries chromium/8138), copied, not linked. Licences in Vendor/.
let package = Package(
    name: "rekapslik-poc",
    platforms: [.macOS(.v14)],
    targets: [
        .binaryTarget(name: "pdfium", path: "Vendor/pdfium.xcframework"),
        .executableTarget(name: "rekapslik-poc", dependencies: ["pdfium"], path: "Sources/RekapSLIKPoC",
                          swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
