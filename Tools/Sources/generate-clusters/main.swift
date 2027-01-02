import ClusterGenerator
import Foundation

// generate-clusters <controller-clusters.matter> <directory>: writes a file for each cluster, in a folder for each product.
guard CommandLine.arguments.count == 3 else {
    FileHandle.standardError.write(Data("usage: generate-clusters <controller-clusters.matter> <directory>\n".utf8))
    exit(2)
}
do {
    let source = try String(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]), encoding: .utf8)
    let directory = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
    for (path, text) in try Generator(source: source).files() {
        let file = directory.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }
} catch {
    FileHandle.standardError.write(Data("generate-clusters: \(error)\n".utf8))
    exit(1)
}
