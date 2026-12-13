#!/usr/bin/env bash
# eos-check-assets.sh -- ci-integrity check 16: tracked images and binary assets stay tidy.
#
# Refuses three things, each measured once in this tree before the gate existed:
#   1. two tracked assets with the SAME content under different paths (assets/ vs docs/img/
#      carried byte-identical screenshots; every doc edit had to remember both copies);
#   2. a tracked asset over the size limit (CLAUDE.md §7: nothing > 5 MB without asking);
#   3. an orphan: an image no tracked document, page, recipe or workflow references by name.
#      An orphan is either dead weight or a screenshot whose caption was deleted -- both need
#      a human, neither should sit silently in git.
#
# Scope: `git ls-files` under assets/ docs/img/ and any tracked *.png *.jpg *.jpeg *.gif *.svg
# *.webp *.ico elsewhere (recipes' own assets are upstream's and are skipped, ADR-0003).
# Exit 0 clean, 1 on any defect, 2 if the check cannot run (no git, no md5 tool, no usable stat).
# Negative test: run with EOS_ASSETS_SELFTEST=1 -- builds scratch git repos and expects a duplicate
# to fail, an orphan on its own to fail, an over-limit file to fail, and a citation that GNU xargs
# would split into a second grep batch to pass (U-231). Runs on macOS (BSD md5/stat) and Linux (GNU md5sum/stat).
#
# Usage: bash scripts/eos-check-assets.sh [--max-mb N] [--warn-orphans]
set -uo pipefail

MAX_MB=5
WARN_ORPHANS=0
for a in "$@"; do
  case "$a" in
    --max-mb=*) MAX_MB="${a#*=}" ;;
    --warn-orphans) WARN_ORPHANS=1 ;;
    -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
    *) echo "unknown argument: $a" >&2; exit 2 ;;
  esac
done
case "$MAX_MB" in ''|*[!0-9]*) echo "CANNOT RUN: --max-mb must be an integer, got '$MAX_MB'" >&2; exit 2 ;; esac

if command -v md5 >/dev/null 2>&1; then hash_of() { md5 -q "$1"; }
elif command -v md5sum >/dev/null 2>&1; then hash_of() { md5sum "$1" | cut -d' ' -f1; }
else echo "CANNOT RUN: neither md5 nor md5sum on PATH" >&2; exit 2; fi

# Pick the stat dialect once. `stat -f %z f || stat -c %s f` is NOT a portable fallback: on GNU,
# -f means --file-system, so it prints a multi-line filesystem report for f, fails only on the
# operand "%z", and the fallback then appends the size. The size test compared that text with
# -gt, which errors and reads as "not over the limit" -- the size rule never fired on Linux (U-231).
if [ "$(stat -c %s "$0" 2>/dev/null)" = "$(wc -c < "$0" | tr -d ' ')" ]; then size_of() { stat -c %s "$1"; }
elif [ "$(stat -f %z "$0" 2>/dev/null)" = "$(wc -c < "$0" | tr -d ' ')" ]; then size_of() { stat -f %z "$1"; }
else echo "CANNOT RUN: stat gives the file size with neither -c %s (GNU) nor -f %z (BSD)" >&2; exit 2; fi

# Where a citation may live: tracked text files outside the asset directories.
REF_SPECS=(-- '*.md' '*.html' '*.toml' '*.rs' '*.yml' '*.yaml' '*.json' '*.txt' '*.sh' '*.py'
  'Makefile' '*.mk' '*.css' '*.slint' '*.desktop' '*.cfg' '*.conf' '*.ipxe'
  ':(exclude)assets/' ':(exclude)docs/img/')

