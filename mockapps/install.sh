#!/usr/bin/env bash
# Build and install the Tomer parody mock apps on a physical iPhone.
#
#   ./install.sh                      # all apps, first "available (paired)" physical device
#   ./install.sh <UDID>               # all apps on a specific device
#   ./install.sh Grubroo Ryde         # only these apps
#   ./install.sh <UDID> FleeBay       # both
#
# Needs: Xcode, xcodegen (brew install xcodegen), uv (for icon generation), a paired, unlocked iPhone.
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/.." && pwd)"
# Every target in project.yml, in demo priority order.
ALL_APPS=(Grubroo Ryde FleeBay Vented Nevri Lingbuy Bongo Amazin Tesgo)

DEVICE=""
APPS=()
for a in "$@"; do
  known=0
  for k in "${ALL_APPS[@]}"; do [[ "$a" == "$k" ]] && known=1; done
  if [[ $known == 1 ]]; then APPS+=("$a")
  elif [[ -z "$DEVICE" ]]; then DEVICE="$a"
  else echo "Unknown app: $a (known: ${ALL_APPS[*]})" >&2; exit 2
  fi
done

# Only build targets that actually exist in project.yml (keeps the script valid while apps are being added).
present=()
for k in "${ALL_APPS[@]}"; do grep -q "^  $k:" "$HERE/project.yml" && present+=("$k"); done
if [[ ${#APPS[@]} -eq 0 ]]; then APPS=("${present[@]}"); fi

if [[ -z "$DEVICE" ]]; then
  DEVICE="$(xcrun devicectl list devices 2>/dev/null \
    | awk '/available \(paired\)/ && /physical/ { for (i=1;i<=NF;i++) if ($i ~ /^[0-9A-Fa-f]+-[0-9A-Fa-f-]+$/) { print $i; exit } }')"
  if [[ -z "$DEVICE" ]]; then
    echo "No available (paired) physical device found. Plug in and unlock the iPhone, or pass a UDID." >&2
    xcrun devicectl list devices >&2
    exit 1
  fi
fi
echo "==> Device: $DEVICE"
echo "==> Apps:   ${APPS[*]}"

echo "==> Generating icons"
(cd "$REPO" && uv run python mockapps/tools/icons.py) || { echo "icon generation failed" >&2; exit 1; }

echo "==> xcodegen"
(cd "$HERE" && xcodegen generate) || { echo "xcodegen failed" >&2; exit 1; }

ok=()
failed=()
for app in "${APPS[@]}"; do
  echo "==> Building $app"
  if ! (cd "$HERE" && xcodebuild -project MockApps.xcodeproj -scheme "$app" -configuration Debug \
        -destination 'generic/platform=iOS' -derivedDataPath build -allowProvisioningUpdates -quiet build \
        2>&1 | grep -E "error:|BUILD FAILED" ; exit "${PIPESTATUS[0]}"); then
    echo "!! $app failed to build" >&2
    failed+=("$app (build)")
    continue
  fi
  echo "==> Installing $app"
  if xcrun devicectl device install app --device "$DEVICE" "$HERE/build/Build/Products/Debug-iphoneos/$app.app" >/dev/null; then
    ok+=("$app")
  else
    echo "!! $app failed to install" >&2
    failed+=("$app (install)")
  fi
done

echo
echo "Installed: ${ok[*]:-none}"
if [[ ${#failed[@]} -gt 0 ]]; then
  echo "FAILED:    ${failed[*]}"
  exit 1
fi
