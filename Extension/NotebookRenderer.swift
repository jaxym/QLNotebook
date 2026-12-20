import Foundation

/// Turns a Jupyter notebook (.ipynb JSON) into a self-contained HTML page.
///
/// Step 1 (skeleton): cells are shown as plain text, code outputs as text and
/// images. Markdown rendering and syntax highlighting come in step 2.
enum NotebookRenderer {
    static func render(data: Data, title: String) -> String {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return page(title: title, header: "", body: #"<p class="error">This file could not be read as a Jupyter notebook (invalid JSON).</p>"#)
        }

        // nbformat 4 keeps cells at the top level; nbformat 3 nests them in worksheets.
        var cells = root["cells"] as? [[String: Any]] ?? []
        if cells.isEmpty, let sheets = root["worksheets"] as? [[String: Any]] {
            cells = sheets.flatMap { $0["cells"] as? [[String: Any]] ?? [] }
        }

        let body = cells.isEmpty
            ? #"<p class="empty">This notebook has no cells.</p>"#
            : cells.map(renderCell).joined(separator: "\n")
        return page(title: title, header: headerLine(root, cellCount: cells.count), body: body)
    }

    // MARK: - Cells

    private static func renderCell(_ cell: [String: Any]) -> String {
        let type = cell["cell_type"] as? String ?? "raw"
        // nbformat 4 uses "source", nbformat 3 code cells use "input".
        let source = text(cell["source"] ?? cell["input"])

        switch type {
        case "code":
            let count = (cell["execution_count"] ?? cell["prompt_number"]).flatMap { $0 as? Int }
            let prompt = "[\(count.map { String($0) } ?? " ")]"
            var html = """
            <div class="cell code">
              <div class="prompt">\(escape(prompt))</div>
              <pre class="source">\(escape(source))</pre>
            """
            let outputs = cell["outputs"] as? [[String: Any]] ?? []
            if !outputs.isEmpty {
                html += #"<div class="outputs">"# + outputs.map(renderOutput).joined() + "</div>"
            }
            return html + "</div>"
        case "markdown", "heading":
            return #"<div class="cell markdown"><div class="md-text">\#(escape(source))</div></div>"#
        default:
            return #"<div class="cell raw"><pre>\#(escape(source))</pre></div>"#
        }
    }

    private static func renderOutput(_ output: [String: Any]) -> String {
        switch output["output_type"] as? String {
        case "stream":
            let name = output["name"] as? String ?? (output["stream"] as? String ?? "stdout")
            let cls = name == "stderr" ? "stream stderr" : "stream"
            return #"<pre class="\#(cls)">\#(escape(stripANSI(text(output["text"]))))</pre>"#
        case "error", "pyerr":
            let trace = (output["traceback"] as? [String])?.joined(separator: "\n")
                ?? "\(output["ename"] as? String ?? "Error"): \(output["evalue"] as? String ?? "")"
            return #"<pre class="error">\#(escape(stripANSI(trace)))</pre>"#
        default:
            // execute_result / display_data (v4) keep a MIME bundle in "data";
            // nbformat 3 put the MIME keys directly on the output.
            let bundle = output["data"] as? [String: Any] ?? output
            return renderMIMEBundle(bundle)
        }
    }

    private static func renderMIMEBundle(_ bundle: [String: Any]) -> String {
        for mime in ["image/png", "png", "image/jpeg", "jpeg"] {
            if let b64 = bundle[mime].map({ text($0) }) {
                let type = mime.contains("png") ? "image/png" : "image/jpeg"
                let clean = b64.filter { !$0.isWhitespace }
                return #"<img class="output-image" src="data:\#(type);base64,\#(clean)">"#
            }
        }
        if let svg = bundle["image/svg+xml"].map({ text($0) }) ?? bundle["svg"].map({ text($0) }) {
            // Embedded as an <img> so any script inside the SVG can never run.
            let b64 = Data(svg.utf8).base64EncodedString()
            return #"<img class="output-image" src="data:image/svg+xml;base64,\#(b64)">"#
        }
        if let plain = bundle["text/plain"].map({ text($0) }) ?? bundle["text"].map({ text($0) }) {
            return #"<pre class="result">\#(escape(stripANSI(plain)))</pre>"#
        }
        if bundle["text/html"] != nil {
            return #"<p class="note">(HTML output, not shown yet)</p>"#
        }
        return ""
    }