run_check() {  # runs inside a git work tree; prints findings; returns 0/1/2
  git rev-parse --show-toplevel >/dev/null 2>&1 || { echo "CANNOT RUN: not a git work tree" >&2; return 2; }
  local fail=0 n=0 dups=0 big=0 orphans=0 cannot=""
  local list; list="$(mktemp)"; local hashes; hashes="$(mktemp)"
  git ls-files -z -- 'assets/*' 'docs/img/*' '*.png' '*.jpg' '*.jpeg' '*.gif' '*.svg' '*.webp' '*.ico' \
    | tr '\0' '\n' | grep -v '^recipes/' | grep -vE '(^|/)\._' | sort -u > "$list"
  n=$(wc -l < "$list" | tr -d ' ')
  if [ "$n" -eq 0 ]; then echo "assets-check: no tracked assets found -- nothing measured"; rm -f "$list" "$hashes"; return 2; fi

  # 1. duplicates by content
  while IFS= read -r f; do [ -f "$f" ] && printf '%s  %s\n' "$(hash_of "$f")" "$f"; done < "$list" > "$hashes"
  while IFS= read -r h; do
    [ -n "$h" ] || continue
    echo "FAIL: identical content under several paths:"; grep "^$h " "$hashes" | sed 's/^[0-9a-f]*  /      /'
    dups=$((dups + 1)); fail=1
  done < <(cut -d' ' -f1 "$hashes" | sort | uniq -d)

  # 2. size limit
  local limit=$((MAX_MB * 1024 * 1024))
  while IFS= read -r f; do
    [ -f "$f" ] || continue
    local s; s=$(size_of "$f")
    case "$s" in ''|*[!0-9]*) cannot="size of $f is not a number: '$s'"; break ;; esac
    if [ "$s" -gt "$limit" ]; then echo "FAIL: $f is $s bytes (> ${MAX_MB} MB, CLAUDE.md §7)"; big=$((big + 1)); fail=1; fi
  done < "$list"
  if [ -n "$cannot" ]; then echo "CANNOT RUN: $cannot" >&2; rm -f "$list" "$hashes"; return 2; fi

  # 3. orphans -- referenced by basename anywhere in tracked text files outside the asset dirs.
  # One `git grep` per asset, not `xargs grep -q`: xargs splits a long file list into several grep
  # runs, and when the name is found in one batch but not in another it exits 123. With 3476
  # tracked text files (two batches on GNU) that turned 44 of 45 cited images into "orphans" (U-231).
  # git grep exits 0 = found, 1 = not found; anything else means the search itself failed.
  while IFS= read -r f; do
    local b rc; b=$(basename "$f")
    git grep -qF -e "$b" "${REF_SPECS[@]}"; rc=$?
    case "$rc" in
      0) ;;
      1) if [ "$WARN_ORPHANS" -eq 1 ]; then echo "warn: $f is referenced by no tracked document"; else echo "FAIL: $f is referenced by no tracked document"; fail=1; fi
         orphans=$((orphans + 1)) ;;
      *) cannot="git grep for $b exited $rc"; break ;;
    esac
  done < "$list"
  rm -f "$list" "$hashes"
  if [ -n "$cannot" ]; then echo "CANNOT RUN: $cannot" >&2; return 2; fi
  echo "assets-check: $n tracked assets -- $dups duplicate groups, $big over ${MAX_MB} MB, $orphans orphans$( [ "$WARN_ORPHANS" -eq 1 ] && printf ' (warn only)')"
  return "$fail"
}

