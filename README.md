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
scripts/      build / install / uninstall (swiftc + lipo + codesign)
samples/      notebooks for manual testing
```

## Known overlap: Syntax Highlight

The [Syntax Highlight](https://github.com/sbarex/SourceCodeSyntaxHighlight) Quick Look
extension also lists `org.jupyter.ipynb`. If notebooks show up as highlighted raw JSON,
turn `.ipynb` off in Syntax Highlight's settings or disable its extension.
