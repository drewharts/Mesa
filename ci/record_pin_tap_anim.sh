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
mkdir -p "$OUT/frames"
VIDEO="$OUT/pin-tap-anim.mp4"
export TEST_RUNNER_PIN_ANIM_FRAME_DIR="$PWD/$OUT/frames"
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
)
if [ -n "${MESA_DERIVED_DATA:-}" ]; then COMMON+=(-derivedDataPath "$MESA_DERIVED_DATA"); fi
COMMON+=(
  -skipPackagePluginValidation -skipMacroValidation
  -parallel-testing-enabled NO
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= CODE_SIGNING_REQUIRED=NO
)

echo "=== booted devices before build ==="
xcrun simctl list devices | grep -i booted || true

BUILD_STATUS=0
if [ "${MESA_TEST_WITHOUT_BUILDING:-0}" = "1" ]; then
  echo "=== build-for-testing skipped (MESA_TEST_WITHOUT_BUILDING=1, reusing earlier build) ==="
else
  echo "=== build-for-testing ==="
  set +e
  xcodebuild build-for-testing "${COMMON[@]}" > "$BUILD_LOG" 2>&1
  BUILD_STATUS=$?
  set -e
fi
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

# Record the requested sim, and also any clone that appears while the test runs.
xcrun simctl io "$SIM" recordVideo --codec h264 --force "$VIDEO" &
REC_PID=$!
sleep 1
if ! kill -0 "$REC_PID" 2>/dev/null; then
  echo "simctl recordVideo failed to start" >&2
  exit 1
fi

CLONE_VIDEO="$OUT/pin-tap-anim-clone.mp4"
CLONE_PID=""
(
  for _ in $(seq 1 60); do
    xcrun simctl list devices booted >> "$OUT/booted-devices.log" 2>&1 || true
    echo "--- $(date -u +%H:%M:%S) ---" >> "$OUT/booted-devices.log"
    CLONE=$(xcrun simctl list devices booted | grep Booted | grep -oE '[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}' | grep -v "$SIM" | head -1)
    if [ -n "$CLONE" ] && [ -z "$CLONE_PID" ]; then
      echo "recording clone $CLONE" >> "$OUT/booted-devices.log"
      xcrun simctl io "$CLONE" recordVideo --codec h264 --force "$CLONE_VIDEO" &
      CLONE_PID=$!
      echo "$CLONE_PID" > "$OUT/clone.pid"
    fi
    sleep 2
  done
) &
WATCH_PID=$!

set +e
xcodebuild test-without-building \
  "${COMMON[@]}" \
  -only-testing:"locUITests/MesaPinTapAnimationTests" \
  -resultBundlePath "$RESULT" > "$LOG" 2>&1
TEST_STATUS=$?
set -e
kill "$WATCH_PID" 2>/dev/null || true
if [ -f "$OUT/clone.pid" ]; then
  CLONE_PID=$(cat "$OUT/clone.pid")
fi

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
if [ -n "${CLONE_PID:-}" ]; then
  kill -INT "$CLONE_PID" 2>/dev/null || true
  for _ in $(seq 1 10); do
    if ! kill -0 "$CLONE_PID" 2>/dev/null; then break; fi
    sleep 1
  done
  kill -9 "$CLONE_PID" 2>/dev/null || true
  wait "$CLONE_PID" 2>/dev/null || true
fi
cp -f "$LOG" "$OUT/xcodebuild.log" 2>/dev/null || true
ls -la "$OUT/frames" 2>/dev/null || true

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
