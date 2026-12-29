#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
out=$(mktemp -d)
trap 'rm -f "$out/suite"; rmdir "$out"' EXIT
check_suite() {
  swiftc -parse-as-library "$@" -o "$out/suite"
  "$out/suite"
}
check_suite Sources/SpokenAction.swift Sources/FridayNavigation.swift Tests/FridayNavigationTest.swift
check_suite Sources/ReliabilityPolicy.swift Tests/ReliabilityPolicyTest.swift
if [[ "$(uname -s)" == Darwin ]]; then
  check_suite Sources/OfficePackage.swift Sources/OfficeSheet.swift Sources/OfficeXML.swift Tests/OfficeTest.swift
fi
