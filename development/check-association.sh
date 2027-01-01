#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
python3 -B deploy/test_associated_domains.py
python3 -B deploy/associated_domains.py links.example.org ABC1234567 --prepare "$tmp/stage"
swiftc -parse-as-library ios-rebuild/Sources/{SpokenAction,FridayNavigation,UniversalLink}.swift development/AssociationRoundTrip.swift -o "$tmp/routes"
"$tmp/routes" "$tmp/stage/public"
