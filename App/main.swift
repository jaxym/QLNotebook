import AppKit

// The host app exists only to carry the Quick Look extension. Opening it once
// registers the extension with macOS; after that it can be quit or ignored.
let app = NSApplication.shared
app.setActivationPolicy(.regular)
app.activate(ignoringOtherApps: true)

let alert = NSAlert()
alert.messageText = "QLNotebook is installed"
alert.informativeText = """
Select a .ipynb file in Finder and press Space to preview it.

If the preview does not appear, open System Settings › General › \
Login Items & Extensions › Quick Look and make sure QLNotebook is turned on.
"""
alert.addButton(withTitle: "OK")
alert.runModal()
