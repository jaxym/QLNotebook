#!/bin/bash
# Builds build/qlnb-render, a command-line copy of the renderer for testing.
set -euo pipefail
cd "$(dirname "$0")/.."
SDK="$(xcrun --sdk macosx --show-sdk-path)"
OBJ=build/obj-render
mkdir -p "$OBJ"
objs=()
for src in Vendor/cmark-gfm/src/*.c Vendor/cmark-gfm/extensions/*.c Extension/Bridge/*.c; do
  obj="$OBJ/$(basename "${src%.c}").o"
  xcrun clang -isysroot "$SDK" -O2 -DCMARK_GFM_STATIC_DEFINE -w \
    -IVendor/cmark-gfm/src -IVendor/cmark-gfm/extensions -IExtension/Bridge -c "$src" -o "$obj"
  objs+=("$obj")
done
xcrun swiftc -sdk "$SDK" -O -module-name qlnb_render \
  -import-objc-header Extension/Bridge/QLNotebook-Bridging.h \
  -Xcc -IVendor/cmark-gfm/src -Xcc -IVendor/cmark-gfm/extensions -Xcc -IExtension/Bridge \
  Tools/render/main.swift Extension/NotebookRenderer.swift Extension/Markdown.swift Extension/Highlighter.swift Extension/SyntaxTheme.swift \
  "${objs[@]}" -o build/qlnb-render
rm -rf "$OBJ"
echo "==> Built build/qlnb-render"
