#!/bin/sh
set -eu

command -v rsvg-convert >/dev/null || {
  echo "rsvg-convert is required to regenerate assets" >&2
  exit 1
}

root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
app="$root/Zaman/Assets.xcassets/AppIcon.appiconset"
menu="$root/Zaman/Assets.xcassets/MenuBarIcon.imageset"

while read -r name size; do
  rsvg-convert -w "$size" -h "$size" "$root/scripts/zaman-assets.svg" -o "$app/$name"
done <<'EOF'
icon_16x16.png 16
icon_16x16@2x.png 32
icon_32x32.png 32
icon_32x32@2x.png 64
icon_128x128.png 128
icon_128x128@2x.png 256
icon_256x256.png 256
icon_256x256@2x.png 512
icon_512x512.png 512
icon_512x512@2x.png 1024
EOF

while read -r name size; do
  rsvg-convert -w "$size" -h "$size" "$root/scripts/zaman-menubar.svg" -o "$menu/$name"
done <<'EOF'
menubar_icon.png 18
menubar_icon@2x.png 36
menubar_icon@3x.png 54
EOF
