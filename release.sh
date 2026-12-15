#!/bin/zsh
# Builds a notarized, ready-to-download Gklets-<version>.dmg in dist/.
#
# Needs (once):
#   • a "Developer ID Application" certificate in the login keychain
#   • notarization credentials stored under a profile name:
#       xcrun notarytool store-credentials "gklets-notary" --apple-id <Apple ID> --team-id <Team ID>
#     (use an app-specific password from account.apple.com)
#
# Steps: release build → notarize the app → staple → DMG with the app and an
# Applications link → sign the DMG → notarize the DMG → staple → Gatekeeper check.
set -e
cd "${0:A:h}"
PROFILE=${NOTARY_PROFILE:-gklets-notary}
VERSION=$(cat VERSION)
IDENTITY=$(security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application/{print $2; exit}')
[[ -n $IDENTITY ]] || { echo "❌ No valid \"Developer ID Application\" certificate in the keychain"; exit 1; }
OUT=$(mktemp -d /tmp/gklets-release.XXXX)
APP="$OUT/Gklets.app"
DMG="$OUT/Gklets-$VERSION.dmg"

notarize() {   # notarize <file>: submit, wait, show Apple's log if it was not accepted
  local result id state
  result=$(xcrun notarytool submit "$1" --keychain-profile "$PROFILE" --wait --output-format json)
  id=$(print -r -- "$result" | /usr/bin/plutil -extract id raw -o - -)
  state=$(print -r -- "$result" | /usr/bin/plutil -extract status raw -o - -)
  echo "   notarization of ${1:t}: $state"
  if [[ $state != Accepted ]]; then
    xcrun notarytool log "$id" --keychain-profile "$PROFILE"
    exit 1
  fi
}

echo "▸ Building Gklets $VERSION"
./build.sh --release "$OUT"

echo "▸ Notarizing the app (this usually takes a few minutes)"
ditto -c -k --keepParent "$APP" "$OUT/Gklets.zip"
notarize "$OUT/Gklets.zip"
xcrun stapler staple -q "$APP"

echo "▸ Creating the disk image"
mkdir "$OUT/dmg"
ditto "$APP" "$OUT/dmg/Gklets.app"
ln -s /Applications "$OUT/dmg/Applications"
hdiutil create -quiet -volname "Gklets $VERSION" -srcfolder "$OUT/dmg" -fs HFS+ -format UDZO "$DMG"
codesign --sign "$IDENTITY" --timestamp "$DMG"

echo "▸ Notarizing the disk image"
notarize "$DMG"
xcrun stapler staple -q "$DMG"

echo "▸ Checking with Gatekeeper"
spctl --assess --type execute --verbose "$APP"
spctl --assess --type open --context context:primary-signature --verbose "$DMG"

mkdir -p dist
cp "$DMG" dist/
rm -rf "$OUT"
SHA=$(shasum -a 256 "dist/Gklets-$VERSION.dmg" | cut -d' ' -f1)
echo "✅ dist/Gklets-$VERSION.dmg  (SHA-256: $SHA)"

# Homebrew: update the cask in the tap checkout next to this repo (committed, not pushed –
# push it only after the GitHub release with the DMG is published, or brew would get a 404).
TAP="$(dirname "$PWD")/homebrew-tap"
CASK="$TAP/Casks/gklets.rb"
if [ -f "$CASK" ]; then
  sed -i '' -e "s/^  version \".*\"/  version \"$VERSION\"/" -e "s/^  sha256 \".*\"/  sha256 \"$SHA\"/" "$CASK"
  git -C "$TAP" commit -q -am "Update Gklets to $VERSION" && echo "✅ Homebrew cask updated and committed in $TAP"
fi

echo
echo "Next steps:"
echo "  1. GitHub release v$VERSION with dist/Gklets-$VERSION.dmg (gh release create v$VERSION dist/Gklets-$VERSION.dmg)"
echo "  2. Then push the cask:  git -C \"$TAP\" push"
