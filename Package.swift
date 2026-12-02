// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "swift-csv",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
    ],
    products: [
        .library(name: "CSV", targets: ["CSV"]),
    ],
    targets: [
        .target(name: "CSV"),
        .executableTarget(name: "CSVBenchmark", dependencies: ["CSV"]),
        .testTarget(
            name: "CSVTests",
            dependencies: ["CSV"],
            resources: [
                .copy("Conformance/csv-spectrum"),
            ]
        ),
    ]
)
