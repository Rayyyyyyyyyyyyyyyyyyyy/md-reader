#!/bin/sh
# Headless check of the editor/preview scroll sync. Needs: npm i playwright-core (in test/) and a cached Playwright chromium.
set -e
cd "$(dirname "$0")"
python3 make-page.py ../main.swift ../marked.umd.js long.md page.html
python3 -m http.server 8765 --bind 127.0.0.1 >/dev/null 2>&1 & SRV=$!
trap 'kill $SRV; rm -f page.html' EXIT
sleep 1
node test.mjs
