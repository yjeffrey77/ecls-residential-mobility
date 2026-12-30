#!/usr/bin/env bash
#Render the article to docs/ as a web page, then print that page to PDF, so both
#always match. Needs Quarto, plus Microsoft Edge or Google Chrome.
set -euo pipefail
cd "$(dirname "$0")"
quarto render report/index.qmd
for b in "${BROWSER_PATH:-}" "/c/Program Files (x86)/Microsoft/Edge/Application/msedge.exe" \
         "/c/Program Files/Google/Chrome/Application/chrome.exe" "$(command -v google-chrome || true)"; do
  [ -n "$b" ] && [ -x "$b" ] && browser="$b" && break
done
[ -n "${browser:-}" ] || { echo "No Edge or Chrome found: set BROWSER_PATH"; exit 1; }
root="$(pwd -W 2>/dev/null || pwd)"
profile="$(mktemp -d)"
pdf="$root/docs/moving-through-elementary-school.pdf"
started="$(mktemp)"
#the browser sometimes stays open after it has saved the file, so stop it after
#40 seconds and check the PDF itself
timeout -k 5 40 "$browser" --headless --disable-gpu \
  --user-data-dir="$(cygpath -m "$profile" 2>/dev/null || echo "$profile")" \
  --no-pdf-header-footer --virtual-time-budget=10000 \
  --print-to-pdf="$pdf" "file:///${root#/}/docs/index.html" >/dev/null 2>&1 || true
[ "$pdf" -nt "$started" ] || { echo "The PDF was not created"; exit 1; }
rm -rf "$profile" "$started" 2>/dev/null || true
echo "PDF created: $pdf"
