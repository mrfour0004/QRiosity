#!/bin/zsh
# Captures raw App Store screens from the simulator for each language.
#
# Usage: capture.sh <output dir> [lang ...]     (langs: zh en; default both)
# Env:   SIM=<simulator UDID>                   (default: newest-runtime "iPhone 18 Pro Max")
#        DEVICE_NAME="iPhone 18 Pro Max"
#
# Temporarily copies ScreenshotSeed.swift into QRiosityTests/, ScreenshotTour.swift into QRiosityUITests/,
# and adds ScreenshotTour.swift to the UI test target in project.pbxproj (the UI test target has no
# synchronized folder). Everything is restored on exit, even on failure.
set -euo pipefail

SCRIPT_DIR=${0:A:h}
REPO=${SCRIPT_DIR:h:h:h:h}
OUT=${1:?usage: capture.sh <output dir> [lang ...]}
shift
if (( $# > 0 )); then
  LANGS=("$@")
else
  LANGS=(zh en)
fi
OUT=${OUT:A}
DEVICE_NAME=${DEVICE_NAME:-"iPhone 18 Pro Max"}
DD=/tmp/QRiosityScreenshotsDD
PBX=$REPO/QRiosity.xcodeproj/project.pbxproj
PBX_BACKUP=$(mktemp)

cleanup() {
  rm -f "$REPO/QRiosityTests/ScreenshotSeed.swift" "$REPO/QRiosityUITests/ScreenshotTour.swift"
  cp "$PBX_BACKUP" "$PBX"
  rm -f "$PBX_BACKUP"
}
cp "$PBX" "$PBX_BACKUP"
trap cleanup EXIT

if [[ -z ${SIM:-} ]]; then
  SIM=$(xcrun simctl list devices available -j | python3 -c "
import itertools, json, sys
name = sys.argv[1]
devices = json.load(sys.stdin)['devices']
best = None
for runtime, items in devices.items():
    if '.iOS-' not in runtime:
        continue
    parts = runtime.rsplit('iOS-', 1)[1].split('-')
    version = tuple(int(x) for x in itertools.takewhile(str.isdigit, parts))
    for d in items:
        if d['name'] == name and (best is None or version > best[0]):
            best = (version, d['udid'])
print(best[1] if best else '')
" "$DEVICE_NAME")
fi
[[ -n $SIM ]] || { echo "No simulator named '$DEVICE_NAME' found"; exit 1; }
echo "Simulator: $SIM"

cp "$SCRIPT_DIR/ScreenshotSeed.swift" "$REPO/QRiosityTests/"
cp "$SCRIPT_DIR/ScreenshotTour.swift" "$REPO/QRiosityUITests/"
python3 - "$PBX" <<'EOF'
import sys
path = sys.argv[1]
text = open(path, newline="").read()
anchor = "\t\t\t\tQRiosityUITests.swift,\n"
if text.count(anchor) != 1:
    sys.exit("Could not find the UI test membership exception for QRiosityUITests.swift in project.pbxproj")
open(path, "w", newline="").write(text.replace(anchor, anchor + "\t\t\t\tScreenshotTour.swift,\n"))
EOF

xcrun simctl boot "$SIM" 2>/dev/null || true
xcrun simctl bootstatus "$SIM" >/dev/null
xcrun simctl status_bar "$SIM" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 \
  --cellularMode active --cellularBars 4 --batteryState discharging --batteryLevel 100

cd "$REPO"
COMMON=(-project QRiosity.xcodeproj -scheme QRiosity -destination "id=$SIM" -derivedDataPath $DD CODE_SIGNING_ALLOWED=NO)
xcodebuild $COMMON build-for-testing 2>&1 | grep -E "error:|TEST BUILD" || true

for LANG_CODE in $LANGS; do
  RAW=$OUT/raw_$LANG_CODE
  rm -rf /tmp/qr_seed_$LANG_CODE.xcresult /tmp/qr_tour_$LANG_CODE.xcresult "$RAW"
  TEST_RUNNER_SEED_LANG=$LANG_CODE xcodebuild $COMMON test-without-building \
    -only-testing:QRiosityTests/ScreenshotSeed -resultBundlePath /tmp/qr_seed_$LANG_CODE.xcresult 2>&1 \
    | grep -E "TEST EXECUTE|error" || true
  TEST_RUNNER_SEED_LANG=$LANG_CODE xcodebuild $COMMON test-without-building \
    -only-testing:QRiosityUITests/ScreenshotTour -resultBundlePath /tmp/qr_tour_$LANG_CODE.xcresult 2>&1 \
    | grep -E "TEST EXECUTE|error|passed|failed" || true
  mkdir -p "$RAW"
  xcrun xcresulttool export attachments --path /tmp/qr_tour_$LANG_CODE.xcresult --output-path "$RAW" >/dev/null
  (cd "$RAW" && python3 -c "
import json, os
for test in json.load(open('manifest.json')):
    for a in test['attachments']:
        os.rename(a['exportedFileName'], a['suggestedHumanReadableName'].split('_')[0] + '.png')
os.remove('manifest.json')
")
  echo "$RAW:"; ls "$RAW"
done
