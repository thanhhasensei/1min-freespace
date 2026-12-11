#!/bin/bash
# Tạo file .zip để đăng lên GitHub Releases.
# Dùng: VERSION=1.0.0 ./release.sh
set -euo pipefail
cd "$(dirname "$0")"
VERSION="${VERSION:-1.0.0}"
NAME="1-Min FreeSpace"
VERSION="$VERSION" ./build.sh
mkdir -p dist
ZIP="dist/1-Min-FreeSpace-$VERSION.zip"
rm -f "$ZIP"
# ditto giữ nguyên chữ ký và thuộc tính của app (zip thường có thể làm hỏng chữ ký)
ditto -c -k --norsrc --noextattr --noqtn --keepParent "build/$NAME.app" "$ZIP"
echo "✓ $ZIP"
shasum -a 256 "$ZIP"
