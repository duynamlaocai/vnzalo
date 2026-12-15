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
  ios/main.m target/aarch64-apple-ios/release/libvnzalo_ios.a \
  -framework UIKit -framework Foundation -framework CoreGraphics \
  -framework QuartzCore -framework Metal -framework MetalKit \
  -framework Security -framework SystemConfiguration \
  -o "Payload/${APP_NAME}.app/${APP_NAME}"

sed -e "s/__APP_NAME__/${APP_NAME}/g" \
    -e "s/__VERSION__/${VERSION}/g" \
    -e "s/__BUILD_NUMBER__/${BUILD_NUMBER}/g" \
    ios/Info.plist.in > "Payload/${APP_NAME}.app/Info.plist"

ldid -Sios/entitlements.plist "Payload/${APP_NAME}.app/${APP_NAME}"
zip -qr "${IPA_NAME}" Payload
echo "Built ${IPA_NAME}"
