import Foundation

// Development helper: renders a notebook to HTML with the same code the
// Quick Look extension uses, so output can be checked in a browser.
//   build/qlnb-render notebook.ipynb [out.html]
let args = CommandLine.arguments
guard args.count >= 2 else {
    FileHandle.standardError.write(Data("usage: qlnb-render notebook.ipynb [out.html]\n".utf8))
    exit(2)
}
let url = URL(fileURLWithPath: args[1])
let started = Date()
let html = NotebookRenderer.render(data: try Data(contentsOf: url), title: url.lastPathComponent)
let ms = Int(Date().timeIntervalSince(started) * 1000)
if args.count >= 3 {
    try html.write(toFile: args[2], atomically: true, encoding: .utf8)
    FileHandle.standardError.write(Data("rendered \(url.lastPathComponent) in \(ms) ms\n".utf8))
} else {
    print(html)
}
