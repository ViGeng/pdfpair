// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PDFPair",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "PDFPair", targets: ["PDFPairApp"])],
    targets: [
        .target(name: "PairCore"),
        .target(name: "PairPDF", dependencies: ["PairCore"]),
        .target(name: "CHTTP", linkerSettings: [.linkedLibrary("curl")]),
        .target(name: "PairTransport", dependencies: ["PairCore", "CHTTP"]),
        .executableTarget(name: "PDFPairApp", dependencies: ["PairCore", "PairPDF", "PairTransport"]),
        .testTarget(name: "PairPDFTests", dependencies: ["PairPDF", "PairCore"]),
        .testTarget(name: "PairTransportTests", dependencies: ["PairTransport", "PairCore"]),
        .testTarget(name: "PDFPairAppTests", dependencies: ["PDFPairApp", "PairCore", "PairPDF", "PairTransport"]),
    ]
)
