import Foundation

/// Turns a Jupyter notebook (.ipynb JSON) into a self-contained HTML page.
///
/// The page is static: Quick Look runs no JavaScript for data-based previews,
/// and a Content-Security-Policy additionally blocks scripts and any network
/// access, so HTML embedded in a notebook can only ever display.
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

        let meta = root["metadata"] as? [String: Any] ?? [:]
        let langName = (meta["language_info"] as? [String: Any])?["name"] as? String
            ?? (meta["kernelspec"] as? [String: Any])?["language"] as? String
            ?? (meta["language"] as? String)
        let language = Highlighter.language(named: langName ?? "python")

        let body = cells.isEmpty
            ? #"<p class="empty">This notebook has no cells.</p>"#
            : cells.map { renderCell($0, language: language) }.joined(separator: "\n")
        return page(title: title, header: headerLine(root, cellCount: cells.count), body: body)
    }

    // MARK: - Cells

    private static func renderCell(_ cell: [String: Any], language: Highlighter.Language) -> String {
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
              <pre class="source">\(Highlighter.highlight(source, language: language))</pre>
            """
            let outputs = cell["outputs"] as? [[String: Any]] ?? []
            if !outputs.isEmpty {
                html += #"<div class="outputs">"# + outputs.map(renderOutput).joined() + "</div>"
            }
            return html + "</div>"
        case "markdown":
            let html = Markdown.render(source, attachments: cell["attachments"] as? [String: Any])
            return #"<div class="cell markdown">\#(html)</div>"#
        case "heading":  // nbformat 3
            let level = max(1, min(6, cell["level"] as? Int ?? 1))
            let html = Markdown.render(String(repeating: "#", count: level) + " " + source)
            return #"<div class="cell markdown">\#(html)</div>"#
        default:
            return #"<div class="cell raw"><pre>\#(escape(source))</pre></div>"#
        }
    }

    private static func renderOutput(_ output: [String: Any]) -> String {
        switch output["output_type"] as? String {
        case "stream":
            let name = output["name"] as? String ?? (output["stream"] as? String ?? "stdout")
            let cls = name == "stderr" ? "stream stderr" : "stream"
            return #"<pre class="\#(cls)">\#(escape(limit(stripANSI(text(output["text"])))))</pre>"#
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
        for mime in ["image/png", "png", "image/jpeg", "jpeg", "image/gif"] {
            if let b64 = bundle[mime].map({ text($0) }) {
                let type = mime.contains("/") ? mime : "image/\(mime)"
                let clean = b64.filter { !$0.isWhitespace }
                return #"<img class="output-image" src="data:\#(type);base64,\#(clean)">"#
            }
        }
        if let svg = bundle["image/svg+xml"].map({ text($0) }) ?? bundle["svg"].map({ text($0) }) {
            // Embedded as an <img> so any script inside the SVG can never run.
            let b64 = Data(svg.utf8).base64EncodedString()
            return #"<img class="output-image" src="data:image/svg+xml;base64,\#(b64)">"#
        }
        if let html = bundle["text/html"].map({ text($0) }) ?? bundle["html"].map({ text($0) }),
           let shown = displayableHTML(html) {
            return #"<div class="html-output">\#(shown)</div>"#
        }
        if let md = bundle["text/markdown"].map({ text($0) }) {
            return #"<div class="md-output">\#(Markdown.render(md))</div>"#
        }
        if let latex = bundle["text/latex"].map({ text($0) }) ?? bundle["latex"].map({ text($0) }) {
            return #"<div class="md-output">\#(Markdown.render(latex))</div>"#
        }
        if let plain = bundle["text/plain"].map({ text($0) }) ?? bundle["text"].map({ text($0) }) {
            return #"<pre class="result">\#(escape(limit(stripANSI(plain))))</pre>"#
        }
        if bundle.keys.contains(where: { $0.hasPrefix("application/vnd.jupyter.widget") }) {
            return #"<p class="note">(interactive widget, not shown in preview)</p>"#
        }
        return ""
    }

    private static let scriptTag = try! NSRegularExpression(
        pattern: #"<script\b[^>]*>[\s\S]*?</script\s*>"#, options: [.caseInsensitive])
    private static let anyTag = try! NSRegularExpression(pattern: #"<[^>]*>"#)

    /// Removes scripts from rich HTML output (e.g. pandas tables). Returns nil
    /// when nothing visible would be left, as with Plotly or widget outputs,
    /// so the plain-text fallback is used instead.
    private static func displayableHTML(_ html: String) -> String? {
        let range = NSRange(html.startIndex..., in: html)
        let stripped = scriptTag.stringByReplacingMatches(in: html, range: range, withTemplate: "")
        let lower = stripped.lowercased()
        if lower.contains("<img") || lower.contains("<svg") || lower.contains("<table") { return stripped }
        let textOnly = anyTag.stringByReplacingMatches(
            in: stripped, range: NSRange(stripped.startIndex..., in: stripped), withTemplate: "")
        return textOnly.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : stripped
    }

    /// Keeps huge text outputs from making the preview slow.
    private static func limit(_ s: String, max: Int = 50_000) -> String {
        guard s.count > max else { return s }
        return String(s.prefix(max)) + "\n… (output truncated, \(s.count - max) more characters)"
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
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:; style-src 'unsafe-inline'; font-src data:">
        <title>\(escape(title))</title>
        <style>\(css)
        \(SyntaxTheme.userCSS())</style>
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
            --border: #d2d2d7; --err-bg: #fdecea; --err-fg: #b3261e; --link: #0066cc; --math: #3a3a3c;
            --kw: #9b2393; --st: #c41a16; --cm: #5d6c79; --nu: #1c00cf; --bi: #3900a0; --fn: #0f68a0; --de: #643820; }
    @media (prefers-color-scheme: dark) {
      :root { --bg: #1e1e1e; --fg: #e8e8ed; --muted: #98989d; --code-bg: #2a2a2c;
              --border: #3a3a3c; --err-bg: #3b1f1d; --err-fg: #ff8a80; --link: #4ea1ff; --math: #d0d0d5;
            --kw: #ff7ab2; --st: #ff8170; --cm: #7f8c98; --nu: #d9c97c; --bi: #b281eb; --fn: #6bdfff; --de: #fd8f3f; }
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
    :root { --src-bg: var(--code-bg); --src-border: var(--border); --src-fg: var(--fg); }
    pre.source { background: var(--src-bg); color: var(--src-fg); border: 1px solid var(--src-border); border-radius: 6px; }
    .outputs { margin-top: 4px; }
    pre.stderr { background: var(--err-bg); }
    pre.error { background: var(--err-bg); color: var(--err-fg); border-radius: 6px; }
    .markdown, .md-output { font-size: 14px; }
    .markdown > :first-child, .md-output > :first-child { margin-top: 0; }
    .markdown > :last-child, .md-output > :last-child { margin-bottom: 0; }
    .markdown { padding: 0 4px 0 52px; }
    h1, h2, h3, h4, h5, h6 { line-height: 1.25; margin: 1em 0 0.5em; }
    h1 { font-size: 1.7em; } h2 { font-size: 1.4em; } h3 { font-size: 1.2em; }
    p, ul, ol, blockquote, table { margin: 0.5em 0; }
    a { color: var(--link); }
    code { font: 12.5px ui-monospace, Menlo, monospace; background: var(--code-bg); padding: 1px 4px; border-radius: 4px; }
    pre code { background: none; padding: 0; }
    blockquote { border-left: 3px solid var(--border); margin-left: 0; padding-left: 12px; color: var(--muted); }
    table { border-collapse: collapse; font-size: 12.5px; }
    th, td { border: 1px solid var(--border); padding: 4px 8px; text-align: left; vertical-align: top; }
    th { background: var(--code-bg); }
    img { max-width: 100%; }
    hr { border: none; border-top: 1px solid var(--border); }
    .math { font-family: "Latin Modern Math", "STIX Two Math", "Times New Roman", serif; font-style: italic; color: var(--math); }
    .math.display { display: block; text-align: center; margin: 0.6em 0; white-space: pre-wrap; }
    .html-output { overflow-x: auto; padding: 4px 0; }
    .html-output table { margin: 0; }
    .kw { color: var(--kw); font-weight: 600; } .st { color: var(--st); } .cm { color: var(--cm); font-style: italic; }
    .nu { color: var(--nu); } .bi { color: var(--bi); } .fn { color: var(--fn); } .de, .mg { color: var(--de); }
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
