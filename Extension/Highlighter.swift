import Foundation

/// A small, dependency-free syntax highlighter. It recognises comments,
/// strings, numbers, keywords, builtins, decorators and notebook magics,
/// which is enough to make notebook code readable at a glance.
enum Highlighter {
    struct Language {
        var keywords: Set<String> = []
        var builtins: Set<String> = []
        var lineComment: String? = nil
        var tripleQuotes = false
        var decorators = false     // @name (Python decorators, Julia macros)
        var magics = false         // %magic and !shell lines (IPython)
        var definers: Set<String> = []  // keywords followed by a name to mark as a definition

        static let plain = Language()
    }

    static func language(named rawName: String?) -> Language {
        switch rawName?.lowercased() {
        case "python", "python3", "py", "ipython", "ipython3", "sage": return python
        case "r": return r
        case "julia", "jl": return julia
        case "bash", "sh", "shell", "zsh", "console": return shell
        case "javascript", "js", "typescript", "ts", "java", "scala", "kotlin",
             "c", "c++", "cpp", "csharp", "c#", "go", "rust", "swift":
            return cLike
        case "sql": return sql
        default: return .plain
        }
    }

    static let python = Language(
        keywords: ["False", "None", "True", "and", "as", "assert", "async", "await", "break", "class",
                   "continue", "def", "del", "elif", "else", "except", "finally", "for", "from", "global",
                   "if", "import", "in", "is", "lambda", "nonlocal", "not", "or", "pass", "raise",
                   "return", "try", "while", "with", "yield", "match", "case"],
        builtins: ["print", "len", "range", "int", "float", "str", "list", "dict", "set", "tuple", "bool",
                   "type", "isinstance", "enumerate", "zip", "map", "filter", "sorted", "sum", "min", "max",
                   "abs", "round", "open", "super", "self", "cls", "object", "repr", "iter", "next",
                   "getattr", "setattr", "hasattr", "any", "all", "display", "Exception", "ValueError",
                   "TypeError", "KeyError", "IndexError", "RuntimeError"],
        lineComment: "#", tripleQuotes: true, decorators: true, magics: true,
        definers: ["def", "class"])

    static let r = Language(
        keywords: ["if", "else", "repeat", "while", "function", "for", "in", "next", "break", "TRUE",
                   "FALSE", "NULL", "Inf", "NaN", "NA", "return", "library", "require"],
        builtins: ["c", "list", "data.frame", "print", "paste", "paste0", "cat", "length", "names",
                   "sum", "mean", "matrix", "vector", "seq", "rep", "apply", "sapply", "lapply"],
        lineComment: "#")

    static let julia = Language(
        keywords: ["function", "end", "if", "else", "elseif", "for", "while", "return", "using", "import",
                   "module", "struct", "mutable", "begin", "let", "do", "try", "catch", "finally", "true",
                   "false", "nothing", "const", "global", "local", "macro", "quote", "abstract", "type",
                   "in", "where", "break", "continue"],
        builtins: ["println", "print", "length", "size", "push!", "zeros", "ones", "collect", "map",
                   "sum", "Int", "Float64", "String", "Vector", "Array", "Dict"],
        lineComment: "#", tripleQuotes: true, decorators: true,
        definers: ["function", "struct", "macro"])

    static let shell = Language(
        keywords: ["if", "then", "else", "elif", "fi", "for", "do", "done", "while", "until", "case",
                   "esac", "function", "in", "return", "export", "local"],
        builtins: ["echo", "cd", "ls", "cat", "grep", "sed", "awk", "pip", "conda", "python", "git"],
        lineComment: "#")

    static let cLike = Language(
        keywords: ["var", "let", "const", "function", "return", "if", "else", "for", "while", "do",
                   "switch", "case", "break", "continue", "class", "new", "import", "export", "from",
                   "true", "false", "null", "this", "def", "val", "object", "fun", "fn", "struct",
                   "public", "private", "static", "void", "int", "double", "float", "char", "bool",
                   "package", "func", "impl", "use", "mut", "try", "catch", "throw", "async", "await"],
        lineComment: "//", definers: ["function", "class", "def", "fun", "fn", "func", "struct"])

