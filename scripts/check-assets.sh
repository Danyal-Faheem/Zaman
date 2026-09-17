#!/bin/sh
set -eu

command -v sips >/dev/null || {
  echo "sips is required to check asset dimensions" >&2
  exit 1
}

root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
app="$root/Zaman/Assets.xcassets/AppIcon.appiconset"
menu="$root/Zaman/Assets.xcassets/MenuBarIcon.imageset"

check() {
  expected=$1
  file=$2
  test -f "$file" || { echo "missing asset: $file" >&2; exit 1; }
  actual=$(sips -g pixelWidth -g pixelHeight "$file" 2>/dev/null | awk '/pixelWidth:/ {width=$2} /pixelHeight:/ {height=$2} END {print width "x" height}')
  test "$actual" = "$expected" || {
    echo "unexpected dimensions for $file: expected $expected, got $actual" >&2
    exit 1
  }
}

while read -r name size; do
  check "$size" "$app/$name"
done <<'EOF'
icon_16x16.png 16x16
icon_16x16@2x.png 32x32
icon_32x32.png 32x32
icon_32x32@2x.png 64x64
icon_128x128.png 128x128
icon_128x128@2x.png 256x256
icon_256x256.png 256x256
icon_256x256@2x.png 512x512
icon_512x512.png 512x512
icon_512x512@2x.png 1024x1024
EOF

while read -r name size; do
  check "$size" "$menu/$name"
done <<'EOF'
menubar_icon.png 18x18
menubar_icon@2x.png 36x36
menubar_icon@3x.png 54x54
EOF
