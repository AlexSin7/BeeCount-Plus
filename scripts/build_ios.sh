#!/usr/bin/env bash
source "$(dirname "$0")/common"
scripts/bootstrap.sh
if ! git -C "$app" apply -R --check "$root/patches/ios-scene.patch" 2>/dev/null; then
  git -C "$app" apply "$root/patches/ios-scene.patch"
fi
cd "$app"
flutter build ios --release --no-codesign --no-pub --config-only
cd ios
pod install
# Match the host Runner's existing minimum without editing generated Pod targets.
derived=$(mktemp -d "${TMPDIR:-/tmp}/BeeCountPlus.XXXXXXXX")
echo "独立构建目录 $derived"
xcodebuild -workspace Runner.xcworkspace -scheme Runner -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath "$derived" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO IPHONEOS_DEPLOYMENT_TARGET=15.5 build
product="$derived/Build/Products/Release-iphoneos/Runner.app"
for binary in Runner Frameworks/App.framework/App Frameworks/Flutter.framework/Flutter; do
  test -s "$product/$binary"
  xcrun lipo -verify_arch arm64 "$product/$binary"
done
plutil -extract CFBundleIdentifier raw "$product/Info.plist"
mkdir -p "$root/artifacts"
archive=$(mktemp -d "$root/artifacts/ios.XXXXXXXX")
ditto --norsrc --noextattr --noqtn "$product" "$archive/Runner.app"
ditto -c -k --keepParent --norsrc --noextattr --noqtn "$archive/Runner.app" "$archive/Runner-unsigned.zip"
unzip -tq "$archive/Runner-unsigned.zip"
shasum -a 256 "$archive/Runner-unsigned.zip"
echo "未签名，仅供构建验证 $archive"
