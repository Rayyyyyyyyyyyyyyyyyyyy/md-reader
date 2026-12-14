#!/bin/sh
# Builds the Quick Look renderer with a test entry point and checks its HTML for test/features.md.
set -e
cd "$(dirname "$0")"
out=$(mktemp -d)
mkdir -p "$out/res" && cp -R ../vendor/ ../web/ "$out/res/"
swiftc -parse-as-library ../quicklook/PreviewProvider.swift ql-render.swift -o "$out/ql-render"
"$out/ql-render" features.md "$out/res"
rm -rf "$out"
