#!/bin/zsh
# Builds Gklets.app.
#   ./build.sh                    development build: signed with the local certificate
#                                 (or ad hoc), installed to ~/Applications and started
#   ./build.sh --release <dir>    release build: signed with your Developer ID (hardened
#                                 runtime, secure timestamp), written to <dir>, not installed
#                                 – used by release.sh
# The bundle is assembled outside ~/Documents because iCloud adds extended
# attributes there that codesign rejects.
set -e
cd "${0:A:h}"
RELEASE_DIR=""
if [[ $1 == --release ]]; then
  RELEASE_DIR=${2:?usage: ./build.sh --release <output folder>}
fi
VERSION=$(cat VERSION)
BUILD=$(git rev-list --count HEAD 2>/dev/null || echo 1)
WORK=$(mktemp -d /tmp/gklets-build.XXXX)
APP="$WORK/Gklets.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -swift-version 5 -target arm64-apple-macos14 \
  -framework AppKit \
  Sources/*.swift -o "$APP/Contents/MacOS/Gklets"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Gklets</string>
  <key>CFBundleDisplayName</key><string>Gklets</string>
  <key>CFBundleIdentifier</key><string>io.github.monsterminister.gklets</string>
  <key>CFBundleExecutable</key><string>Gklets</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD</string>
  <key>NSHumanReadableCopyright</key><string>© 2026 Martin Schenk · MIT License</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>de</string></array>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
[[ -f Resources/AppIcon.icns ]] || ./Tools/make_icns.sh
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp -R Defaults/scripts "$APP/Contents/Resources/scripts"   # default scripts for fresh installs
cp -R Defaults/images "$APP/Contents/Resources/images"     # sample pictures for the image examples
cp Defaults/config.json "$APP/Contents/Resources/config.json"   # commented example config
cp -R Localization/*.lproj "$APP/Contents/Resources/"   # UI translations
# Release: sign with the Developer ID certificate, hardened runtime and timestamp
# (required for notarization), hand the app to release.sh and stop here.
if [[ -n $RELEASE_DIR ]]; then
  IFS=$'\t' read -r IDENTITY IDENTITY_NAME <<< "$(./Tools/developer-id.sh)"   # hash and name of the newest one
  [[ -n $IDENTITY ]] || { echo "❌ No valid \"Developer ID Application\" certificate in the keychain"; exit 1; }
  codesign --force --options runtime --timestamp --sign "$IDENTITY" "$APP"
  codesign --verify --strict --verbose=2 "$APP"
  mkdir -p "$RELEASE_DIR"
  rm -rf "$RELEASE_DIR/Gklets.app"
  ditto "$APP" "$RELEASE_DIR/Gklets.app"
  rm -rf "$WORK"
  echo "✅ Release build $VERSION ($BUILD) signed with: $IDENTITY_NAME"
  exit 0
fi

# Development: sign with the local certificate if it exists (stable identity across
# builds, so firewalls like Little Snitch keep recognizing the app); otherwise ad hoc.
# Create the certificate once with: ./Tools/make_signing_cert.sh
CERT_NAME="Gklets Local Code Signing"
CERT_HASH=$(security find-certificate -c "$CERT_NAME" -Z 2>/dev/null | awk '/SHA-1/{print $3; exit}')
if [[ -n $CERT_HASH ]]; then
  codesign --force --sign "$CERT_HASH" "$APP"
else
  codesign --force --sign - "$APP"
fi

# Install (stop the running instance, replace it, start again).
# If launch at login (LaunchAgent) is active, the job is unloaded while copying –
# otherwise launchd restarts the half-copied app and it fails the signature check.
DOMAIN="gui/$(id -u)"
PLIST=~/Library/LaunchAgents/at.local.gklets.plist
if [[ -f $PLIST ]]; then
  launchctl bootout "$DOMAIN/at.local.gklets" 2>/dev/null || true
fi
pkill -x Gklets || true
sleep 0.5
mkdir -p ~/Applications
rm -rf ~/Applications/Gklets.app
ditto "$APP" ~/Applications/Gklets.app
rm -rf "$WORK"
codesign -v ~/Applications/Gklets.app
if [[ -f $PLIST ]]; then
  launchctl bootstrap "$DOMAIN" "$PLIST"   # RunAtLoad starts the app, launchd keeps it alive
else
  open ~/Applications/Gklets.app
fi
echo "✅ ~/Applications/Gklets.app installed and started"
