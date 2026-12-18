#!/usr/bin/env bash
# Builds the app, installs it on a connected iPhone or iPad and launches it.
#
#   scripts/run-device.sh                  # the first connected device, iPhones before iPads
#   scripts/run-device.sh "Adron’s iPhone" # a device by name or UDID (see `xcrun devicectl list devices`)
#   DEMO=1 scripts/run-device.sh           # demo data, signed in: no network or account needed
#
# Signing is automatic with the team in project.yml; -allowProvisioningUpdates lets Xcode register the device
# and create the profile on first run. The device must be unlocked, trusted and in Developer Mode.
set -euo pipefail
cd "$(dirname "$0")/.."

BUNDLE_ID=com.substratalapps.hub
DERIVED=.build/device
APP="$DERIVED/Build/Products/Debug-iphoneos/SubstratalHub.app"

devices=$(mktemp); trap 'rm -f "$devices"' EXIT
xcrun devicectl list devices --json-output "$devices" >/dev/null
picked=$(python3 - "$devices" "${1:-}" <<'PY'
import json, sys
devices = json.load(open(sys.argv[1]))["result"]["devices"]
wanted = sys.argv[2]
physical = [d for d in devices
            if d["hardwareProperties"].get("reality") == "physical"
            and d["hardwareProperties"].get("platform") == "iOS"]
if wanted:
    matches = [d for d in physical if wanted in (d["deviceProperties"]["name"], d["hardwareProperties"]["udid"])]
else:
    matches = sorted((d for d in physical if d["connectionProperties"].get("tunnelState") == "connected"),
                     key=lambda d: d["hardwareProperties"].get("deviceType") != "iPhone")
if not matches:
    seen = ", ".join(f'{d["deviceProperties"]["name"]} ({d["connectionProperties"].get("tunnelState")})' for d in physical)
    sys.exit(f"No {'device named ' + wanted if wanted else 'connected iPhone or iPad'}. Physical devices: {seen or 'none'}.\n"
             "Unlock it and connect it by cable (or the same Wi-Fi), then try again.")
d = matches[0]
print(d["hardwareProperties"]["udid"], d["deviceProperties"]["name"])
PY
)
udid=${picked%% *} name=${picked#* }
echo "▸ Building for $name ($udid)"

# A generic build needs nothing from the device; Xcode's own device preparation can time out while CoreDevice
# is still mounting the developer disk image, and devicectl below copes with that on its own.
xcodebuild -project SubstratalHub.xcodeproj -scheme SubstratalHub -skipPackagePluginValidation \
  -configuration Debug -destination generic/platform=iOS -derivedDataPath "$DERIVED" \
  -allowProvisioningUpdates -quiet build

# Devices drop off while asleep or locked. Wait for a live connection, and retry while the device reports locked.
args=()
[[ "${DEMO:-}" == 1 ]] && args=(-demo YES -autoSignIn YES)
for attempt in $(seq 1 30); do
  if ! xcrun devicectl list devices 2>/dev/null | grep "$udid" | grep -q "  connected"; then
    (( attempt == 1 )) && echo "▸ Waiting for $name: unlock it and keep it awake on a cable"
    sleep 5; continue
  fi
  echo "▸ Installing and launching"
  if out=$(xcrun devicectl device install app --device "$udid" "$APP" 2>&1) &&
     out=$(xcrun devicectl device process launch --device "$udid" --terminate-existing "$BUNDLE_ID" ${args[@]+"${args[@]}"} 2>&1); then
    echo "✓ Running on $name"; exit 0
  fi
  if grep -q -i "locked" <<<"$out"; then
    echo "  $name is locked: unlock it (the first install mounts the developer disk image); retrying"
  elif grep -q -i "usage assertion" <<<"$out"; then
    echo "  $name dropped its connection; retrying"
  else
    echo "$out" >&2; exit 1
  fi
  sleep 5
done
echo "✗ $name never stayed connected and unlocked long enough to install" >&2
exit 1