    static let sql = Language(
        keywords: ["SELECT", "FROM", "WHERE", "GROUP", "BY", "ORDER", "HAVING", "JOIN", "LEFT", "RIGHT",
                   "INNER", "OUTER", "ON", "AS", "AND", "OR", "NOT", "NULL", "INSERT", "INTO", "VALUES",
                   "UPDATE", "SET", "DELETE", "CREATE", "TABLE", "LIMIT", "DISTINCT", "UNION", "WITH",
                   "select", "from", "where", "group", "by", "order", "having", "join", "left", "right",
                   "inner", "outer", "on", "as", "and", "or", "not", "null", "insert", "into", "values",
                   "update", "set", "delete", "create", "table", "limit", "distinct", "union", "with"],
        lineComment: "--")

    /// Returns HTML (already escaped) with <span class="…"> around tokens.
    static func highlight(_ code: String, language lang: Language) -> String {
        let chars = Array(code)
        let n = chars.count
        var out = ""
        out.reserveCapacity(code.utf8.count + code.utf8.count / 2)
        var i = 0
        var atLineStart = true
        var lastWord = ""

        func emit(_ cls: String, _ from: Int, _ to: Int) {
            out += "<span class=\"\(cls)\">"
            out += NotebookRenderer.escape(String(chars[from..<to]))
            out += "</span>"
        }
        func startsWith(_ s: String, at k: Int) -> Bool {
            var k = k
            for ch in s {
                guard k < n, chars[k] == ch else { return false }
                k += 1
            }
            return true
        }
        func endOfLine(from k: Int) -> Int {
            var j = k
            while j < n && chars[j] != "\n" { j += 1 }
            return j
        }

        while i < n {
            let c = chars[i]

            if c == "\n" {
                out.append("\n"); atLineStart = true; i += 1; continue
            }
            if c == " " || c == "\t" {
                out.append(c); i += 1; continue
            }
            if lang.magics && atLineStart && (c == "%" || c == "!") {
                let j = endOfLine(from: i)
                emit("mg", i, j); i = j; continue
            }
            atLineStart = false

            if let lc = lang.lineComment, startsWith(lc, at: i) {
                let j = endOfLine(from: i)
                emit("cm", i, j); i = j; continue
            }

            if c == "\"" || c == "'" || (c == "`" && lang.lineComment == "//") {
                var j: Int
                if lang.tripleQuotes && i + 2 < n && chars[i + 1] == c && chars[i + 2] == c {
                    j = i + 3
                    while j < n {
                        if chars[j] == "\\" { j += 2; continue }
                        if j + 2 < n && chars[j] == c && chars[j + 1] == c && chars[j + 2] == c { j += 3; break }
                        j += 1
                    }
                } else {
                    j = i + 1
                    while j < n && chars[j] != c && (chars[j] != "\n" || c == "`") {
                        if chars[j] == "\\" { j += 1 }
                        j += 1
                    }
                    if j < n && chars[j] == c { j += 1 }
                }
                j = min(j, n)
                emit("st", i, j); i = j; lastWord = ""; continue
            }

            if (c.isASCII && c.isNumber) || (c == "." && i + 1 < n && chars[i + 1].isASCII && chars[i + 1].isNumber) {
                var j = i + 1
                while j < n {
                    let d = chars[j]
                    if d.isASCII && (d.isLetter || d.isNumber || d == "." || d == "_") {
                        j += 1
                    } else if (d == "+" || d == "-") && (chars[j - 1] == "e" || chars[j - 1] == "E") {
                        j += 1
                    } else { break }
                }
                emit("nu", i, j); i = j; lastWord = ""; continue
            }

            if lang.decorators && c == "@" && i + 1 < n && (chars[i + 1].isLetter || chars[i + 1] == "_") {
                var j = i + 1
                while j < n && (chars[j].isLetter || chars[j].isNumber || chars[j] == "_" || chars[j] == ".") { j += 1 }
                emit("de", i, j); i = j; continue
            }

            if c.isLetter || c == "_" {
                var j = i + 1
                while j < n && (chars[j].isLetter || chars[j].isNumber || chars[j] == "_"
                                || (chars[j] == "!" && lang.decorators && lang.magics == false)) { j += 1 }
                let word = String(chars[i..<j])
                if lang.keywords.contains(word) {
                    emit("kw", i, j)
                } else if lang.definers.contains(lastWord) {
                    emit("fn", i, j)
                } else if lang.builtins.contains(word) {
                    emit("bi", i, j)
                } else {
                    out += NotebookRenderer.escape(word)
                }
                lastWord = word
                i = j; continue
            }

            out += NotebookRenderer.escape(String(c))
            lastWord = ""
            i += 1
        }
        return out
    }
}
