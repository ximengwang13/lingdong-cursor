#!/usr/bin/env bash
set -euo pipefail

IDENTITY_NAME="${CODE_SIGN_IDENTITY:-Lingdong Cursor Local Code Signing}"
KEYCHAIN_PATH="${CODE_SIGN_KEYCHAIN:-$HOME/Library/Keychains/lingdong-cursor-dev-signing.keychain-db}"
KEYCHAIN_PASSWORD="${CODE_SIGN_KEYCHAIN_PASSWORD:-lingdong-cursor-dev}"
P12_PASSWORD="${CODE_SIGN_P12_PASSWORD:-lingdong-cursor-dev-p12}"
KEYCHAIN_DIR="$(dirname "$KEYCHAIN_PATH")"
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/lingdong-cursor-signing.XXXXXX")"

cleanup() {
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

add_keychain_to_search_list() {
  local keychain="$1"
  local current_keychains=()
  local existing

  while IFS= read -r existing; do
    existing="${existing#\"}"
    existing="${existing%\"}"
    [[ -n "$existing" ]] && current_keychains+=("$existing")
  done < <(security list-keychains -d user | sed 's/^[[:space:]]*"//; s/"$//')

  for existing in "${current_keychains[@]}"; do
    if [[ "$existing" == "$keychain" ]]; then
      return
    fi
  done

  security list-keychains -d user -s "$keychain" "${current_keychains[@]}"
}

mkdir -p "$KEYCHAIN_DIR"

if [[ ! -f "$KEYCHAIN_PATH" ]]; then
  security create-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN_PATH"
fi

security set-keychain-settings -lut 21600 "$KEYCHAIN_PATH"
security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN_PATH"
add_keychain_to_search_list "$KEYCHAIN_PATH"

if security find-identity -v -p codesigning "$KEYCHAIN_PATH" 2>/dev/null | grep -Fq "\"$IDENTITY_NAME\""; then
  security set-key-partition-list \
    -S apple-tool:,apple:,codesign: \
    -s \
    -k "$KEYCHAIN_PASSWORD" \
    "$KEYCHAIN_PATH" >/dev/null 2>&1 || true

  echo "Local signing identity already exists: $IDENTITY_NAME"
  echo "Keychain: $KEYCHAIN_PATH"
  exit 0
fi

EXISTING_CERTIFICATE="$TMP_DIR/existing-codesign.crt"
if security find-certificate -c "$IDENTITY_NAME" -p "$KEYCHAIN_PATH" > "$EXISTING_CERTIFICATE" 2>/dev/null; then
  security add-trusted-cert \
    -r trustRoot \
    -p codeSign \
    -k "$KEYCHAIN_PATH" \
    "$EXISTING_CERTIFICATE" >/dev/null 2>&1 || true

  if security find-identity -v -p codesigning "$KEYCHAIN_PATH" 2>/dev/null | grep -Fq "\"$IDENTITY_NAME\""; then
    security set-key-partition-list \
      -S apple-tool:,apple:,codesign: \
      -s \
      -k "$KEYCHAIN_PASSWORD" \
      "$KEYCHAIN_PATH" >/dev/null 2>&1 || true

    echo "Trusted existing local signing identity: $IDENTITY_NAME"
    echo "Keychain: $KEYCHAIN_PATH"
    exit 0
  fi

  security delete-certificate -c "$IDENTITY_NAME" "$KEYCHAIN_PATH" >/dev/null 2>&1 || true
fi

OPENSSL_CONFIG="$TMP_DIR/codesign.cnf"
PRIVATE_KEY="$TMP_DIR/codesign.key"
CERTIFICATE="$TMP_DIR/codesign.crt"
P12_FILE="$TMP_DIR/codesign.p12"

cat > "$OPENSSL_CONFIG" <<EOF
[ req ]
prompt = no
distinguished_name = subject
x509_extensions = codesign

[ subject ]
CN = $IDENTITY_NAME

[ codesign ]
basicConstraints = critical,CA:TRUE
keyUsage = critical,digitalSignature,keyCertSign
extendedKeyUsage = critical,codeSigning
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid
EOF

openssl req \
  -new \
  -newkey rsa:2048 \
  -nodes \
  -x509 \
  -days 3650 \
  -config "$OPENSSL_CONFIG" \
  -keyout "$PRIVATE_KEY" \
  -out "$CERTIFICATE" >/dev/null 2>&1

openssl pkcs12 \
  -export \
  -name "$IDENTITY_NAME" \
  -inkey "$PRIVATE_KEY" \
  -in "$CERTIFICATE" \
  -out "$P12_FILE" \
  -passout "pass:$P12_PASSWORD" >/dev/null 2>&1

security import "$P12_FILE" \
  -k "$KEYCHAIN_PATH" \
  -P "$P12_PASSWORD" \
  -T /usr/bin/codesign \
  -T /usr/bin/security >/dev/null

security add-trusted-cert \
  -r trustRoot \
  -p codeSign \
  -k "$KEYCHAIN_PATH" \
  "$CERTIFICATE" >/dev/null

security set-key-partition-list \
  -S apple-tool:,apple:,codesign: \
  -s \
  -k "$KEYCHAIN_PASSWORD" \
  "$KEYCHAIN_PATH" >/dev/null 2>&1 || true

if ! security find-identity -v -p codesigning "$KEYCHAIN_PATH" 2>/dev/null | grep -Fq "\"$IDENTITY_NAME\""; then
  echo "error: failed to create a valid local code signing identity." >&2
  echo "error: open Keychain Access and check $KEYCHAIN_PATH if this repeats." >&2
  exit 1
fi

echo "Created local signing identity: $IDENTITY_NAME"
echo "Keychain: $KEYCHAIN_PATH"
echo "Future scripts/build_app.sh runs will use this identity automatically."