if [ "${EOS_ASSETS_SELFTEST:-0}" = "1" ]; then
  st_fail=0
  new_repo() { T="$(mktemp -d)" && git -C "$T" init -q . && mkdir -p "$T/assets" "$T/docs"; }
  commit_repo() { git -C "$T" add -A && git -C "$T" -c user.email=t@t -c user.name=t commit -qm t; }
  expect() {  # <name> <want-rc> <got-rc> <output> [line that must appear] [line that must NOT appear]
    local why=""
    [ "$3" -eq "$2" ] || why="exit $3, expected $2"
    [ -z "$why" ] && [ -n "${5:-}" ] && ! grep -qF -- "$5" <<< "$4" && why="missing: $5"
    [ -z "$why" ] && [ -n "${6:-}" ] && grep -qF -- "$6" <<< "$4" && why="unexpected: $6"
    if [ -z "$why" ]; then echo "selftest ok: $1"; else echo "SELFTEST FAILED: $1 -- $why"; printf '%s\n' "$4"; st_fail=1; fi
  }

  # A: a duplicate pair and an orphan fail; the cited pair is not reported as orphans.
  new_repo && printf 'x' > "$T/assets/a.png" && printf 'x' > "$T/assets/b.png" && printf 'y' > "$T/assets/orphan.png" \
    && printf 'see a.png and b.png\n' > "$T/docs/notes.txt" && commit_repo
  # (notes.txt, not a .md name: check 14 scans this script once it is tracked and a literal
  #  `docs/<name>.md` here reads as a dead reference. Found by local-gates on MR !79 -- the local
  #  verify.sh ran while this file was still untracked, the P-9 class the doc-paths gate documents.)
  out="$(cd "$T" && run_check 2>&1)"; rc=$?; rm -rf "$T"
  expect "duplicate + orphan -> exit 1" 1 "$rc" "$out" "FAIL: assets/orphan.png is referenced by no tracked document" \
    "FAIL: assets/a.png is referenced"
  grep -qF "FAIL: identical content under several paths:" <<< "$out" || { echo "SELFTEST FAILED: duplicate not reported"; st_fail=1; }

  # A2: an orphan ALONE fails -- in A the duplicate already forces exit 1, so A cannot tell
  # whether an orphan still sets the failure.
  new_repo && printf 'p' > "$T/assets/cited.png" && printf 'q' > "$T/assets/lonely.png" \
    && printf 'cited.png\n' > "$T/docs/notes.txt" && commit_repo
  out="$(cd "$T" && run_check 2>&1)"; rc=$?; rm -rf "$T"
  expect "orphan alone -> exit 1" 1 "$rc" "$out" "FAIL: assets/lonely.png is referenced by no tracked document"

  # B (U-231): the only citation sits in the first of ~900 long-named text files, so GNU xargs
  # needs a second grep batch that does not find it. Must pass with 0 orphans.
  new_repo && printf 'z' > "$T/assets/cited.png" && printf 'cited.png is shown here\n' > "$T/docs/a-first.txt" \
    && mkdir -p "$T/docs/many" && pad="$(printf '%0200d' 0)" \
    && for i in $(seq 1 900); do printf 'nothing\n' > "$T/docs/many/$pad-$i.txt"; done && commit_repo
  out="$(cd "$T" && run_check 2>&1)"; rc=$?; rm -rf "$T"
  expect "citation in the first of 900 files -> exit 0 (U-231)" 0 "$rc" "$out" "0 orphans"

  # C (U-231): an over-limit asset fails on BSD and GNU stat alike.
  new_repo && head -c 1100000 /dev/zero > "$T/assets/big.png" && printf 'big.png\n' > "$T/docs/notes.txt" && commit_repo
  out="$(cd "$T" && MAX_MB=1 run_check 2>&1)"; rc=$?; rm -rf "$T"
  expect "1100000-byte asset over --max-mb=1 -> exit 1 (U-231)" 1 "$rc" "$out" "FAIL: assets/big.png is 1100000 bytes (> 1 MB"

  # D: a search that fails is "cannot run" (exit 2), never "no orphans" -- the check fails closed.
  # The old `xargs ... 2>/dev/null` folded every grep error into the orphan verdict.
  new_repo && printf 'e' > "$T/assets/e.png" && printf 'e.png\n' > "$T/docs/notes.txt" && commit_repo
  out="$(
    cd "$T" || exit 2
    git() { if [ "$1" = grep ]; then return 128; fi; command git "$@"; }
    run_check 2>&1
  )"; rc=$?; rm -rf "$T"
  expect "git grep failing -> exit 2 (cannot run)" 2 "$rc" "$out" "CANNOT RUN: git grep for e.png exited 128"

  if [ "$st_fail" -eq 0 ]; then echo "selftest ok: all cases"; exit 0; fi
  exit 1
fi

cd "$(dirname "$0")/.." || exit 2
run_check
