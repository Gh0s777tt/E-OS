#!/usr/bin/env bash
# eos-relibc-fresh.sh — after the relibc pin moves, make the build tree rebuild every program.
#
# Programs link relibc statically, from prefix/<target>/sysroot. make builds that sysroot only when
# it is missing, and cookbook does not track relibc as a dependency. So in a tree that was built
# before, a new pin changes the relibc package and nothing else: every program keeps the old
# relibc, and the build and all its checks still pass.
#
# This compares the pin with the one the tree was last cleaned for. When they differ, it removes
# the sysroot and the built recipes of that target. Sources and compilers stay.
#
#   scripts/eos-relibc-fresh.sh x86_64|aarch64     run in the build tree, before make
#   scripts/eos-relibc-fresh.sh --selftest
# Exit: 0 = the tree is ready, 1 = it could not be cleaned, 2 = wrong use.
set -euo pipefail

fresh(){ # arch
  local target="$1-unknown-redox" want have stamp recipe n=0
  want="$(sed -n 's/^rev = "\([0-9a-f]\{40\}\)".*/\1/p' recipes/core/relibc/recipe.toml)"
  [ -n "$want" ] || { echo "relibc-fresh: no rev in recipes/core/relibc/recipe.toml" >&2; return 1; }
  stamp="build/relibc-rev-$target"
  have="$(cat "$stamp" 2>/dev/null || true)"
  if [ "$have" = "$want" ]; then
    echo "relibc-fresh: $target is built with relibc ${want:0:8}"
    return 0
  fi
  echo "relibc-fresh: relibc ${have:0:8}${have:+ }-> ${want:0:8}, every $target recipe will be rebuilt"
  # Without the stamp an interrupted cleaning starts again.
  rm -f "$stamp"
  rm -rf "prefix/$target/sysroot" "prefix/$target/relibc-install" || return 1
  while IFS= read -r recipe; do
    recipe="$(dirname "$recipe")/target/$target"
    [ -d "$recipe" ] || continue
    rm -rf "$recipe" || return 1
    n=$((n + 1))
  done < <(find recipes -name source -prune -o -name target -prune -o -name recipe.toml -print)
  mkdir -p build
  echo "$want" > "$stamp"
  echo "relibc-fresh: removed the sysroot and $n built recipes"
}

selftest(){
  local out a b
  a="$(printf 'a%.0s' {1..40})"; b="$(printf 'b%.0s' {1..40})"
  tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT; cd "$tmp"
  local t=x86_64-unknown-redox
  mk(){ mkdir -p prefix/$t/{sysroot,gcc-install} recipes/core/{relibc,app}/target/$t recipes/core/app/{source,target/aarch64-unknown-redox}; touch recipes/core/app/recipe.toml; }
  pin(){ echo "rev = \"$1\"" > recipes/core/relibc/recipe.toml; }
  bad(){ echo "relibc-fresh selftest: $1" >&2; exit 1; }
  mk; pin "$a"; fresh x86_64 >/dev/null
  { [ ! -d prefix/$t/sysroot ] && [ ! -d recipes/core/app/target/$t ]; } || bad "a tree without a record was not cleaned"
  { [ -d prefix/$t/gcc-install ] && [ -d recipes/core/app/source ] && [ -d recipes/core/app/target/aarch64-unknown-redox ]; } || bad "removed too much"
  mk; fresh x86_64 >/dev/null
  { [ -d prefix/$t/sysroot ] && [ -d recipes/core/app/target/$t ]; } || bad "cleaned although the pin did not move"
  pin "$b"; fresh x86_64 >/dev/null
  { [ ! -d prefix/$t/sysroot ] && [ ! -d recipes/core/app/target/$t ]; } || bad "a moved pin did not clean the tree"
  : > recipes/core/relibc/recipe.toml
  if out="$(fresh x86_64 2>&1)"; then bad "a recipe without a rev was accepted: $out"; fi
  echo "relibc-fresh selftest: 4 cases, a moved relibc pin rebuilds every program"
}

case "${1:-}" in
  x86_64|aarch64) fresh "$1" ;;
  --selftest) selftest ;;
  *) echo "usage: eos-relibc-fresh.sh x86_64|aarch64|--selftest" >&2; exit 2 ;;
esac
