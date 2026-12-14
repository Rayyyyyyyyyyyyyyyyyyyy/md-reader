#!/bin/sh
# Headless check of the app page (scroll sync, highlighting and more), served from localhost.
# Setup once, in test/: npm i playwright && npx playwright install chromium-headless-shell
set -e
cd "$(dirname "$0")"
rm -rf res && mkdir res && cp -R ../vendor/ ../web/ res/
python3 make-page.py ../main.swift long.md page.html
python3 make-page.py ../main.swift features.md features.html
(cd .. && exec python3 -m http.server 8765 --bind 127.0.0.1 >/dev/null 2>&1) & SRV=$!
trap 'kill $SRV; rm -rf page.html features.html res' EXIT
sleep 1
node test.mjs