    // MARK: - Page

    private static func headerLine(_ root: [String: Any], cellCount: Int) -> String {
        let meta = root["metadata"] as? [String: Any] ?? [:]
        let kernel = (meta["kernelspec"] as? [String: Any])?["display_name"] as? String
        let language = (meta["language_info"] as? [String: Any])?["name"] as? String
        var parts: [String] = []
        if let k = kernel ?? language { parts.append(k) }
        parts.append(cellCount == 1 ? "1 cell" : "\(cellCount) cells")
        if let major = root["nbformat"] as? Int {
            parts.append("nbformat \(major).\(root["nbformat_minor"] as? Int ?? 0)")
        }
        return parts.joined(separator: " · ")
    }

    private static func page(title: String, header: String, body: String) -> String {
        """
        <!DOCTYPE html>
        <html><head><meta charset="utf-8">
        <title>\(escape(title))</title>
        <style>\(css)</style>
        </head><body>
        <header><span class="title">\(escape(title))</span> <span class="meta">\(escape(header))</span></header>
        <main>
        \(body)
        </main>
        </body></html>
        """
    }

    private static let css = """
    :root { color-scheme: light dark; --bg: #fff; --fg: #1d1d1f; --muted: #6e6e73; --code-bg: #f5f5f7;
            --border: #d2d2d7; --err-bg: #fdecea; --err-fg: #b3261e; }
    @media (prefers-color-scheme: dark) {
      :root { --bg: #1e1e1e; --fg: #e8e8ed; --muted: #98989d; --code-bg: #2a2a2c;
              --border: #3a3a3c; --err-bg: #3b1f1d; --err-fg: #ff8a80; }
    }
    body { margin: 0; background: var(--bg); color: var(--fg);
           font: 14px/1.5 -apple-system, BlinkMacSystemFont, "Helvetica Neue", sans-serif; }
    header { padding: 10px 24px; border-bottom: 1px solid var(--border); }
    header .title { font-weight: 600; }
    header .meta { color: var(--muted); margin-left: 8px; font-size: 12px; }
    main { padding: 12px 24px 40px; max-width: 1100px; }
    .cell { margin: 10px 0; position: relative; }
    .cell.code { padding-left: 52px; }
    .prompt { position: absolute; left: 0; top: 6px; width: 46px; text-align: right;
              color: var(--muted); font: 12px ui-monospace, Menlo, monospace; }
    pre { margin: 0; padding: 8px 10px; white-space: pre-wrap; word-break: break-word;
          font: 12.5px/1.45 ui-monospace, Menlo, monospace; }
    pre.source { background: var(--code-bg); border: 1px solid var(--border); border-radius: 6px; }
    .outputs { margin-top: 4px; }
    pre.stderr { background: var(--err-bg); }
    pre.error { background: var(--err-bg); color: var(--err-fg); border-radius: 6px; }
    .md-text { white-space: pre-wrap; }
    .output-image { max-width: 100%; height: auto; display: block; margin: 4px 0; background: #fff; }
    .note, .empty { color: var(--muted); font-style: italic; }
    p.error { color: var(--err-fg); }
    """

    // MARK: - Helpers

    /// Notebook text fields are either a string or a list of lines.
    static func text(_ value: Any?) -> String {
        if let s = value as? String { return s }
        if let lines = value as? [String] { return lines.joined() }
        return ""
    }

    static func escape(_ s: String) -> String {
        var out = ""
        out.reserveCapacity(s.utf8.count)
        for ch in s {
            switch ch {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"": out += "&quot;"
            case "'": out += "&#39;"
            default: out.append(ch)
            }
        }
        return out
    }

    private static let ansi = try! NSRegularExpression(pattern: "\u{1B}\\[[0-9;?]*[ -/]*[@-~]")

    static func stripANSI(_ s: String) -> String {
        ansi.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: "")
    }
}
