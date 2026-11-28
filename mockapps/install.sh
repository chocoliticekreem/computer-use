#!/usr/bin/env bash
# Build and install the Tomer parody mock apps on one or more physical iPhones.
#
#   ./install.sh                          # all apps, first "available (paired)" physical device
#   ./install.sh --all                    # all apps, every available physical device
#   ./install.sh <UDID> [<UDID> ...]      # all apps on the given device(s)
#   ./install.sh Grubroo Ryde             # only these apps (targets, not display names)
#   ./install.sh --all FleeBay            # mix and match
#
# Builds per device with -allowProvisioningUpdates -allowProvisioningDeviceRegistration, so a phone that is new
# to the team gets registered by automatic signing on its first build.
# Needs: Xcode, xcodegen (brew install xcodegen), uv (icons), unlocked phone(s) with Developer Mode on.
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/.." && pwd)"
# Every target in project.yml, in demo priority order (target names; display names are in README.md).
ALL_APPS=(Grubroo MunchBox Ryde Pull FleeBay Vented Nevri Lingbuy Bongo Amazin Tesgo Spoonin GreeneKink)

ALL_DEVICES=0
DEVICES=()
APPS=()
for a in "$@"; do
  if [[ "$a" == "--all" ]]; then ALL_DEVICES=1; continue; fi
  known=0
  for k in "${ALL_APPS[@]}"; do [[ "$a" == "$k" ]] && known=1; done
  if [[ $known == 1 ]]; then APPS+=("$a")
  elif [[ "$a" =~ ^[0-9A-Fa-f]+-[0-9A-Fa-f-]+$ ]]; then DEVICES+=("$a")
  else echo "Unknown argument: $a (apps: ${ALL_APPS[*]}; or a UDID; or --all)" >&2; exit 2
  fi
done

# Only build targets that exist in project.yml.
if [[ ${#APPS[@]} -eq 0 ]]; then
  for k in "${ALL_APPS[@]}"; do grep -q "^  $k:" "$HERE/project.yml" && APPS+=("$k"); done
fi

# Physical (non-simulator) devices that are currently available. New/unpaired phones show "available" and
# may have an empty Reality column, so match on state and exclude simulators.
list_devices() {
  xcrun devicectl list devices 2>/dev/null | awk -v want="$1" '
    / available/ && !/unavailable/ && !/simulated/ {
      if (want == "paired" && !/available \(paired\)/) next
      for (i = 1; i <= NF; i++) if ($i ~ /^[0-9A-Fa-f]+-[0-9A-Fa-f-]+$/) { print $i; break }
    }'
}
if [[ $ALL_DEVICES == 1 ]]; then
  while read -r d; do [[ -n "$d" ]] && DEVICES+=("$d"); done < <(list_devices any)
elif [[ ${#DEVICES[@]} -eq 0 ]]; then
  d="$(list_devices paired | head -1)"
  [[ -n "$d" ]] && DEVICES+=("$d")
fi
if [[ ${#DEVICES[@]} -eq 0 ]]; then
  echo "No available physical device found. Plug in and unlock the iPhone, or pass a UDID." >&2
  xcrun devicectl list devices >&2
  exit 1
fi
echo "==> Devices: ${DEVICES[*]}"
echo "==> Apps:    ${APPS[*]}"

echo "==> Generating icons"
(cd "$REPO" && uv run python mockapps/tools/icons.py) || { echo "icon generation failed" >&2; exit 1; }

echo "==> xcodegen"
(cd "$HERE" && xcodegen generate) || { echo "xcodegen failed" >&2; exit 1; }

ok=()
failed=()
for dev in "${DEVICES[@]}"; do
  for app in "${APPS[@]}"; do
    echo "==> [$dev] Building $app"
    if ! (cd "$HERE" && xcodebuild -project MockApps.xcodeproj -scheme "$app" -configuration Debug \
          -destination "id=$dev" -derivedDataPath build \
          -allowProvisioningUpdates -allowProvisioningDeviceRegistration -quiet build \
          2>&1 | grep -E "error:|BUILD FAILED" ; exit "${PIPESTATUS[0]}"); then
      echo "!! $app failed to build for $dev (if 'Unable to find a destination': unlock the phone, trust this Mac," \
           "turn on Developer Mode, and check it shows in Xcode > Window > Devices and Simulators)" >&2
      failed+=("$app@$dev (build)")
      continue
    fi
    echo "==> [$dev] Installing $app"
    out="$(xcrun devicectl device install app --device "$dev" "$HERE/build/Build/Products/Debug-iphoneos/$app.app" 2>&1)"
    if [[ $? -eq 0 ]]; then
      ok+=("$app@$dev")
    else
      echo "$out" | tail -5 >&2
      if echo "$out" | grep -qi "developer mode"; then
        echo "!! Developer Mode is off on $dev: Settings > Privacy & Security > Developer Mode, then reboot." >&2
      fi
      failed+=("$app@$dev (install)")
    fi
  done
done

echo
echo "Installed: ${ok[*]:-none}"
if [[ ${#failed[@]} -gt 0 ]]; then
  echo "FAILED:    ${failed[*]}"
  exit 1
fi
