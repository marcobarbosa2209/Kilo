#!/usr/bin/env bash
# Kilo simulator helper. Usage:
#   tool/kilo/sim.sh build            build the develop flavour for the simulator
#   tool/kilo/sim.sh run [entry]      build, install and launch (entry defaults to lib/main.dart)
#   tool/kilo/sim.sh shot <name>      screenshot to $KILO_SHOTS/<name>.png
#   tool/kilo/sim.sh dark|light       switch the simulator appearance
set -euo pipefail
cd "$(dirname "$0")/../.."
UDID="${KILO_SIM:-$(xcrun simctl list devices | grep 'Kilo - iPhone 18 Pro' | grep -oE '[0-9A-F-]{36}' | head -1)}"
SHOTS="${KILO_SHOTS:-/tmp/kilo-shots}"
BID=app.kilo.gym.develop
mkdir -p "$SHOTS"
case "${1:-}" in
  build|run)
    # `flutter build ios --simulator` targets a generic destination (arm64 and
    # x86_64), and Xcode 27's lipo rejects Flutter's two-arch check. Configure
    # with Flutter, then build for this simulator only with xcodebuild.
    fvm flutter build ios --config-only --simulator --debug --flavor develop -t "${2:-lib/main.dart}" >/dev/null
    (cd ios && xcodebuild -quiet -workspace Runner.xcworkspace -scheme develop \
      -configuration Debug-develop -sdk iphonesimulator \
      -destination "id=$UDID" -derivedDataPath ../build/ios/dd build) \
      | grep -E "error:|BUILD FAILED" && exit 1
    [ "$1" = build ] && exit 0
    APP=build/ios/dd/Build/Products/Debug-develop-iphonesimulator/Runner.app
    xcrun simctl terminate "$UDID" "$BID" 2>/dev/null || true
    xcrun simctl install "$UDID" "$APP"
    xcrun simctl launch "$UDID" "$BID" ;;
  shot)
    xcrun simctl io "$UDID" screenshot "$SHOTS/$2.png" >/dev/null && echo "$SHOTS/$2.png" ;;
  dark|light)
    xcrun simctl ui "$UDID" appearance "$1" ;;
  *) sed -n '2,7p' "$0"; exit 1 ;;
esac
