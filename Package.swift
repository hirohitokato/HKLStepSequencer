// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "HKLStepSequencer",
    platforms: [.iOS(.v15)],
    products: [
        .library(name: "HKLStepSequencer", targets: ["HKLStepSequencer"])
    ],
    targets: [
        .target(
            name: "HKLStepSequencer",
            path: "HKLStepSequencer",
            exclude: ["Info.plist", "HKLStepSequencer.h"],
            resources: [.copy("AudioEngine/COPYING"), .copy("../LICENSE")]
        ),
        .testTarget(
            name: "HKLStepSequencerTests",
            dependencies: ["HKLStepSequencer"],
            path: "HKLStepSequencerTests",
            exclude: ["Info.plist"],
            resources: [.copy("../Sample/wav/kick.wav")]
        )
    ]
)
