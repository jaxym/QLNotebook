import Foundation
import os

/// Optional user colour themes for code, in the Base16 scheme format
/// (https://github.com/tinted-theming/home): 16 named colours, base00…base0F,
/// with a fixed meaning for each. Both the classic flat YAML and the newer
/// `palette:` layout work, since only the `base0X: "#rrggbb"` lines are read.
///
/// Files are looked up in ~/.config/qlnotebook/:
///   theme.yaml        used in light and dark mode
///   theme-light.yaml  used in light mode (wins over theme.yaml)
///   theme-dark.yaml   used in dark mode  (wins over theme.yaml)
/// (.yml works too.) The theme colours code cells and fenced code blocks only.
struct SyntaxTheme {
    let colors: [String: String]   // "base0E" -> "#9b2393"

    /// The slots the preview uses, and which CSS variable each one sets.
    private static let mapping: [(slot: String, variable: String)] = [
        ("base00", "--src-bg"),   // background
        ("base02", "--src-border"),
        ("base05", "--src-fg"),   // default text
        ("base03", "--cm"),       // comments
        ("base09", "--nu"),       // numbers, constants
        ("base0A", "--de"),       // decorators, magics
        ("base0B", "--st"),       // strings
        ("base0C", "--bi"),       // builtins (Base16 "support")
        ("base0D", "--fn"),       // function and class names
        ("base0E", "--kw"),       // keywords
    ]

    private static let line = try! NSRegularExpression(
        pattern: #"^\s*(base0[0-9a-fA-F])\s*:\s*["']?#?([0-9a-fA-F]{6})\b"#,
        options: [.anchorsMatchLines])

    static func parse(_ text: String) -> SyntaxTheme? {
        var colors: [String: String] = [:]
        let ns = text as NSString
        for m in line.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            let slot = "base0" + ns.substring(with: m.range(at: 1)).suffix(1).uppercased()
            colors[slot] = "#" + ns.substring(with: m.range(at: 2)).lowercased()
        }
        // Every slot we use must be present, so a half-read file can't produce
        // unreadable code (e.g. a dark background with the default dark text).
        guard mapping.allSatisfy({ colors[$0.slot] != nil }) else { return nil }
        return SyntaxTheme(colors: colors)
    }

    var cssVariables: String {
        Self.mapping.map { "\($0.variable): \(colors[$0.slot]!);" }.joined(separator: " ")
    }

    // MARK: - Loading

    private static let log = Logger(subsystem: "io.github.jaxym.QLNotebook", category: "theme")

    /// The real home folder. Inside the sandbox NSHomeDirectory() points at the
    /// extension's container, but the entitlement grants ~/.config/qlnotebook.
    static var configDirectory: URL {
        if let override = ProcessInfo.processInfo.environment["QLNOTEBOOK_CONFIG_DIR"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        var home = NSHomeDirectory()
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            home = String(cString: dir)
        }
        return URL(fileURLWithPath: home, isDirectory: true).appendingPathComponent(".config/qlnotebook", isDirectory: true)
    }

    private static func load(_ baseName: String, in dir: URL) -> SyntaxTheme? {
        for ext in ["yaml", "yml"] {
            let url = dir.appendingPathComponent("\(baseName).\(ext)")
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
            if let theme = parse(text) { return theme }
            log.warning("QLNotebook: \(url.path, privacy: .public) is not a complete Base16 scheme; using the built-in colours")
            return nil
        }
        return nil
    }

    /// CSS that overrides the built-in code colours, or "" when no theme is set.
    static func userCSS() -> String {
        let dir = configDirectory
        guard FileManager.default.fileExists(atPath: dir.path) else { return "" }
        var css = ""
        if let both = load("theme", in: dir) {
            css += ":root { \(both.cssVariables) }\n"
        }
        if let light = load("theme-light", in: dir) {
            css += "@media (prefers-color-scheme: light) { :root { \(light.cssVariables) } }\n"
        }
        if let dark = load("theme-dark", in: dir) {
            css += "@media (prefers-color-scheme: dark) { :root { \(dark.cssVariables) } }\n"
        }
        return css
    }
}
