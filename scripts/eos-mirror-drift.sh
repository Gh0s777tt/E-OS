#!/usr/bin/env bash
# eos-mirror-drift.sh — czy zadeklarowany typ repozytorium zgadza się z pomiarem.
#
# PO CO. `CLAUDE.md` §11 dzieli repozytoria na typy, a różnica między typem B (lustro,
# READ-ONLY) a typem C (fork z łatkami) to **czy fork niesie własny kod**. Dopóki nikt tego
# nie mierzył, granica rozmywała się po cichu: `U-164` pokazał, że `eos-pkgutils` figurował
# jako lustro, a niósł kliencką weryfikację podpisu manifestu (`R-703`) — której przez to
# nie było w obrazie. `U-169` zmierzył wszystkie 22 forki i znalazł kolejne cztery.
#
# KRYTERIUM. Commity ponad upstreamem dzielimy po **plikach**, nie po treści opisu:
# README / LICENSE / konfiguracja CI to obudowa forka (nadal lustro), cokolwiek innego
# to kod E-OS (fork typu C). Typ zadeklarowany jest w `repos.toml` w polu `type`.
#
#   scripts/eos-mirror-drift.sh              # sprawdź wszystkie, wyjdź != 0 przy rozjeździe
#   scripts/eos-mirror-drift.sh eos-netdb    # jedno repo
#   scripts/eos-mirror-drift.sh --list       # wypisz każdy własny commit i plik
#   EOS_MIRROR_DRIFT_SELFTEST=1 scripts/eos-mirror-drift.sh   # test bez sieci (U-248)
# Wymaga sieci, więc miejsce dla niego to zadanie **scheduled**, nie każdy push (§13).
set -uo pipefail

SELF="$(cd "$(dirname "$0")" && pwd)/${0##*/}"; cd "$(git rev-parse --show-toplevel 2>/dev/null || dirname "$(dirname "$0")")" || exit 1
LIST=0; ONLY=""
for a in "$@"; do case "$a" in --list) LIST=1 ;; *) ONLY="$a" ;; esac; done
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT

