#!/usr/bin/env bash
# Runs one UI test class on the given simulator with retries; usage: run_ui_tests.sh <TestClass> <label> <simulator-udid>
set -o pipefail
CLASS="$1"; LABEL="$2"; SIM="$3"
LOG="$RUNNER_TEMP/ui-$LABEL.log"
RETRIES=(-retry-tests-on-failure -test-iterations 3)
EXTRA=()
if [ "$CLASS" = "MesaSignedInFlowTests" ]; then
  EXTRA=(-skip-testing:locUITests/MesaSignedInFlowTests/testFindTableResultsFlow)
elif [ "$CLASS" = "MesaSignedInFlowTests/testFindTableResultsFlow" ] || [ "$CLASS" = "locUITests/testTravelTimeWhenLocationArrives" ] || [ "$CLASS" = "locUITests/testProfileListsAfterSharedFilter" ]; then
  # Deterministic test: run once so a failure does not add minutes of retries.
  RETRIES=()
fi
rm -rf "$RUNNER_TEMP/ui-$LABEL.xcresult"
if [ -n "$TEST_RUNNER_TEST_ACCOUNT_PASSWORD" ]; then
  echo "::add-mask::$TEST_RUNNER_TEST_ACCOUNT_PASSWORD"
fi
# Serial execution (-parallel-testing-enabled NO) avoids simulator clones; the locUISmoke scheme's test plan
# keeps screenshots only on failure and disables screen recording.
# MESA_TEST_WITHOUT_BUILDING=1 reuses products from an earlier build-for-testing (same derived data,
# same signing settings) instead of building again.
ACTION=test
if [ "${MESA_TEST_WITHOUT_BUILDING:-0}" = "1" ]; then ACTION=test-without-building; fi
DD=()
if [ -n "${MESA_DERIVED_DATA:-}" ]; then DD=(-derivedDataPath "$MESA_DERIVED_DATA"); fi
xcodebuild "$ACTION" \
  -project loc.xcodeproj -scheme locUISmoke -configuration Debug \
  -destination "platform=iOS Simulator,id=$SIM" \
  -clonedSourcePackagesDirPath .spm ${DD[@]+"${DD[@]}"} \
  -skipPackagePluginValidation -skipMacroValidation \
  -parallel-testing-enabled NO \
  ${RETRIES[@]+"${RETRIES[@]}"} \
  ${EXTRA[@]+"${EXTRA[@]}"} \
  -only-testing:"locUITests/$CLASS" \
  -resultBundlePath "$RUNNER_TEMP/ui-$LABEL.xcresult" \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= CODE_SIGNING_REQUIRED=NO > "$LOG" 2>&1 \
  || { echo "=== compiler errors ==="; grep -aE "\.swift:[0-9]+:[0-9]+: error|error: " "$LOG" | sort -u | head -60; echo "=== log tail ==="; tail -n 30 "$LOG"; exit 1; }
tail -n 15 "$LOG"
