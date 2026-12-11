#!/bin/bash
# Build 1-Min FreeSpace thành file .app (Universal: chạy trên cả Mac chip Apple và Mac chip Intel).
# Cần: macOS 14 trở lên, Command Line Tools (xcode-select --install) hoặc Xcode.
set -euo pipefail
cd "$(dirname "$0")"

NAME="1-Min FreeSpace"
EXE="FreeSpace"
BUNDLE_ID="io.github.1min-freespace"
VERSION="${VERSION:-1.0.0}"
APP="build/$NAME.app"

mkdir -p build
EXTRA=()
compile() {   # $1 = arm64 | x86_64
  swiftc -O -parse-as-library -target "$1-apple-macosx14.0" ${EXTRA[@]+"${EXTRA[@]}"} \
    -o "build/$EXE-$1" Sources/FreeSpace/*.swift
}

echo "• Biên dịch (arm64)…"
if ! compile arm64 2> build/compile.log; then
  # Một số bản Command Line Tools khai báo trùng module SwiftBridging: che bản trùng bằng overlay rồi build lại.
  if grep -q "SwiftBridging" build/compile.log; then
    : > build/empty.modulemap
    cat > build/vfs.yaml <<VFS
{ "version": 0, "case-sensitive": "false", "roots": [ { "type": "directory", "name": "/Library/Developer/CommandLineTools/usr/include/swift", "contents": [ { "type": "file", "name": "module.modulemap", "external-contents": "$PWD/build/empty.modulemap" } ] } ] }
VFS
    EXTRA=(-vfsoverlay build/vfs.yaml -Xcc -ivfsoverlay -Xcc build/vfs.yaml)
    compile arm64
  else
    cat build/compile.log; exit 1
  fi
fi
echo "• Biên dịch (x86_64)…"
compile x86_64
lipo -create -output "build/$EXE" "build/$EXE-arm64" "build/$EXE-x86_64"

echo "• Đóng gói $APP…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "build/$EXE" "$APP/Contents/MacOS/$EXE"

# Icon: tạo AppIcon.icns từ Icon/AppIcon.png (1024×1024)
ICONSET=build/AppIcon.iconset
rm -rf "$ICONSET"; mkdir -p "$ICONSET"
for sz in 16 32 128 256 512; do
  sips -z $sz $sz Icon/AppIcon.png --out "$ICONSET/icon_${sz}x${sz}.png" >/dev/null
  sips -z $((sz*2)) $((sz*2)) Icon/AppIcon.png --out "$ICONSET/icon_${sz}x${sz}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>$NAME</string>
  <key>CFBundleDisplayName</key><string>$NAME</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleExecutable</key><string>$EXE</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST

# Ký bằng chứng chỉ tự ký riêng của máy này (Signing/setup.sh tạo lần đầu).
# Chữ ký cố định giúp macOS giữ quyền Full Disk Access qua các lần build lại.
# Đặt SIGN=adhoc để bỏ qua bước này (khi đó mỗi lần build lại phải cấp lại quyền).
if [ "${SIGN:-local}" = "adhoc" ]; then
  codesign --force --sign - "$APP"
else
  KC="$PWD/Signing/signing.keychain-db"
  [ -f "$KC" ] || Signing/setup.sh
  security unlock-keychain -p "$(cat Signing/.kcpass)" "$KC"
  ORIG_KCS=()
  while IFS= read -r k; do k="${k#*\"}"; ORIG_KCS+=("${k%\"*}"); done < <(security list-keychains -d user)
  # codesign chỉ tìm chứng chỉ trong danh sách keychain của người dùng: thêm tạm, ký xong trả lại như cũ.
  trap 'security list-keychains -d user -s "${ORIG_KCS[@]}"' EXIT
  security list-keychains -d user -s "${ORIG_KCS[@]}" "$KC"
  codesign --force --sign "1-Min FreeSpace Local Signing" "$APP"
fi
echo "✓ Đã build: $APP"
