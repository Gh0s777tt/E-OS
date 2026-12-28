---
title: ADR-0012 — Kompilator i pakiety budują się domyślnie ze źródeł
status: accepted
last-reviewed: 2026-12-28
owner: Gh0s777tt
---

# ADR-0012 — Kompilator i pakiety budują się domyślnie ze źródeł

- **Status:** Przyjęty. Zastępuje w ADR-0002 jeden punkt: odrzucenie `REPO_BINARY=0` globalnie.
- **Data:** 2026-12-28
- **Dowód:** `.config`, `mk/prefix.mk`, `scripts/eos-check-tar-pins.py`, `CHANGELOG.md`

## Kontekst

ADR-0002 zostawił porty firm trzecich i kompilator jako gotowe pliki upstreamu. Oba leżą na
`static.redox-os.org` pod adresami **bez wersji**: pod tym samym adresem jest zawsze najnowszy plik.
Budowa od zera na czystym wolumenie, zmierzona 2026-12-28, zatrzymywała się w czterech miejscach:

1. **Kompilator.** Upstream przebudował archiwa, więc sumy w `mk/fetch-sha256.txt` przestały pasować
   i bramka słusznie odmówiła. Wpisanie nowych sum niczego by nie dało: nowy `gcc` wymaga
   `dl_iterate_phdr` i `link.h`, których `eos-relibc` nie ma.
2. **Pakiety.** Pobrane `bash`, `openssh` i `libxkbcommon` z 2026-12-20 wymagają `readline`,
   `libedit`, `libldns`, `libxcb` i `xkeyboard-config`, których ten obraz nie zawiera.
3. **Kompilator ze źródeł.** `host:xz` i `host:nghttp2` generowały `configure` z plikami libtoola
   Debiana. Katalog `source/` jest wspólny dla hosta i dla Redoksa, więc wersja dla Redoksa
   budowała się bez bibliotek współdzielonych i nie linkowały się `libxml2` ani `curl`.
4. **`shared-mime-info`.** GitLab tworzy archiwa `/-/archive/` na żądanie i tego dnia wysłał `bzip2`
   zamiast `gzip`. Treść była identyczna, suma `blake3` inna. Przepis bierze teraz commit wydania 2.4.

Do tego sześć przepisów (`gcc13`, `llvm21`, `rust`, `binutils-gdb`, `libtool`, `terminfo`) wskazywało
gałąź bez `rev`, więc budowało to, co akurat na niej leżało.

## Decyzja

- `.config` ustawia `PREFIX_BINARY?=0` i `REPO_BINARY?=0`.
- Każde źródło git osiągalne z konfiguracji obrazu lub z budowy kompilatora ma `rev`. Pilnuje tego
  `scripts/eos-check-tar-pins.py` (kontrola 12 w `ci-integrity.sh`), także dla `recipes/wip`.
- Przepisy hosta biorą pliki libtoola z `libtool-install` projektu (`COOKBOOK_LIBTOOL_DIR`).

`cookbook.lock` i reguła z ADR-0002 zostają: chronią forki, gdy ktoś włączy `REPO_BINARY=1`.

## Odrzucone warianty

- **Nowe sumy w `mk/fetch-sha256.txt`** — nowy kompilator nie pasuje do `eos-relibc`, a stara wersja
  nie jest już dostępna. Sumy zostają bez zmian, żeby bramka dalej odmawiała.
- **Własna kopia gotowych archiwów** — wymaga hostingu i osobnego podpisywania. Można do tego wrócić,
  gdy czas budowy będzie przeszkadzał.
- **Dodanie brakujących bibliotek do obrazu** — działa do następnej przebudowy po stronie upstreamu.

## Konsekwencje

- Czysty klon buduje obraz z tych samych wersji źródeł niezależnie od dnia.
- Pierwsza budowa trwa dłużej: 59 minut na `x86_64` z 14 wątkami i wypełnionym `sccache`, bez niego
  dłużej; drzewo zajmuje 51 GB. Kolejne korzystają z gotowego kompilatora w `prefix/`.
- `gcc13` stoi na rewizji sprzed zmiany wymagającej `dl_iterate_phdr`. Podniesienie go wymaga
  najpierw tej funkcji w `eos-relibc`.
- `libpng` i `vim` nadal korzystają z archiwów tworzonych przez GitHuba na żądanie. Ich sumy pasowały
  2026-12-28; gdy przestaną, poprawka jest ta sama co dla `shared-mime-info`.
- **Nie sprawdzono:** budowy `aarch64` i budowy na hoście innym niż `x86_64` Linux.
