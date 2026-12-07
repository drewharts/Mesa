#!/usr/bin/env bash
# Build first, then record the simulator only while MesaPinTapAnimationTests runs
# (animations on). Usage: record_pin_tap_anim.sh <simulator-udid>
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
BUILD_LOG="${RUNNER_TEMP:-/tmp}/ui-pin-anim-build.log"
RESULT="${RUNNER_TEMP:-/tmp}/ui-pin-anim.xcresult"
rm -rf "$RESULT" "$VIDEO"
if [ -n "$TEST_RUNNER_TEST_ACCOUNT_PASSWORD" ]; then
  echo "::add-mask::$TEST_RUNNER_TEST_ACCOUNT_PASSWORD"
fi

COMMON=(
  -project loc.xcodeproj -scheme locUISmoke -configuration Debug
  -destination "platform=iOS Simulator,id=$SIM"
  -clonedSourcePackagesDirPath .spm
  -skipPackagePluginValidation -skipMacroValidation
  -parallel-testing-enabled NO
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= CODE_SIGNING_REQUIRED=NO
)

echo "=== booted devices before build ==="
xcrun simctl list devices | grep -i booted || true

echo "=== build-for-testing ==="
set +e
xcodebuild build-for-testing "${COMMON[@]}" > "$BUILD_LOG" 2>&1
BUILD_STATUS=$?
set -e
if [ "$BUILD_STATUS" -ne 0 ]; then
  echo "=== build failed, log tail ==="
  tail -n 40 "$BUILD_LOG"
  exit "$BUILD_STATUS"
fi
tail -n 8 "$BUILD_LOG"

echo "=== booted devices after build ==="
xcrun simctl list devices | grep -i booted || true
xcrun simctl bootstatus "$SIM" -b
xcrun simctl io "$SIM" screenshot "$OUT/pre-record.png" || true

# Record only the test window so the movie stays short and keeps a real frame rate.
xcrun simctl io "$SIM" recordVideo --codec h264 --force "$VIDEO" &
REC_PID=$!
sleep 1
if ! kill -0 "$REC_PID" 2>/dev/null; then
  echo "simctl recordVideo failed to start" >&2
  exit 1
fi

set +e
xcodebuild test-without-building \
  "${COMMON[@]}" \
  -only-testing:"locUITests/MesaPinTapAnimationTests" \
  -resultBundlePath "$RESULT" > "$LOG" 2>&1
TEST_STATUS=$?
set -e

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

xcrun simctl io "$SIM" screenshot "$OUT/post-record.png" || true
echo "=== booted devices after test ==="
xcrun simctl list devices | grep -i booted || true
if [ -d "$RESULT" ]; then
  mkdir -p "$OUT/attachments"
  xcrun xcresulttool export attachments --path "$RESULT" --output-path "$OUT/attachments" || true
  ls -R "$OUT/attachments" | head -80 || true
fi
echo "=== test log tail ==="
tail -n 30 "$LOG" || true
echo "=== video ==="
ls -la "$VIDEO" "$OUT/pre-record.png" "$OUT/post-record.png" 2>/dev/null || true
if [ -s "$VIDEO" ]; then
  ffprobe -hide_banner "$VIDEO" 2>&1 | head -20 || true
fi
if [ ! -s "$VIDEO" ]; then
  echo "No animation video was recorded" >&2
  exit 1
fi
exit "$TEST_STATUS"
