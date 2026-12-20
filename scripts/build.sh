#!/bin/bash
# Builds QLNotebook.app (host app + Quick Look extension) with only the
# Xcode Command Line Tools: swiftc, lipo, codesign. No Xcode project.
set -euo pipefail
cd "$(dirname "$0")/.."

MIN_MACOS=12.0
ARCHS="${ARCHS:-$(uname -m)}"   # x86_64 needs Swift libs the macOS 27 CLT no longer ship
SIGN_IDENTITY="${SIGN_IDENTITY:--}"   # "-" = ad-hoc (no Apple Developer account needed)
BUILD=build
APP="$BUILD/QLNotebook.app"
EXT="$APP/Contents/PlugIns/QLNotebookPreview.appex"
OBJ="$BUILD/obj"
SDK="$(xcrun --sdk macosx --show-sdk-path)"

rm -rf "$APP" "$OBJ"
mkdir -p "$APP/Contents/MacOS" "$EXT/Contents/MacOS" "$OBJ"

C_INCLUDES="-IVendor/cmark-gfm/src -IVendor/cmark-gfm/extensions -IExtension/Bridge"
SWIFT_C_INCLUDES="-Xcc -IVendor/cmark-gfm/src -Xcc -IVendor/cmark-gfm/extensions -Xcc -IExtension/Bridge"

ext_bins=(); app_bins=()
for arch in $ARCHS; do
  target="$arch-apple-macos$MIN_MACOS"
  echo "==> Compiling cmark-gfm ($arch)"
  mkdir -p "$OBJ/$arch"
  c_objs=()
  for src in Vendor/cmark-gfm/src/*.c Vendor/cmark-gfm/extensions/*.c Extension/Bridge/*.c; do
    obj="$OBJ/$arch/$(basename "${src%.c}").o"
    xcrun clang -target "$target" -isysroot "$SDK" -O2 -fapplication-extension \
      -DCMARK_GFM_STATIC_DEFINE -w $C_INCLUDES -c "$src" -o "$obj"
    c_objs+=("$obj")
  done

  echo "==> Compiling extension ($arch)"
  xcrun swiftc -sdk "$SDK" -target "$target" -O -whole-module-optimization \
    -module-name QLNotebookPreview -parse-as-library -application-extension \
    -import-objc-header Extension/Bridge/QLNotebook-Bridging.h $SWIFT_C_INCLUDES \
    -Xlinker -e -Xlinker _NSExtensionMain \
    Extension/*.swift "${c_objs[@]}" -o "$OBJ/QLNotebookPreview-$arch"
  ext_bins+=("$OBJ/QLNotebookPreview-$arch")

  echo "==> Compiling host app ($arch)"
  xcrun swiftc -sdk "$SDK" -target "$target" -O \
    -module-name QLNotebook App/*.swift -o "$OBJ/QLNotebook-$arch"
  app_bins+=("$OBJ/QLNotebook-$arch")
done

lipo -create "${ext_bins[@]}" -output "$EXT/Contents/MacOS/QLNotebookPreview"
lipo -create "${app_bins[@]}" -output "$APP/Contents/MacOS/QLNotebook"
cp Extension/Info.plist "$EXT/Contents/Info.plist"
cp App/Info.plist "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "==> Signing (identity: $SIGN_IDENTITY)"
codesign --force --sign "$SIGN_IDENTITY" --options runtime --timestamp=none \
  --entitlements Extension/QLNotebookPreview.entitlements "$EXT"
codesign --force --sign "$SIGN_IDENTITY" --options runtime --timestamp=none "$APP"
codesign --verify --deep --strict "$APP"

rm -rf "$OBJ"
echo "==> Built $APP"
