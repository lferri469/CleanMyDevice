#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP="$ROOT/CleanMyDevice.app"
BUILD="$ROOT/build"
NAME="CleanMyDevice"

rm -rf "$APP" "$BUILD"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$BUILD"

echo "==> Compilazione"
typeset -a files
files=("${(@f)$(find "$ROOT/Sources/Core" "$ROOT/Sources/Services" "$ROOT/Sources/Backend" "$ROOT/Sources/AppKit" -name '*.swift')}")
files+=("$ROOT/Sources/App/SelfTest.swift")
clang -O2 -c "$ROOT/Sources/Core/RawExtentMap.c" -o "$BUILD/RawExtentMap.o"
swiftc -O -swift-version 5 "${files[@]}" "$BUILD/RawExtentMap.o" -o "$APP/Contents/MacOS/$NAME"

echo "==> Risorse web"
cp -R "$ROOT/Resources/web" "$APP/Contents/Resources/web"
cp "$ROOT/Resources/privileged_file_search.py" "$APP/Contents/Resources/privileged_file_search.py"

echo "==> Icona"
if [[ ! -f "$ROOT/Resources/AppIcon.icns" ]]; then
  swift "$ROOT/Tools/IconGen.swift" "$BUILD/icon-1024.png"
  mkdir -p "$BUILD/AppIcon.iconset"
  typeset -a specs=(
    "16 icon_16x16"
    "32 icon_16x16@2x"
    "32 icon_32x32"
    "64 icon_32x32@2x"
    "128 icon_128x128"
    "256 icon_128x128@2x"
    "256 icon_256x256"
    "512 icon_256x256@2x"
    "512 icon_512x512"
    "1024 icon_512x512@2x"
  )
  for spec in "${specs[@]}"; do
    px="${spec%% *}"
    file="${spec##* }"
    sips -z "$px" "$px" "$BUILD/icon-1024.png" --out "$BUILD/AppIcon.iconset/$file.png" >/dev/null
  done
  iconutil -c icns "$BUILD/AppIcon.iconset" -o "$ROOT/Resources/AppIcon.icns"
fi
cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

echo "==> Info.plist"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDisplayName</key><string>CleanMyDevice</string>
    <key>CFBundleName</key><string>CleanMyDevice</string>
    <key>CFBundleExecutable</key><string>CleanMyDevice</string>
    <key>CFBundleIdentifier</key><string>com.cleanmydevice.app</string>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.6.1</string>
    <key>CFBundleVersion</key><string>8</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
    <key>LSMultipleInstancesProhibited</key><true/>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
    <key>NSHumanReadableCopyright</key><string>© 2026 CleanMyDevice. Progetto indipendente clean-room.</string>
    <key>NSDesktopFolderUsageDescription</key><string>CleanMyDevice analizza i file grandi e i duplicati sul Desktop su tua richiesta.</string>
    <key>NSDocumentsFolderUsageDescription</key><string>CleanMyDevice analizza documenti e file grandi su tua richiesta.</string>
    <key>NSDownloadsFolderUsageDescription</key><string>CleanMyDevice analizza i download e i file grandi su tua richiesta.</string>
    <key>NSPicturesFolderUsageDescription</key><string>CleanMyDevice analizza immagini e duplicati su tua richiesta.</string>
    <key>NSRemovableVolumesUsageDescription</key><string>CleanMyDevice analizza volumi esterni per il recupero dati su tua richiesta.</string>
    <key>NSAppleEventsUsageDescription</key><string>CleanMyDevice usa Finder solo come fallback per svuotare il Cestino quando i permessi diretti non sono disponibili.</string>
</dict>
</plist>
PLIST

# Firma con identità locale stabile: macOS (TCC) ricorda i permessi tra una build e l'altra.
# Senza questa identità ogni build ha un cdhash diverso e i permessi vengono richiesti di nuovo.
SIGN_DIR="$HOME/Library/Application Support/CleanMyDevice/signing"
SIGN_KC="$SIGN_DIR/cmd-signing.keychain-db"
SIGN_ID="767A46639D796867DE774B4301E85126BAC09DC8"
if [[ -f "$SIGN_KC" ]] && ! security list-keychains -d user | grep -q "cmd-signing"; then
  eval "set -- $(security list-keychains -d user | tr '\n' ' ')"
  security list-keychains -d user -s "$@" "$SIGN_KC"
fi
if [[ -f "$SIGN_KC" ]] && security unlock-keychain -p cmdlocal "$SIGN_KC" 2>/dev/null \
   && codesign --force --deep --keychain "$SIGN_KC" --sign "$SIGN_ID" "$APP" 2>/dev/null; then
  echo "==> Firma locale stabile (CleanMyDevice Local Signing)"
else
  echo "==> Firma ad-hoc (identità locale non disponibile: i permessi potrebbero essere richiesti a ogni build)"
  codesign --force --deep --sign - "$APP" >/dev/null
fi
plutil -lint "$APP/Contents/Info.plist" >/dev/null

echo ""
echo "Build completata: $APP"
echo "Avvio: open \"$APP\""
echo "Test:  \"$APP/Contents/MacOS/CleanMyDevice\" --self-test"
