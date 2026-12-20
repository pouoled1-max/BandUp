#!/usr/bin/env bash
# Boots an iPhone simulator, installs the app and captures one screenshot per screen.
# The app reads the "-screenshot <screen>" launch argument and opens that screen with demo data.
set -uo pipefail
APP="$1"
OUT="$2"
BUNDLE="com.almalki.bandup"
mkdir -p "$OUT"

UDID=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
data = json.load(sys.stdin)["devices"]
best = None
for runtime, devices in data.items():
    if "iOS" not in runtime:
        continue
    for d in devices:
        if d["name"].startswith("iPhone") and "Pro Max" not in d["name"] and "SE" not in d["name"]:
            best = d["udid"]
print(best or "")
')
if [ -z "$UDID" ]; then echo "No iPhone simulator found"; xcrun simctl list devices available; exit 1; fi
echo "Using simulator $UDID"

xcrun simctl boot "$UDID" || true
xcrun simctl bootstatus "$UDID" -b
xcrun simctl status_bar "$UDID" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 || true
xcrun simctl install "$UDID" "$APP"

shoot () {
  local screen="$1" name="$2"
  xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
  xcrun simctl launch "$UDID" "$BUNDLE" -screenshot "$screen" >/dev/null
  case "$screen" in listening|driving) sleep 12 ;; *) sleep 6 ;; esac
  xcrun simctl io "$UDID" screenshot "$OUT/$name.png" >/dev/null && echo "captured $name"
}

xcrun simctl ui "$UDID" appearance light || true
for s in today practice reading reading-review listening writing writing-task1 speaking words words-card progress driving settings onboarding; do
  shoot "$s" "light-$s"
done

xcrun simctl ui "$UDID" appearance dark || true
for s in today reading listening progress driving; do
  shoot "$s" "dark-$s"
done
