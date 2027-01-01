import ClusterGenerator
import Foundation

// generate-clusters <controller-clusters.matter> <directory>: writes a file for each cluster.
guard CommandLine.arguments.count == 3 else {
    FileHandle.standardError.write(Data("usage: generate-clusters <controller-clusters.matter> <directory>\n".utf8))
    exit(2)
}
do {
    let source = try String(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]), encoding: .utf8)
    let directory = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
    for (name, text) in try Generator(source: source).files() {
        try Data(text.utf8).write(to: directory.appendingPathComponent(name))
    }
} catch {
    FileHandle.standardError.write(Data("generate-clusters: \(error)\n".utf8))
    exit(1)
}
