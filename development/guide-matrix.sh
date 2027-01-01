#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../ios-rebuild"
out="$(mktemp -d)"
trap 'rm -f "$out/matrix"; rmdir "$out"' EXIT
swiftc -O Sources/{VerificationCatalog,MissionPolicy,LifeInterview,AccessProbe,ConnectionAdapter,FridayContinuity,VerificationLedger}.swift ../development/GuideMatrix.swift -o "$out/matrix"
"$out/matrix"
