#!/bin/sh
# Headless check of the editor/preview scroll sync and code highlighting.
# Setup once, in test/: npm i playwright && npx playwright install chromium-headless-shell
set -e
cd "$(dirname "$0")"
python3 make-page.py ../main.swift ../vendor long.md page.html
python3 -m http.server 8765 --bind 127.0.0.1 >/dev/null 2>&1 & SRV=$!
trap 'kill $SRV; rm -f page.html' EXIT
sleep 1
node test.mjs
