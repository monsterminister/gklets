#!/bin/zsh
# Creates Resources/AppIcon.icns from Tools/make_icon.swift
set -e
cd "${0:A:h}/.."
T=$(mktemp -d /tmp/nurdlets-icon.XXXX)
swift Tools/make_icon.swift "$T/icon_1024.png" >/dev/null
SET="$T/AppIcon.iconset"; mkdir "$SET"
for s in 16 32 128 256 512; do
  sips -z $s $s "$T/icon_1024.png" --out "$SET/icon_${s}x${s}.png" >/dev/null
  d=$((s*2)); sips -z $d $d "$T/icon_1024.png" --out "$SET/icon_${s}x${s}@2x.png" >/dev/null
done
mkdir -p Resources
iconutil -c icns "$SET" -o Resources/AppIcon.icns
cp "$T/icon_1024.png" Resources/AppIcon.png
rm -rf "$T"
echo "✅ Resources/AppIcon.icns created"
