import Foundation

/// Markdown cells → HTML, using the vendored cmark-gfm (via qln_markdown.c).
///
/// LaTeX math is cut out before parsing (so `_` and `*` inside formulas are
/// not read as emphasis) and put back afterwards as styled TeX source:
/// Quick Look previews run no JavaScript, so there is no MathJax.
enum Markdown {
    static func render(_ source: String, attachments: [String: Any]? = nil) -> String {
        let (text, math) = protectMath(source)
        var html: String = text.withCString { ptr in
            guard let out = qln_markdown_to_html(ptr) else { return "" }
            defer { free(out) }
            return String(cString: out)
        }
        // cmark-gfm's tagfilter escapes <script> into visible text; drop it entirely.
        html = filteredScript.stringByReplacingMatches(
            in: html, range: NSRange(html.startIndex..., in: html), withTemplate: "")
        html = restoreMath(html, math)
        html = highlightCodeBlocks(html)
        if let attachments, !attachments.isEmpty {
            html = inlineAttachments(html, attachments)
        }
        return html
    }

    private static let filteredScript = try! NSRegularExpression(
        pattern: #"&lt;script\b[\s\S]*?&lt;/script\s*>\n?"#, options: [.caseInsensitive])

    // MARK: - Math

    private struct MathSpan { let tex: String; let display: Bool }

    private static func placeholder(_ index: Int) -> String { "QLNMATH\(index)Z" }

    /// Replaces $…$, $$…$$, \(…\), \[…\] and \begin{env}…\end{env} outside of
    /// code with placeholders that Markdown leaves alone.
    private static func protectMath(_ s: String) -> (String, [MathSpan]) {
        guard s.contains("$") || s.contains("\\(") || s.contains("\\[") || s.contains("\\begin{") else {
            return (s, [])
        }
        let c = Array(s)
        let n = c.count
        var out = ""
        var spans: [MathSpan] = []
        var i = 0
        var inFence = false
        var fenceChar: Character = "`"

        func at(_ k: Int, _ str: String) -> Bool {
            var k = k
            for ch in str {
                guard k < n, c[k] == ch else { return false }
                k += 1
            }
            return true
        }
        func find(_ str: String, from k: Int) -> Int? {
            var j = k
            while j < n {
                if c[j] == "\\" && str != "\\)" && str != "\\]" && !str.hasPrefix("\\end") { j += 2; continue }
                if at(j, str) { return j }
                j += 1
            }
            return nil
        }
        func add(_ tex: String, display: Bool) {
            out += placeholder(spans.count)
            spans.append(MathSpan(tex: tex, display: display))
        }

        while i < n {
            // Fenced code blocks are copied untouched.
            if i == 0 || c[i - 1] == "\n" {
                var k = i, spaces = 0
                while k < n && c[k] == " " && spaces < 3 { k += 1; spaces += 1 }
                if at(k, "```") || at(k, "~~~") {
                    if !inFence { inFence = true; fenceChar = c[k] }
                    else if c[k] == fenceChar { inFence = false }
                    var j = k
                    while j < n && c[j] != "\n" { j += 1 }
                    if j < n { j += 1 }
                    out += String(c[i..<j]); i = j; continue
                }
                if inFence {
                    var j = i
                    while j < n && c[j] != "\n" { j += 1 }
                    if j < n { j += 1 }
                    out += String(c[i..<j]); i = j; continue
                }
            }

            let ch = c[i]

            // Inline code spans are copied untouched.
            if ch == "`" {
                var run = 0
                while i + run < n && c[i + run] == "`" { run += 1 }
                let ticks = String(repeating: "`", count: run)
                var j = i + run
                var close: Int? = nil
                while j < n {
                    if at(j, ticks) && (j + run >= n || c[j + run] != "`") { close = j; break }
                    if c[j] == "`" { while j < n && c[j] == "`" { j += 1 }; continue }
                    j += 1
                }
                let end = close.map { $0 + run } ?? (i + run)
                out += String(c[i..<end]); i = end; continue
            }

            if ch == "\\" && i + 1 < n {
                if c[i + 1] == "$" { out += "\\$"; i += 2; continue }
                if c[i + 1] == "(", let j = find("\\)", from: i + 2) {
                    add(String(c[(i + 2)..<j]), display: false); i = j + 2; continue
                }
                if c[i + 1] == "[", let j = find("\\]", from: i + 2) {
                    add(String(c[(i + 2)..<j]), display: true); i = j + 2; continue
                }
                if at(i, "\\begin{") {
                    var k = i + 7
                    while k < n && c[k] != "}" && c[k] != "\n" { k += 1 }
                    if k < n && c[k] == "}" {
                        let env = String(c[(i + 7)..<k])
                        let endTag = "\\end{\(env)}"
                        if let j = find(endTag, from: k + 1) {
                            let stop = j + endTag.count
                            add(String(c[i..<stop]), display: true); i = stop; continue
                        }
                    }
                }
                out.append(ch); out.append(c[i + 1]); i += 2; continue
            }

            if ch == "$" {
                if i + 1 < n && c[i + 1] == "$" {
                    if let j = find("$$", from: i + 2) {
                        add(String(c[(i + 2)..<j]), display: true); i = j + 2; continue
                    }
                } else if i + 1 < n && !c[i + 1].isWhitespace {
                    // Inline: no blank line inside, no space before the closing $,
                    // and no digit right after it (so "$5 and $10" stays text).
                    var j = i + 1
                    var close: Int? = nil
                    while j < n {
                        if c[j] == "\\" { j += 2; continue }
                        if c[j] == "\n" && j + 1 < n && c[j + 1] == "\n" { break }
                        if c[j] == "$" {
                            if !c[j - 1].isWhitespace && !(j + 1 < n && c[j + 1].isASCII && c[j + 1].isNumber) {
                                close = j
                            }
                            break
                        }
                        j += 1
                    }
                    if let j = close {
                        add(String(c[(i + 1)..<j]), display: false); i = j + 1; continue
                    }
                }
            }

            out.append(ch)
            i += 1
        }
        return (out, spans)
    }

    private static func restoreMath(_ html: String, _ spans: [MathSpan]) -> String {
        guard !spans.isEmpty else { return html }
        var result = html
        for (index, span) in spans.enumerated() {
            let cls = span.display ? "math display" : "math"
            let tex = NotebookRenderer.escape(span.tex.trimmingCharacters(in: .whitespacesAndNewlines))
            result = result.replacingOccurrences(of: placeholder(index),
                                                 with: "<span class=\"\(cls)\">\(tex)</span>")
        }
        // A display formula alone in a paragraph should not sit inside <p>.
        return result.replacingOccurrences(of: #"<p>(<span class="math display">[^<]*</span>)</p>"#,
                                           with: "$1", options: .regularExpression)
    }

    // MARK: - Code blocks and attachments

    private static let codeBlock = try! NSRegularExpression(
        pattern: #"<pre><code class="language-([^"]+)">([\s\S]*?)</code></pre>"#)

    private static func highlightCodeBlocks(_ html: String) -> String {
        let ns = html as NSString
        let matches = codeBlock.matches(in: html, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return html }
        let result = NSMutableString(string: html)
        for m in matches.reversed() {
            let lang = Highlighter.language(named: ns.substring(with: m.range(at: 1)))
            let code = unescape(ns.substring(with: m.range(at: 2)))
            let highlighted = Highlighter.highlight(code, language: lang)
            result.replaceCharacters(in: m.range, with: #"<pre class="source">\#(highlighted)</pre>"#)
        }
        return result as String
    }

    private static func unescape(_ s: String) -> String {
        s.replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&amp;", with: "&")
    }

    /// Markdown cells can embed pasted images as `attachment:name.png`.
    private static func inlineAttachments(_ html: String, _ attachments: [String: Any]) -> String {
        var result = html
        for (name, value) in attachments {
            guard let bundle = value as? [String: Any] else { continue }
            let mime = ["image/png", "image/jpeg", "image/gif", "image/svg+xml"].first { bundle[$0] != nil }
            guard let mime, let raw = bundle[mime] else { continue }
            var b64 = NotebookRenderer.text(raw).filter { !$0.isWhitespace }
            if mime == "image/svg+xml", Data(base64Encoded: b64) == nil {
                b64 = Data(NotebookRenderer.text(raw).utf8).base64EncodedString()
            }
            let uri = "data:\(mime);base64,\(b64)"
            var names = [name]
            if let encoded = name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed), encoded != name {
                names.append(encoded)
            }
            for n in names {
                result = result.replacingOccurrences(of: "src=\"attachment:\(n)\"", with: "src=\"\(uri)\"")
            }
        }
        return result
    }
}
