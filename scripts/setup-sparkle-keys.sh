#!/usr/bin/env bash
# Generates (or reuses) CoCo's Sparkle 2 EdDSA signing keypair in the macOS login Keychain,
# uploads the private key straight to the GitHub Actions secret SPARKLE_EDDSA_KEY without
# ever printing it, and prints ONLY the public key for SPARKLE_PUBLIC_ED_KEY.
set -euo pipefail

ACCOUNT="com.reix.coco"
KEYCHAIN_SERVICE="https://sparkle-project.org"
REPO="eliorodr2104/CoCo"
SECRET_NAME="SPARKLE_EDDSA_KEY"
BIN_DIR=".build/DerivedData/SourcePackages/artifacts/sparkle/Sparkle/bin"
GENERATE_KEYS="$BIN_DIR/generate_keys"

echo "==> Checking Sparkle CLI tools..."
if [[ ! -x "$GENERATE_KEYS" ]]; then
  echo "    Resolving Swift packages to download Sparkle tools..."
  xcodebuild -resolvePackageDependencies \
    -project CoCo.xcodeproj \
    -scheme CoCo \
    -derivedDataPath .build/DerivedData >/dev/null
fi

[[ -x "$GENERATE_KEYS" ]] || {
  echo "error: generate_keys not found at $GENERATE_KEYS" >&2
  exit 1
}

echo "==> Checking macOS Keychain for existing key ($ACCOUNT)..."
if security find-generic-password -s "$KEYCHAIN_SERVICE" -a "$ACCOUNT" >/dev/null 2>&1; then
  echo "    Existing EdDSA key found in Keychain — reusing it (nothing overwritten)."
else
  echo "    No key found — generating a new EdDSA keypair directly in Keychain..."
  "$GENERATE_KEYS" --account "$ACCOUNT" >/dev/null
  echo "    Saved securely in your macOS login Keychain (service: $KEYCHAIN_SERVICE, account: $ACCOUNT)."
fi

PUBLIC_KEY="$("$GENERATE_KEYS" -p --account "$ACCOUNT" | tr -d '[:space:]')"
[[ -n "$PUBLIC_KEY" ]] || {
  echo "error: could not read public key from Keychain" >&2
  exit 1
}

if command -v gh >/dev/null 2>&1; then
  echo "==> Uploading private key directly from Keychain to GitHub secret $SECRET_NAME ($REPO)..."
  security find-generic-password -s "$KEYCHAIN_SERVICE" -a "$ACCOUNT" -w \
    | gh secret set "$SECRET_NAME" --repo "$REPO"
  echo "    GitHub secret $SECRET_NAME updated (private key was never printed)."
else
  echo "warning: 'gh' CLI not found. Install/authenticate it and run:" >&2
  echo "  security find-generic-password -s $KEYCHAIN_SERVICE -a $ACCOUNT -w | gh secret set $SECRET_NAME --repo $REPO" >&2
fi

echo
echo "=== DONE ==="
echo "Your PUBLIC EdDSA key (safe to share / commit in SPARKLE_PUBLIC_ED_KEY):"
echo "$PUBLIC_KEY"
echo
echo "Tip: Keep your macOS Keychain backed up (iCloud Keychain / Time Machine)."
echo "If you ever want an offline backup of the private key, run:"
echo "  $GENERATE_KEYS --account $ACCOUNT -x sparkle-private-backup.key"
