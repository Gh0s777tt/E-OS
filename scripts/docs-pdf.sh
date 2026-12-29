#!/usr/bin/env bash
# docs-pdf.sh — render the mdBook docs to a single PDF.
#
# Robust path (no fragile mdbook-PDF plugin): mdBook builds the HTML site, which
# includes `print.html` (the whole book on one page, with mermaid rendered by JS),
# and headless Chromium prints THAT to PDF. Run it in the build container (or any
# Debian host); it bootstraps its own toolchain idempotently.
#
# Usage:  scripts/docs-pdf.sh [output.pdf]      (default: public/eos-docs.pdf)
#
# Toolchain pins match the `pages` CI job so the PDF matches the published site.
set -euo pipefail

OUT="${1:-public/eos-docs.pdf}"
MDBOOK_VER="0.4.40"
MERMAID_VER="0.14.0"
export PATH="${CARGO_HOME:-$HOME/.cargo}/bin:$PATH"

command -v mdbook >/dev/null        || cargo install mdbook --version "$MDBOOK_VER" --locked
command -v mdbook-mermaid >/dev/null || cargo install mdbook-mermaid --version "$MERMAID_VER" --locked
CHROME="$(command -v chromium || command -v chromium-browser || command -v google-chrome || true)"
if [ -z "$CHROME" ]; then
  echo "docs-pdf: installing chromium…"
  apt-get update -qq >/dev/null && apt-get install -y -qq chromium >/dev/null
  CHROME="$(command -v chromium || command -v chromium-browser)"
fi

echo "docs-pdf: building the HTML site (mdbook $MDBOOK_VER + mermaid $MERMAID_VER)"
mdbook-mermaid install . >/dev/null
rm -rf public
mdbook build -d public
[ -f public/print.html ] || { echo "docs-pdf: public/print.html missing — cannot render PDF" >&2; exit 1; }

echo "docs-pdf: printing print.html → $OUT (Chromium headless)"
mkdir -p "$(dirname "$OUT")"
# No --virtual-time-budget: with it, Chromium 156 exits 0 and writes no file, for any budget.
# Without it the print waits for the page to load, and the mermaid diagrams are drawn by then:
# 5 of 5 runs, two of them on a single CPU (2026-12-29).
rm -f "$OUT"
LOG="$(mktemp "${TMPDIR:-/tmp}/docs-pdf.XXXXXX")"
trap 'rm -f "$LOG"' EXIT
rc=0
"$CHROME" --headless --no-sandbox --disable-gpu \
  --print-to-pdf="$OUT" "file://$(pwd)/public/print.html" >"$LOG" 2>&1 || rc=$?

# The exit code alone proves nothing (see above), so look at the file too. And show what the
# browser said: its output used to be discarded, which left a red job without a reason.
if [ "$rc" != 0 ] || [ "$(head -c 5 "$OUT" 2>/dev/null)" != "%PDF-" ]; then
  echo "docs-pdf: PDF was not produced (browser exit code $rc). It said:" >&2
  tail -n 20 "$LOG" >&2
  "$CHROME" --version >&2 || true
  exit 1
fi
echo "docs-pdf: OK — $OUT ($(du -h "$OUT" | cut -f1))"
