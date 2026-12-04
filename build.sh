#!/bin/zsh
# Builds Gklets.app, signs it ad hoc and installs it to ~/Applications.
# The bundle is assembled outside ~/Documents because iCloud adds extended
# attributes there that codesign rejects.
set -e
cd "${0:A:h}"
WORK=$(mktemp -d /tmp/gklets-build.XXXX)
APP="$WORK/Gklets.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -swift-version 5 -target arm64-apple-macos14 \
  -framework AppKit -framework AVFoundation -framework CoreImage \
  Sources/*.swift -o "$APP/Contents/MacOS/Gklets"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Gklets</string>
  <key>CFBundleDisplayName</key><string>Gklets</string>
  <key>CFBundleIdentifier</key><string>at.local.gklets</string>
  <key>CFBundleExecutable</key><string>Gklets</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>de</string></array>
  <key>NSCameraUsageDescription</key><string>Gklets shows the picture of a connected camera in a camera Gklet.</string>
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
# Sign with the local certificate if it exists (stable identity across builds, so
# firewalls like Little Snitch keep recognizing the app); otherwise sign ad hoc.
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
