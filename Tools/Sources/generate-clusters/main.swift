import ClusterGenerator
import Foundation

// generate-clusters <controller-clusters.matter> <matter-devices.xml> <directory>: writes a file for each cluster and one for
// the names, in a folder for each product.
guard CommandLine.arguments.count == 4 else {
    FileHandle.standardError.write(
        Data("usage: generate-clusters <controller-clusters.matter> <matter-devices.xml> <directory>\n".utf8))
    exit(2)
}
do {
    let source = try String(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]), encoding: .utf8)
    let devices = try String(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]), encoding: .utf8)
    let directory = URL(fileURLWithPath: CommandLine.arguments[3], isDirectory: true)
    for (path, text) in try Generator(source: source, devices: devices).files() {
        let file = directory.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }
} catch {
    FileHandle.standardError.write(Data("generate-clusters: \(error)\n".utf8))
    exit(1)
}
