#!/usr/bin/env bash
# Records the simulator while MesaPinTapAnimationTests runs with animations on.
# Usage: record_pin_tap_anim.sh <simulator-udid>
set -o pipefail
SIM="$1"
if [ -z "$SIM" ]; then
  echo "usage: record_pin_tap_anim.sh <simulator-udid>" >&2
  exit 1
fi
OUT="pin-tap-anim"
mkdir -p "$OUT"
VIDEO="$OUT/pin-tap-anim.mp4"
LOG="${RUNNER_TEMP:-/tmp}/ui-pin-anim.log"
RESULT="${RUNNER_TEMP:-/tmp}/ui-pin-anim.xcresult"
rm -rf "$RESULT" "$VIDEO"
if [ -n "$TEST_RUNNER_TEST_ACCOUNT_PASSWORD" ]; then
  echo "::add-mask::$TEST_RUNNER_TEST_ACCOUNT_PASSWORD"
fi

# Record the booted simulator. SIGINT finalizes the file.
xcrun simctl io "$SIM" recordVideo --codec h264 --force "$VIDEO" &
REC_PID=$!
sleep 1
if ! kill -0 "$REC_PID" 2>/dev/null; then
  echo "simctl recordVideo failed to start" >&2
  exit 1
fi

set +e
xcodebuild test \
  -project loc.xcodeproj -scheme locUISmoke -configuration Debug \
  -destination "platform=iOS Simulator,id=$SIM" \
  -clonedSourcePackagesDirPath .spm \
  -skipPackagePluginValidation -skipMacroValidation \
  -parallel-testing-enabled NO \
  -only-testing:"locUITests/MesaPinTapAnimationTests" \
  -resultBundlePath "$RESULT" \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= CODE_SIGNING_REQUIRED=NO > "$LOG" 2>&1
TEST_STATUS=$?
set -e

# Stop the recorder and give it time to flush the movie.
kill -INT "$REC_PID" 2>/dev/null || true
for _ in $(seq 1 20); do
  if ! kill -0 "$REC_PID" 2>/dev/null; then
    break
  fi
  sleep 1
done
if kill -0 "$REC_PID" 2>/dev/null; then
  kill -9 "$REC_PID" 2>/dev/null || true
fi
wait "$REC_PID" 2>/dev/null || true

echo "=== test log tail ==="
tail -n 25 "$LOG" || true
echo "=== video ==="
ls -la "$VIDEO" 2>/dev/null || echo "missing $VIDEO"
if [ ! -s "$VIDEO" ]; then
  echo "No animation video was recorded" >&2
  exit 1
fi
exit "$TEST_STATUS"
