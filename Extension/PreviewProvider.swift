import Cocoa
import Quartz
import UniformTypeIdentifiers

/// Data-based Quick Look preview: we hand Quick Look a finished HTML page and
/// it renders it. No web view of our own, no JavaScript, no network.
@objc(QLNPreviewProvider)
final class PreviewProvider: QLPreviewProvider, QLPreviewingController {
    func providePreview(for request: QLFilePreviewRequest) async throws -> QLPreviewReply {
        let url = request.fileURL
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        let html = NotebookRenderer.render(data: data, title: url.lastPathComponent)

        return QLPreviewReply(dataOfContentType: .html, contentSize: CGSize(width: 900, height: 1000)) { reply in
            reply.stringEncoding = .utf8
            return Data(html.utf8)
        }
    }
}
