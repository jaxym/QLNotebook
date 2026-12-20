# QLNotebook

A small macOS Quick Look extension that previews Jupyter notebooks (`.ipynb`).
Select a notebook in Finder and press Space.

- **Lightweight:** a data-based Quick Look preview. The extension turns the
  notebook into one static HTML page; there is no web view of its own, no
  JavaScript and no network access.
- **No Xcode needed:** builds with the Xcode Command Line Tools only.
- **No Apple Developer account needed:** the build is signed ad-hoc for your own Mac.
- **Runs beside QLMarkdown** (or any other Quick Look extension) without conflicts; see below.

Requires macOS 12 Monterey or later.

## Build and install

```sh
xcode-select --install   # once, if the Command Line Tools are missing
make install             # builds build/QLNotebook.app and installs it to ~/Applications
make preview             # opens samples/example.ipynb in Quick Look
```

`make install` copies the app to `~/Applications`, registers the extension and
resets the Quick Look cache. If previews don't show up, open the app once and check
**System Settings › General › Login Items & Extensions › Quick Look**.

To remove it: `make uninstall`.

Build options: the default builds for your Mac's own architecture (`ARCHS="arm64 x86_64" make` for a universal build, which needs Command Line Tools that still ship the x86_64 Swift libraries);
`SIGN_IDENTITY="Developer ID Application: …" make` signs with a real certificate.

## What the preview shows

- Markdown cells as GitHub-flavoured Markdown (tables, task lists, strikethrough,
  footnotes, raw HTML, pasted image attachments), rendered with a vendored
  [cmark-gfm](https://github.com/github/cmark-gfm).
- Code cells with lightweight built-in syntax highlighting (Python, R, Julia,
  shell, SQL, C-like languages) and execution counts.
- Outputs: text, stdout/stderr, errors (ANSI colours stripped), PNG/JPEG/GIF/SVG
  images, HTML (e.g. pandas tables), Markdown and LaTeX.
- LaTeX math is shown as styled TeX source: Quick Look runs no JavaScript, so
  there is no MathJax.
- Light and dark mode.

Embedded HTML is safe to preview: scripts are stripped, and a
Content-Security-Policy blocks scripts and every network request.

## Development

```sh
make render                     # renders samples/example.ipynb to build/preview.html
make render NB=path/to/x.ipynb  # any other notebook
```

## Side by side with QLMarkdown

macOS picks a Quick Look extension by the file's type (UTI). QLNotebook is kept
fully separate from QLMarkdown:

| | QLNotebook | QLMarkdown |
|---|---|---|
| App bundle ID | `io.github.jaxym.QLNotebook` | `org.sbarex.…` |
| Extension bundle ID | `io.github.jaxym.QLNotebook.Preview` | its own |
| File types claimed | `org.jupyter.ipynb` (`.ipynb`) only | Markdown types only |
| Shared container / app group | none | `group.org.sbarex.qlmarkdown` |
| Command-line tool, Shortcuts, update feed | none | its own |

Neither extension claims the other's file types, so each handles only its own files.

## Layout

```
App/          host app (only carries the extension) + Info.plist with the .ipynb type
Extension/    Quick Look extension: PreviewProvider + NotebookRenderer
Extension/Bridge/  C wrapper around cmark-gfm, exposed to Swift
Vendor/cmark-gfm/  cmark-gfm 0.29.0.gfm.13 sources (BSD-2-Clause, see its COPYING)
Tools/render/ command-line renderer for testing
scripts/      build / install / uninstall (clang + swiftc + lipo + codesign)
samples/      notebooks for manual testing
```

## Known overlap: Syntax Highlight

The [Syntax Highlight](https://github.com/sbarex/SourceCodeSyntaxHighlight) Quick Look
extension also lists `org.jupyter.ipynb`. If notebooks show up as highlighted raw JSON,
turn `.ipynb` off in Syntax Highlight's settings or disable its extension.
