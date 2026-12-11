#!/bin/bash
# Tạo một keychain riêng (chỉ trong thư mục này) chứa chứng chỉ tự ký để ký 1-Min FreeSpace.
# Chữ ký cố định giúp macOS nhận ra mọi bản build là cùng một app, nên không mất quyền Full Disk Access.
# Không đụng tới keychain đăng nhập của bạn.
set -euo pipefail
cd "$(dirname "$0")"
KC="$PWD/signing.keychain-db"
NAME="1-Min FreeSpace Local Signing"
[ -f "$KC" ] && { echo "Đã có $KC"; exit 0; }
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
/usr/bin/openssl rand -hex 16 > .kcpass; chmod 600 .kcpass
PASS=$(cat .kcpass)
cat > "$TMP/cert.cnf" <<CNF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
CNF
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$TMP/cert.cnf" \
  -keyout "$TMP/key.pem" -out "$TMP/cert.pem" 2>/dev/null
/usr/bin/openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" \
  -name "$NAME" -out "$TMP/id.p12" -passout pass:"$PASS"
security create-keychain -p "$PASS" "$KC"
security set-keychain-settings "$KC"          # không tự khóa
security import "$TMP/id.p12" -k "$KC" -P "$PASS" -T /usr/bin/codesign
security set-key-partition-list -S apple-tool:,apple: -s -k "$PASS" "$KC" >/dev/null
echo "Đã tạo chứng chỉ \"$NAME\" trong $KC"
