#!/usr/bin/env bash
# Signs a .dmg for Sparkle and writes the appcast.xml that offers it.
#
#   SPARKLE_EDDSA_KEY=<private key> SIGN_UPDATE=<path> \
#     scripts/build-appcast.sh <App.app> <App.dmg> <download URL> <appcast.xml> [notes.txt]
#
# SPARKLE_EDDSA_KEY  what `generate_keys -x` exports. Only ever read from the environment.
# SIGN_UPDATE        Sparkle's bin/sign_update, from the resolved package.
# notes.txt          highlights in plain text, one a line as `Name: what it is`.
#
# The signature is then checked with the public key inside the app, as the copies already out
# there will do: a secret that is not the pair of that key stops here and not on their screens.
set -euo pipefail

die() { echo "error: $*" >&2; exit 1; }

[[ $# -ge 4 && $# -le 5 ]] || die "usage: $0 <App.app> <App.dmg> <download URL> <appcast.xml> [notes.txt]"
app=${1%/} dmg=$2 url=$3 out=$4 notes=${5:-}

[[ -f $app/Contents/Info.plist ]] || die "not an app bundle: $app"
[[ -f $dmg ]] || die "no such disk image: $dmg"
[[ $url == https://* ]] || die "the download URL must be https: $url"
[[ -n ${SPARKLE_EDDSA_KEY:-} ]] || die "SPARKLE_EDDSA_KEY is not set"
[[ -x ${SIGN_UPDATE:-} ]] || die "SIGN_UPDATE is not Sparkle's sign_update: ${SIGN_UPDATE:-unset}"

plist() { /usr/libexec/PlistBuddy -c "Print :$1" "$app/Contents/Info.plist" 2>/dev/null || true; }
escape() { sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' -e 's/"/\&quot;/g'; }

version=$(plist CFBundleShortVersionString)
build=$(plist CFBundleVersion)
system=$(plist LSMinimumSystemVersion)
key=$(plist SUPublicEDKey)
[[ -n $version && -n $build ]] || die "the app has no version"
[[ -n $key ]] || die "the app has no SUPublicEDKey: set SPARKLE_PUBLIC_ED_KEY in the project"

signature=$(printf '%s' "$SPARKLE_EDDSA_KEY" | "$SIGN_UPDATE" --ed-key-file - -p "$dmg")
[[ $signature =~ ^[A-Za-z0-9+/]{86}==$ ]] || die "sign_update gave no signature"

xcrun swift - "$dmg" "$signature" "$key" <<'SWIFT' || die "SPARKLE_EDDSA_KEY is not the pair of the app's SUPublicEDKey"
import CryptoKit
import Foundation
let words = CommandLine.arguments.suffix(3).map { $0 }
guard let file = try? Data(contentsOf: URL(fileURLWithPath: words[0]), options: .mappedIfSafe),
      let signature = Data(base64Encoded: words[1]), let raw = Data(base64Encoded: words[2]),
      let key = try? Curve25519.Signing.PublicKey(rawRepresentation: raw),
      key.isValidSignature(signature, for: file) else { exit(1) }
SWIFT

{
  cat <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>CoCo</title>
    <item>
      <title>CoCo $(printf '%s' "$version" | escape)</title>
      <pubDate>$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')</pubDate>
      <sparkle:version>$(printf '%s' "$build" | escape)</sparkle:version>
      <sparkle:shortVersionString>$(printf '%s' "$version" | escape)</sparkle:shortVersionString>
XML
  [[ -z $system ]] || echo "      <sparkle:minimumSystemVersion>$system</sparkle:minimumSystemVersion>"
  if [[ -n $notes && -f $notes ]]; then
    echo "      <description sparkle:format=\"plain-text\">$(escape <"$notes")</description>"
  fi
  cat <<XML
      <enclosure url="$(printf '%s' "$url" | escape)" length="$(stat -f %z "$dmg")" type="application/octet-stream" sparkle:edSignature="$signature" />
    </item>
  </channel>
</rss>
XML
} >"$out.partial"
xmllint --noout "$out.partial" || die "the appcast is not valid XML"
mv "$out.partial" "$out"
echo "$out"
