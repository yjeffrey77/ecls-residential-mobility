#!/usr/bin/env bash
#Render the article and its plain-language summary to docs/ as web pages.
#  bash render_report.sh                 both pages
#  bash render_report.sh index           only the article
#  bash render_report.sh summary         only the summary
#Add --pdf to also save a PDF of each page in pdf/, which stays out of the repo:
#  bash render_report.sh summary --pdf
#Needs Quarto. PDFs also need Microsoft Edge or Google Chrome.
set -euo pipefail
cd "$(dirname "$0")"
pages=""; make_pdf=no
for a in "$@"; do
  case "$a" in
    index|summary) pages="$pages $a" ;;
    --pdf) make_pdf=yes ;;
    *) echo "Use: bash render_report.sh [index|summary] [--pdf]"; exit 1 ;;
  esac
done

#print a rendered page to pdf/
print_pdf() {
  local root pdf profile started b browser=""
  for b in "${BROWSER_PATH:-}" "/c/Program Files (x86)/Microsoft/Edge/Application/msedge.exe" \
           "/c/Program Files/Google/Chrome/Application/chrome.exe" "$(command -v google-chrome || true)"; do
    [ -n "$b" ] && [ -x "$b" ] && browser="$b" && break
  done
  [ -n "$browser" ] || { echo "No Edge or Chrome found: set BROWSER_PATH"; exit 1; }
  root="$(pwd -W 2>/dev/null || pwd)"
  mkdir -p pdf
  pdf="$root/pdf/$1.pdf"; profile="$(mktemp -d)"; started="$(mktemp)"
  #the browser sometimes stays open after it has saved the file, so stop it after
  #40 seconds and check the PDF itself
  timeout -k 5 40 "$browser" --headless --disable-gpu \
    --user-data-dir="$(cygpath -m "$profile" 2>/dev/null || echo "$profile")" \
    --no-pdf-header-footer --virtual-time-budget=10000 \
    --print-to-pdf="$pdf" "file:///${root#/}/docs/$1.html" >/dev/null 2>&1 || true
  [ "$pdf" -nt "$started" ] || { echo "The PDF was not created"; exit 1; }
  rm -rf "$profile" "$started" 2>/dev/null || true
  echo "PDF created: $pdf"
}

for p in ${pages:-index summary}; do
  quarto render "report/$p.qmd"
  if [ "$make_pdf" = yes ]; then print_pdf "$p"; fi
done
