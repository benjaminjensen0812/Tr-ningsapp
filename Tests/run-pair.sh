#!/bin/bash
set -eu
products=build/Duo/Build/Products
for role in host guest; do
  cp "$products"/Traeningsapp_*.xctestrun "$products/$role.xctestrun"
  plutil -insert TrainingUITests.EnvironmentVariables.DUO_ROLE -string "$role" "$products/$role.xctestrun"
done
test_device() {
  xcodebuild test-without-building -xctestrun "$products/$1.xctestrun" \
    -destination "platform=iOS Simulator,name=$2" -parallel-testing-enabled NO \
    -only-testing:TrainingUITests/TrainingUITests/testDuoPair \
    -only-testing:TrainingUITests/TrainingUITests/testDuoPairLeave >"build/$1.log" 2>&1
}
test_device host "${HOST_PHONE:-iPhone 17e}" &
host_pid=$!
test_device guest "${GUEST_PHONE:-iPhone 18 Pro}" &
guest_pid=$!
status=0
wait "$host_pid" || status=1
wait "$guest_pid" || status=1
grep -E 'error:|passed \(|failed \(|TEST SUCCEEDED|TEST FAILED' build/{host,guest}.log
exit "$status"
