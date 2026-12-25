// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Cleaner",
    platforms: [.iOS(.v17)],
    products: [.library(name: "Cleaner", targets: ["Cleaner"])],
    targets: [.target(name: "Cleaner")]
)
