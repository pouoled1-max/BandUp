#!/usr/bin/env bash
# Boots an iPhone simulator, installs the app and captures one screenshot per screen.
# The app reads the "-screenshot <screen>" launch argument and opens that screen with demo data.
set -uo pipefail
APP="$1"
OUT="$2"
BUNDLE="com.almalki.bandup"
mkdir -p "$OUT"

UDID=$(python3 "$(dirname "$0")/pick_simulator.py")
if [ -z "$UDID" ]; then exit 1; fi
echo "Using simulator $UDID"

xcrun simctl boot "$UDID" || true
xcrun simctl bootstatus "$UDID" -b
xcrun simctl status_bar "$UDID" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 || true
xcrun simctl install "$UDID" "$APP"

shoot () {
  local screen="$1" name="$2"
  xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
  xcrun simctl launch "$UDID" "$BUNDLE" -screenshot "$screen" >/dev/null
  sleep 4
  # The build server is slow. Wait until the app has drawn something (an empty screen is a small file).
  local tries=0
  while [ $tries -lt 12 ]; do
    xcrun simctl io "$UDID" screenshot "$OUT/$name.png" >/dev/null 2>&1
    [ "$(stat -f%z "$OUT/$name.png")" -gt 110000 ] && break
    tries=$((tries + 1)); sleep 3
  done
  [ $tries -gt 0 ] && echo "$name needed $tries extra waits"
  sleep 1
  xcrun simctl io "$UDID" screenshot "$OUT/$name.png" >/dev/null && echo "captured $name"
}

xcrun simctl ui "$UDID" appearance light || true
for s in today week practice skill-writing reading reading-word reading-review listening listening-map listening-review writing writing-chart writing-process writing-maps revision revisions speaking speaking-review words words-card words-quiz progress progress-low report driving settings ai widget setup setup-times setup-listening setup-writing setup-done; do
  shoot "$s" "light-$s"
done

xcrun simctl ui "$UDID" appearance dark || true
for s in today reading-review listening-map writing-chart writing-process writing-maps revision speaking words-card words-quiz progress report driving widget setup; do
  shoot "$s" "dark-$s"
done

# Large text: layouts must still work
xcrun simctl ui "$UDID" appearance light || true
xcrun simctl ui "$UDID" content_size accessibility-large || true
for s in today listening-map progress words-card setup-times; do
  shoot "$s" "large-$s"
done
