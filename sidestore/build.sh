#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."; root=$PWD
source "$root/scripts/common"
version=${1:?version}; build=${2:?build}
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && $build =~ ^[1-9][0-9]*$ ]] || fail '无效版本号'
[[ $sha = $(git rev-parse HEAD:upstream/BeeCount) ]] || fail '只能使用已锁定版本'
app=$(mktemp -d "$root/.run/phone.XXXXXXXX")
git clone --quiet --local --no-checkout "$up" "$app"
git -C "$app" checkout --quiet --detach "$sha"
git -C "$app" apply "$root/patches/bridge.patch"
if ! git -C "$app" apply -R --check "$root/patches/ios-scene.patch" 2>/dev/null; then
  git -C "$app" apply "$root/patches/ios-scene.patch"
fi
python3 sidestore/identity.py "$app" "$version" "$build"
cd "$app"
flutter pub get ${PLUS_OFFLINE:+--offline}
flutter build ios --release --no-codesign --no-pub --config-only
cd ios
pod install
derived=$(mktemp -d "${TMPDIR:-/tmp}/PlusPhone.XXXXXXXX")
xcodebuild -quiet -workspace Runner.xcworkspace -scheme Runner -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath "$derived" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO IPHONEOS_DEPLOYMENT_TARGET=15.5 build
product="$derived/Build/Products/Release-iphoneos/Runner.app"
for file in Runner Frameworks/App.framework/App Frameworks/Flutter.framework/Flutter PlugIns/BeeCountWidgetExtension.appex/BeeCountWidgetExtension; do xcrun lipo -verify_arch arm64 "$product/$file"; done
out="$root/artifacts/phone-$version-$build"
mkdir "$out"; mkdir "$out/Payload"
ditto --norsrc --noextattr --noqtn "$product" "$out/Payload/Runner.app"
cp "$root"/{LICENSE,LICENSE_EN,NOTICE.md,THIRD-PARTY-NOTICES.md} "$out/Payload/Runner.app/"
widget="$out/Payload/Runner.app/PlugIns/BeeCountWidgetExtension.appex/Info.plist"
plutil -replace CFBundleShortVersionString -string "$version" "$widget"
plutil -replace CFBundleVersion -string "$build" "$widget"
cp "$app/icon.png" "$out/"
cd "$out"; ditto -c -k --keepParent --norsrc --noextattr --noqtn Payload "LedgerLab-$version.ipa"
unzip -tq "LedgerLab-$version.ipa"; shasum -a 256 *.ipa
