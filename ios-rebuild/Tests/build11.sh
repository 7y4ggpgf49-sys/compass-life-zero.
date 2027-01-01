#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
out=$(mktemp -d)
trap 'rm -f "$out/suite"; rmdir "$out"' EXIT
check_suite() {
  swiftc -parse-as-library "$@" -o "$out/suite"
  "$out/suite"
}
check_suite Sources/RetryPlan.swift Sources/CommandAliases.swift Tests/Build11Test.swift
check_suite Sources/VitalAnalysis.swift Tests/VitalAnalysisTest.swift
check_suite Sources/LifeProjectPlan.swift Sources/LifeWorkflows.swift Tests/LifeWorkflowsTest.swift
if [[ "$(uname -s)" == Darwin ]]; then
  check_suite Sources/DeviceEnvelope.swift Tests/EnvelopeTest.swift
fi
check_suite Sources/SpokenAction.swift Sources/VoiceJournal.swift Sources/LedgerCSV.swift Sources/BudgetMonth.swift Sources/TaskDependencies.swift Sources/FridayAuthority.swift Tests/FridayAuthorityTest.swift
