#!/usr/bin/env bash
# Build the shipping app the way the TestFlight workflow archives it, unsigned,
# and read it back. Never uploads and never exports: it stops at the archive.
#
#   bash scripts/check-release-archive.sh          # cleans up after itself
#   KEEP=1 bash scripts/check-release-archive.sh   # leaves build/release-check
#
# Output goes under $SCRATCH/build when SCRATCH is set, else under the
# git-ignored ./build. Signing is off, so signing faults (App Group
# provisioning, certificates) are invisible here; the signed export in CI is
# what sees them.
#
# The PostHog key: CI refuses a keyless archive. Here, a Mac without
# Local.xcconfig has no key, so the check is told to skip that one item
# (--allow-missing-analytics-key); a Mac that has a key gets the strict check.
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
cd "$REPO"

OUT="${SCRATCH:+$SCRATCH/build}"
OUT="${OUT:-$REPO/build}/release-check"
BUILD_NUMBER=9999

cleanup() {
  if [ "${KEEP:-0}" != "1" ]; then
    rm -rf "$OUT"
  fi
}
trap cleanup EXIT

rm -rf "$OUT"
mkdir -p "$OUT"

xcodebuild archive \
  -project ios/Recap.xcodeproj \
  -scheme Recap \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$OUT/Recap.xcarchive" \
  -derivedDataPath "$OUT/dd" \
  CODE_SIGNING_ALLOWED=NO \
  CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
  -quiet

xcodebuild -project ios/Recap.xcodeproj -scheme Recap -configuration Release \
  -showBuildSettings -json > "$OUT/settings.json"

python3 - "$OUT/settings.json" <<'PY'
import json
import sys

want = {'Recap': 'Recap-Release.entitlements', 'RecapWidgets': 'RecapWidgets.entitlements'}
seen = {}
for entry in json.load(open(sys.argv[1])):
    target = entry.get('target')
    if target in want:
        seen[target] = entry['buildSettings'].get('CODE_SIGN_ENTITLEMENTS', '')
problems = [
    f'{target}: CODE_SIGN_ENTITLEMENTS is {seen.get(target)!r}, expected a path ending {suffix}'
    for target, suffix in want.items()
    if not seen.get(target, '').endswith(suffix)
]
if problems:
    print('\n'.join(problems))
    sys.exit(1)
PY

KEY_STATE="$(python3 - "$OUT/settings.json" <<'PY'
import json
import sys

state = 'empty'
for entry in json.load(open(sys.argv[1])):
    if entry.get('target') == 'Recap' and entry['buildSettings'].get('POSTHOG_PROJECT_KEY', '').strip():
        state = 'set'
print(state)
PY
)"

EXTRA=()
if [ "$KEY_STATE" = "empty" ]; then
  echo "note: POSTHOG_PROJECT_KEY is not set on this Mac — the archive check skips the analytics key (CI requires it)."
  EXTRA=(--allow-missing-analytics-key)
fi

python3 scripts/check-release-archive.py "$OUT/Recap.xcarchive" --build-number "$BUILD_NUMBER" ${EXTRA[@]+"${EXTRA[@]}"}
