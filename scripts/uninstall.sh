#!/bin/bash
# Removes QLNotebook and leaves every other Quick Look extension untouched.
set -euo pipefail
DEST="${DEST:-$HOME/Applications}"
APP="$DEST/QLNotebook.app"
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

if [ -d "$APP" ]; then
  pluginkit -r "$APP/Contents/PlugIns/QLNotebookPreview.appex" || true
  "$LSREGISTER" -u "$APP" || true
  rm -rf "$APP"
fi
qlmanage -r >/dev/null 2>&1 || true
echo "==> QLNotebook removed"
