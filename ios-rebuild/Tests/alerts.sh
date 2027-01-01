#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
checks=$(mktemp -d)
trap 'rm -f "$checks/policy" "$checks/timer" "$checks/voice"; rmdir "$checks"' EXIT
swiftc -parse-as-library Sources/AlertPolicy.swift Tests/AlertPolicyTest.swift -o "$checks/policy"
"$checks/policy"
swiftc -parse-as-library Sources/FocusClockModel.swift Tests/FocusClockTest.swift -o "$checks/timer"
"$checks/timer"
swiftc -parse-as-library Sources/SpokenAction.swift Sources/FridayAlertCommand.swift Tests/FridayAlertTest.swift -o "$checks/voice"
"$checks/voice"
bash Tests/build11.sh
bash Tests/build12.sh
