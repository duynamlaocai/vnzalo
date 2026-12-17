#!/usr/bin/env bash
set -euo pipefail

APP_NAME="Vnzalo"
VERSION="$(grep -m1 '^version' Cargo.toml | sed -E 's/.*"([^"]+)".*/\1/')"
BUILD_NUMBER="${GITHUB_RUN_NUMBER:-1}"
IPA_NAME="${APP_NAME}-v${VERSION}-ios15-trollstore.ipa"

rustup target add aarch64-apple-ios >/dev/null
cargo build --release --target aarch64-apple-ios

SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
rm -rf Payload "${IPA_NAME}"
mkdir -p "Payload/${APP_NAME}.app"

xcrun --sdk iphoneos clang -arch arm64 -isysroot "${SDK}" -miphoneos-version-min=15.0 \
  -fobjc-arc ios/main.m target/aarch64-apple-ios/release/libvnzalo_ios.a \
  -framework UIKit -framework Foundation -framework CoreGraphics \
  -framework QuartzCore -framework Metal -framework MetalKit \
  -framework Security -framework SystemConfiguration \
  -o "Payload/${APP_NAME}.app/${APP_NAME}"

sed -e "s/__APP_NAME__/${APP_NAME}/g" \
    -e "s/__VERSION__/${VERSION}/g" \
    -e "s/__BUILD_NUMBER__/${BUILD_NUMBER}/g" \
    ios/Info.plist.in > "Payload/${APP_NAME}.app/Info.plist"

# Compile AppIcon into Assets.car + icon PNGs
xcrun actool ios/Assets.xcassets \
  --compile "Payload/${APP_NAME}.app" \
  --platform iphoneos \
  --minimum-deployment-target 15.0 \
  --app-icon AppIcon \
  --output-partial-info-plist /tmp/assetcatalog_generated_info.plist || true

# Ensure AppIcon PNGs exist even if actool skips loose PNGs
ICON_SRC="ios/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
if [ -f "${ICON_SRC}" ]; then
  sips -z 120 120 "${ICON_SRC}" --out "Payload/${APP_NAME}.app/AppIcon60x60@2x.png" >/dev/null
  sips -z 180 180 "${ICON_SRC}" --out "Payload/${APP_NAME}.app/AppIcon60x60@3x.png" >/dev/null
  sips -z 152 152 "${ICON_SRC}" --out "Payload/${APP_NAME}.app/AppIcon76x76@2x~ipad.png" >/dev/null
fi

ldid -Sios/entitlements.plist "Payload/${APP_NAME}.app"
zip -qr "${IPA_NAME}" Payload
echo "Built ${IPA_NAME}"
