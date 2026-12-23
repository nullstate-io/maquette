#!/bin/zsh
# Builds the app into a folder, ./build by default. It never touches /Applications.
# usage: scripts/make-app.sh [folder]      SIGN="Developer ID…" for a real identity; ad hoc by default
set -euo pipefail
cd "${0:a:h}/.."
OUT="${1:-build}"; mkdir -p "$OUT"; OUT="${OUT:A}"
read_info() { sed -n "s/.*static let $1 = \"\(.*\)\".*/\1/p" Sources/ModelCore/AppInfo.swift; }
NAME="$(read_info name)"; ID="$(read_info bundleID)"; VERSION="$(<VERSION)"; BUILD="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
[[ -n "$NAME" && -n "$ID" ]] || { echo "no name or id in AppInfo.swift"; exit 1; }

swift build -c release --product ViewerApp --scratch-path "$OUT/build" -j 8 > "$OUT/app-build.log" 2>&1 || { grep "error:" "$OUT/app-build.log" | sort -u | head; exit 1; }
STAGE="$(mktemp -d "$OUT/stage.XXXXXX")"; trap 'rm -rf "$STAGE"' EXIT
C="$STAGE/$NAME.app/Contents"; mkdir -p "$C/MacOS" "$C/Resources"
cp "$OUT/build/release/ViewerApp" "$C/MacOS/$NAME"; strip -S -x "$C/MacOS/$NAME"      # no debug map: it holds this machine's paths
cp -R Sources/ModelRender/Shaders Resources/Fonts LICENSE "$C/Resources/"
# In the temp folder: Xcode's shared icon helper may have been started by a sandboxed job that can't read this one.
ICON="$(mktemp -d)"; trap 'rm -rf "$STAGE" "$ICON"' EXIT; mkdir "$ICON/out"; cp -R Resources/AppIcon.icon "$ICON/"
(cd "$ICON" && xcrun actool "$ICON/AppIcon.icon" --compile "$ICON/out" --app-icon AppIcon --platform macosx --minimum-deployment-target 15.0 --output-partial-info-plist "$ICON/icon.plist" --errors --output-format human-readable-text) > "$OUT/icon.log" 2>&1 || { cat "$OUT/icon.log"; exit 1; }
cp "$ICON"/out/* "$C/Resources/"

cat > "$C/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>$NAME</string><key>CFBundleDisplayName</key><string>$NAME</string><key>CFBundleExecutable</key><string>$NAME</string>
<key>CFBundleIdentifier</key><string>$ID</string><key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string><key>CFBundleVersion</key><string>$BUILD</string>
<key>CFBundleIconName</key><string>AppIcon</string><key>CFBundleIconFile</key><string>AppIcon</string>
<key>NSHumanReadableCopyright</key><string>Created by Ian Miles Cheong. Copyright © 2026 Ian Miles Cheong. MIT License.</string>
<key>LSMinimumSystemVersion</key><string>15.0</string><key>LSApplicationCategoryType</key><string>public.app-category.graphics-design</string>
<key>NSHighResolutionCapable</key><true/><key>NSPrincipalClass</key><string>NSApplication</string><key>ATSApplicationFontsPath</key><string>Fonts</string>
<key>CFBundleDocumentTypes</key><array><dict><key>CFBundleTypeName</key><string>3D model</string><key>CFBundleTypeRole</key><string>Viewer</string><key>LSHandlerRank</key><string>Alternate</string>
<key>LSItemContentTypes</key><array><string>org.khronos.glb</string><string>org.khronos.gltf</string><string>public.geometry-definition-format</string><string>public.standard-tesselated-geometry-format</string><string>public.polygon-file-format</string><string>com.pixar.universal-scene-description-mobile</string><string>com.pixar.universal-scene-description</string></array></dict>
<dict><key>CFBundleTypeName</key><string>Folder</string><key>CFBundleTypeRole</key><string>Viewer</string><key>LSHandlerRank</key><string>None</string><key>LSItemContentTypes</key><array><string>public.folder</string></array></dict></array>
<key>UTImportedTypeDeclarations</key><array>
<dict><key>UTTypeIdentifier</key><string>org.khronos.glb</string><key>UTTypeDescription</key><string>glTF binary model</string><key>UTTypeConformsTo</key><array><string>public.data</string><string>public.3d-content</string></array><key>UTTypeTagSpecification</key><dict><key>public.filename-extension</key><array><string>glb</string></array><key>public.mime-type</key><array><string>model/gltf-binary</string></array></dict></dict>
<dict><key>UTTypeIdentifier</key><string>org.khronos.gltf</string><key>UTTypeDescription</key><string>glTF model</string><key>UTTypeConformsTo</key><array><string>public.json</string><string>public.3d-content</string></array><key>UTTypeTagSpecification</key><dict><key>public.filename-extension</key><array><string>gltf</string></array><key>public.mime-type</key><array><string>model/gltf+json</string></array></dict></dict></array>
</dict></plist>
P
plutil -lint "$C/Info.plist" > /dev/null
codesign --force --options runtime --sign "${SIGN:--}" "$STAGE/$NAME.app" 2> "$OUT/sign.log" || { cat "$OUT/sign.log"; exit 1; }
codesign --verify --strict "$STAGE/$NAME.app"
rm -rf "$OUT/$NAME.app"; mv "$STAGE/$NAME.app" "$OUT/"
echo "$OUT/$NAME.app $VERSION ($BUILD)"
