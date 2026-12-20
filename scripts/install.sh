#!/bin/bash
# Installs build/QLNotebook.app into ~/Applications and registers the extension.
set -euo pipefail
cd "$(dirname "$0")/.."

DEST="${DEST:-$HOME/Applications}"
APP="$DEST/QLNotebook.app"
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

[ -d build/QLNotebook.app ] || { echo "Run 'make' first." >&2; exit 1; }
mkdir -p "$DEST"
rm -rf "$APP"
cp -R build/QLNotebook.app "$DEST/"

"$LSREGISTER" -f "$APP"
pluginkit -a "$APP/Contents/PlugIns/QLNotebookPreview.appex"
pluginkit -e use -i io.github.jaxym.QLNotebook.Preview
qlmanage -r >/dev/null 2>&1 || true
qlmanage -r cache >/dev/null 2>&1 || true
echo "==> Installed $APP"
pluginkit -m -A -v -i io.github.jaxym.QLNotebook.Preview || true
