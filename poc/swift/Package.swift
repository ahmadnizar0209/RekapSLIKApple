// swift-tools-version:5.9
//
// RekapSLIK proof of concept (step 4): native Swift port of poc/prototype-python
// (fill.py = iDeb parsing + rules, builder.py = Excel layout).
//
// PDFium: Vendor/pdfium.xcframework is RekapSLIK's own copy of the macOS slice used by
// Rekap Rekening (pdfium-binaries chromium/8138, MIT licence in Vendor/PDFIUM-LICENSE.txt).
import PackageDescription

let package = Package(
    name: "RekapSLIKPoC",
    platforms: [.macOS(.v14)],
    targets: [
        .binaryTarget(name: "pdfium", path: "Vendor/pdfium.xcframework"),
        .executableTarget(name: "rekapslik-poc", dependencies: ["pdfium"]),
    ]
)