# Pliki, które fork może mieć własne, nie przestając być lustrem.
is_boilerplate() {
  case "$1" in
    README*|*/README*|LICENSE*|*/LICENSE*|COPYING*|.gitlab-ci.yml|.github/*|.gitignore) return 0 ;;
    *) return 1 ;;
  esac
}

REPOS_TOML="${EOS_REPOS_TOML:-repos.toml}"   # inny plik podaje tylko selftest

# Selftest bez sieci (U-248): lokalne repozytoria udają upstream i forki, a osobny repos.toml
# je opisuje. Upstream ma domyślną gałąź "trunk" -- ani master, ani main -- więc na gicie
# starszym niż 2.48 jego HEAD znajdzie tylko `remote set-head`. Każdy przypadek to jeden
# znany sposób, w jaki pomiar się mylił albo mógłby się pomylić.
selftest() {
  local T fails=0 out rc
  T="$(mktemp -d)" || return 2
  g() { git -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false -c init.defaultBranch=trunk "$@"; }
  fork() {  # <katalog> <gałąź> <plik>: klon upstreamu i jeden własny commit dotykający <pliku>
    g clone -q "$T/up" "$T/$1" && g -C "$T/$1" checkout -qb "$2" \
      && printf 'x\n' > "$T/$1/$3" && g -C "$T/$1" add -A && g -C "$T/$1" commit -qm "own: $3"
  }
  entry() {  # <nazwa> <typ> <katalog forka> [pinned_branch]
    printf '[[repo]]\nname = "%s"\ntype = "%s"\ngithub = "%s"\nupstream = "%s"\n' "$1" "$2" "$T/$3" "$T/up"
    if [ -n "${4:-}" ]; then printf 'pinned_branch = "%s"\n' "$4"; fi
    printf '\n'
  }
  check() {  # <opis> <repo> <kod> <musi być w wyjściu> [nie może być w wyjściu]
    local why=""
    # SELFTEST=0 jawnie: dziecko dziedziczy środowisko i bez tego samo wchodziłoby w selftest.
    out="$(EOS_MIRROR_DRIFT_SELFTEST=0 EOS_REPOS_TOML="$T/repos.toml" bash "$SELF" "$2" 2>&1)"; rc=$?
    [ "$rc" -eq "$3" ] || why="kod $rc, oczekiwano $3"
    if [ -z "$why" ] && ! grep -qF -- "$4" <<< "$out"; then why="brak: $4"; fi
    if [ -z "$why" ] && [ -n "${5:-}" ] && grep -qF -- "$5" <<< "$out"; then why="niepotrzebnie: $5"; fi
    if [ -z "$why" ]; then echo "selftest ok: $1"
    else echo "SELFTEST FAILED: $1 -- $why"; printf '%s\n' "$out" | sed 's/^/    /'; fails=$((fails + 1)); fi
  }
  if ! { g init -q "$T/up" && printf 'a\n' > "$T/up/a.c" && g -C "$T/up" add -A && g -C "$T/up" commit -qm base \
       && fork mirror master README.md && fork patched eos src.c && fork hidden master tool.c \
       && fork onlyeos eos lib.c && g -C "$T/onlyeos" branch -qD trunk \
       && g init -q "$T/unrelated" && g -C "$T/unrelated" checkout -qb master \
       && printf 'z\n' > "$T/unrelated/z.c" && g -C "$T/unrelated" add -A && g -C "$T/unrelated" commit -qm "own: z"; }; then
    echo "CANNOT RUN: nie udało się zbudować repozytoriów testowych" >&2; rm -rf "$T"; return 2
  fi
  { entry m-ok B mirror master; entry p-ok C patched eos; entry h-hidden B hidden master
    entry m-asC C mirror master; entry nopin C onlyeos; entry unrel C unrelated master; } > "$T/repos.toml"

  check "fork carrying only README, declared B -> OK" m-ok 0 "Kazdy fork ma typ zgodny"
  check "E-OS code on a branch upstream lacks, upstream HEAD 'trunk' -> C, OK (U-248)" p-ok 0 "Kazdy fork ma typ zgodny"
  check "code hidden in a repo declared B -> mismatch (U-164)" h-hidden 1 "≠ C"
  check "only README but declared C -> mismatch" m-asC 1 "≠ B"
  check "pinned branch missing in the fork -> instrument failure, not 'mirror' (U-248)" nopin 1 \
    "nie ma gałęzi 'master'" "Zadeklarowany typ"
  check "no common ancestor with upstream -> instrument failure, not 'mirror' (U-248)" unrel 1 \
    "wspólnego przodka" "Zadeklarowany typ"
  rm -rf "$T"
  if [ "$fails" -eq 0 ]; then echo "selftest ok: all cases"; return 0; fi
  return 1
}
if [ "${EOS_MIRROR_DRIFT_SELFTEST:-0}" = "1" ]; then selftest; exit $?; fi

entries=$(python3 - "$REPOS_TOML" <<'PY'
import re, sys
for b in open(sys.argv[1], encoding="utf-8").read().split("[[repo]]")[1:]:
    g = lambda k: (re.search(rf'^\s*{k}\s*=\s*"([^"]+)"', b, re.M) or [None, ""])[1]
    if g("upstream"):
        print("\t".join([g("name"), g("github"), g("upstream"),
                         g("pinned_branch") or "master", g("type") or "?"]))
PY
)

printf '%-18s %-5s %-9s %-9s %s\n' "REPO" "TYP" "WŁASNYCH" "WERDYKT" "OSTATNI WŁASNY COMMIT"
fail=0; checked=0; unknown=0; mismatch=0
while IFS=$'\t' read -r name gh up branch declared; do
  [ -n "$ONLY" ] && [ "$name" != "$ONLY" ] && continue
  checked=$((checked + 1))
  d="$WORK/$name"
  if ! git clone --quiet --filter=blob:none --no-checkout "$gh" "$d" 2>/dev/null; then
    printf '%-18s %-5s %-9s %-9s %s\n' "$name" "$declared" "?" "?" "nie udało się sklonować forka"
    unknown=$((unknown + 1)); continue
  fi
  git -C "$d" remote add upstream "$up" 2>/dev/null
  if ! git -C "$d" fetch --quiet --filter=blob:none upstream 2>/dev/null; then
    printf '%-18s %-5s %-9s %-9s %s\n' "$name" "$declared" "?" "?" "nie udało się pobrać upstreamu"
    unknown=$((unknown + 1)); continue
  fi
  # git < 2.48 nie zakłada upstream/HEAD przy fetch. Bez niego merge-base niżej szukał
  # `upstream/<nasza gałąź>`, której upstream nie ma, i każdy fork na gałęzi `eos-*` wychodził
  # jako lustro (U-248). Nieudane set-head zostawia stan jak dotąd: tylko upstream/$branch.
  git -C "$d" remote set-head upstream --auto > /dev/null 2>&1
  # Brak gałęzi to nie "zero własnych commitów", tylko pomiar, którego nie było. Do U-248 oba
  # wyglądały tak samo i eos-users (praca na `eos`, wpis bez pinned_branch) przez trzy miesiące
  # wychodził jako lustro, a komunikat radził zmienić typ albo usunąć kod z forka.
  if ! git -C "$d" rev-parse --verify --quiet "origin/$branch" > /dev/null; then
    printf '%-18s %-5s %-9s %-9s %s\n' "$name" "$declared" "?" "?" \
      "fork nie ma gałęzi '$branch' -- ustaw pinned_branch w repos.toml"
    unknown=$((unknown + 1)); continue
  fi

  own=$(git -C "$d" rev-list --count "origin/$branch" --not --remotes=upstream 2>/dev/null || echo 0)
  last=$(git -C "$d" log -1 --format='%s' "origin/$branch" --not --remotes=upstream 2>/dev/null | cut -c1-40)

  # Pliki dotknięte WYŁĄCZNIE przez nasze commity — liczone od punktu rozejścia.
  mb=$(git -C "$d" merge-base "origin/$branch" upstream/HEAD 2>/dev/null \
       || git -C "$d" merge-base "origin/$branch" "upstream/$branch" 2>/dev/null)
  # Bez punktu rozejścia nie wiadomo, co jest nasze. Dotąd pusty $mb po cichu dawał code=0,
  # czyli "lustro" (U-248) -- teraz to pomiar nierozstrzygnięty, nazwany po imieniu.
  if [ -z "$mb" ]; then
    printf '%-18s %-5s %-9s %-9s %s\n' "$name" "$declared" "?" "?" \
      "brak wspólnego przodka z upstreamem -- nie da się ustalić, co jest nasze"
    unknown=$((unknown + 1)); continue
  fi
  code=0; code_files=""
  while IFS= read -r f; do
    [ -z "$f" ] && continue
    if ! is_boilerplate "$f"; then code=$((code + 1)); code_files="$code_files $f"; fi
  done <<< "$(git -C "$d" diff --name-only "$mb" "origin/$branch" 2>/dev/null)"

  # Zmierzony typ: cokolwiek poza obudową ⇒ fork typu C.
  measured="B"; [ "$code" -gt 0 ] && measured="C"
  if [ "$declared" = "$measured" ]; then verdict="OK"
  elif [ "$declared" = "?" ]; then verdict="BRAK"; fail=1; mismatch=1
  else verdict="≠ $measured"; fail=1; mismatch=1; fi

  printf '%-18s %-5s %-9s %-9s %s\n' "$name" "$declared" "$own" "$verdict" "${last:-—}"
  if [ "$LIST" = "1" ] && [ "${own:-0}" != "0" ]; then
    git -C "$d" log --format='      · %s' "origin/$branch" --not --remotes=upstream 2>/dev/null | cut -c1-92
    [ "$code" -gt 0 ] && printf '      → własny kod (%d plików):%s\n' "$code" "$(echo "$code_files" | cut -c1-70)"
  fi
  if [ "$verdict" != "OK" ] && [ "$code" -gt 0 ]; then
    printf '      → niesie własny kod, m.in.:%s\n' "$(echo "$code_files" | cut -c1-70)"
  fi
done <<< "$entries"

echo "---- sprawdzonych=$checked, nierozstrzygniętych=$unknown ----"
# Repozytoria nierozstrzygnięte (nieudany clone albo fetch; od U-248 także brak gałęzi
# i brak punktu rozejścia -- wszystkie w pętli wyżej) były zliczane
# i wypisywane, ale NIE wpływały na kod wyjścia — a skrypt kończył się zdaniem "Każdy fork ma
# typ zgodny z tym, co faktycznie niesie". To zdanie jest nieprawdziwe, gdy części forków
# w ogóle nie zmierzono, a trwała awaria (repo skasowane, przemianowane, zepsute
# uwierzytelnienie) wyglądała dokładnie tak samo jak chwilowy problem z siecią: zielono.
#
# Konwencja projektu jest tu ustalona: `cannot()` w ci-integrity.sh (U-177) wypisuje
# "FAIL (instrument)" i ustawia fail=1. "Nie dało się zmierzyć" jest czerwone, tylko nazwane
# inaczej niż "zmierzono i się nie zgadza".
if [ "$unknown" -ne 0 ]; then
  echo "FAIL (instrument): $unknown repozytorium/-ów nierozstrzygniętych — ich typu NIE zmierzono."
  echo "  Nie mogę twierdzić, że każdy fork jest zgodny, skoro części nie sprawdziłem."
  echo "  Bywa przejściowe (sieć); jeśli wraca, sprawdź czy fork istnieje i czy da się go sklonować."
  fail=1
fi
# Rada "popraw type albo usuń kod" pasuje tylko do rozjazdu zmierzonego. Przy samym
# nierozstrzygniętym była szkodliwa: kazała zmieniać dane, których nikt nie zmierzył (U-248).
if [ "$mismatch" -ne 0 ]; then
  cat <<'MSG'
Zadeklarowany typ nie zgadza sie z pomiarem. To nie jest kosmetyka: repo opisane jako
lustro (typ B) nikt nie audytuje ani nie testuje jak kodu E-OS, wiec wlasny kod chowa sie
w nim niezauwazony - dokladnie tak zginela kliencka weryfikacja podpisu (U-164).
Popraw pole `type` w repos.toml ALBO usun kod z forka. Nie popraw samego opisu w CLAUDE.md.
MSG
fi
if [ "$fail" -ne 0 ]; then exit 1; fi
echo "Kazdy fork ma typ zgodny z tym, co faktycznie niesie."
