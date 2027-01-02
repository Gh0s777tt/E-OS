# CLAUDE.md — kontrakt pracy w E-OS

**Ostatni przegląd:** 2026-08-30 · **Właściciel:** E-ForgeDev · **Status:** obowiązujący

To jest **kontrakt, nie poradnik**. Reguły w §4 są twarde: zmiana, która ich nie spełnia, nie jest
skończona, niezależnie od tego, jak dobrze wygląda.

---

## 1. Czym jest ten produkt

E-OS to **dystrybucja Redox OS** — systemu z mikrojądrem napisanym w Rust — z dołożonym
łańcuchem zaufania: weryfikowanym rozruchem, hybrydowo podpisanym indeksem pakietów i kuratorowanym
pulpitem. Nie jest to system pisany od zera i nigdy nie należy go tak przedstawiać.

**Cel produktowy:** Redox z prawdziwym łańcuchem zaufania. Nie Tails, nie Qubes, nie GrapheneOS —
te robią co innego i porównywanie się z nimi jest nieuczciwe wobec czytelnika.

## 2. To repozytorium

Repozytorium **orkiestrujące**. Nie zawiera kodu systemu operacyjnego.

| Katalog | Zawartość |
|---|---|
| `recipes/` | receptury budowania — co z czego powstaje |
| `config/` | definicje obrazów per architektura i wariant |
| `src/` | **vendorowany upstreamowy `redox_cookbook`** — binarki `repo`, `repo_builder`, `cookbook_redoxer` |
| `tools/eos-repo-sign` | **kod własny E-OS** — podpis hybrydowy ed25519 + ML-DSA-65 |
| `scripts/` | automatyzacja budowania, podpisywania, publikacji i weryfikacji |
| `mk/`, `Makefile` | system budowania |
| `podman/` | definicje kontenerów |
| `docs/` | dokumentacja, w tym raporty audytu |

**Rozróżnienie, które ma znaczenie przy każdej zmianie:** `src/` to kod upstreamu. Nie oceniamy go
jako własnego i nie refaktoryzujemy dla estetyki — ale **ponosimy jego konsekwencje**, bo to on
buduje system. Kod własny to `tools/`, `scripts/`, `recipes/core/*` i cztery forki.

---

## 3. Polecenia — zweryfikowane, nie przepisane

Wszystkie sprawdzone 2026-08-30 na hoście referencyjnym (Apple Silicon macOS + podman).

### Budowanie

```bash
bash scripts/eos-build.sh x86_64      # albo aarch64
```

**Nie używaj `make all` z katalogu projektu.** Ten katalog leży na exFAT, którego podman nie
podmontuje; `eos-build.sh` buduje w wolumenie i to jest jedyna działająca ścieżka na tym hoście.

### Uruchamianie

```bash
bash scripts/ci-boot-smoke.sh ~/eos-artifacts/eos-x86_64-harddrive.img 300 --arch x86_64
# -> boot-smoke: PASS — reached userspace login
```

### Testy

```bash
podman run --rm --network=host -v eos-work:/work -v eos-root:/root localhost/redox-base:latest \
  bash -lc 'cd /work/redox && cargo test --release'
cd tools/eos-repo-sign && cargo test
```

Stan faktyczny: `redox_cookbook` ma **15 testów** (12 w `src/lib.rs` + 3 w `src/bin/repo.rs`;
9 z nich to kod upstreamu, 6 dołożono 2026-08-30 w `2c836aef5` i `0029fb7e6`),
`tools/eos-repo-sign` **9**, fork `eos-pkgutils` **33**. `src/bin/repo_builder.rs`
i `src/cook/package.rs` — **zero**. To jest dług, nie stan docelowy.

### Kontrole

```bash
bash scripts/ci-integrity.sh                    # bramka integralności (24 kontroli + sonda 0)
python3 scripts/eos-check-roadmap.py            # kontrola 16: kotwice, numery, jeden status na ID, ✅ tylko z dowodem
bash scripts/eos-check-assets.sh                # kontrola 17: duplikaty, > 5 MB, sieroty w assets/
python3 scripts/eos-check-summary.py            # kontrola 18: docs/SUMMARY.md = drzewo docs/
python3 scripts/eos-check-roadmap-page.py       # kontrola 19: strona roadmapy = ROADMAP.md §3.4
python3 scripts/eos-check-changelog-sections.py # kontrola 20: wpis nie stoi pod wydaniem, które już wyszło
python3 scripts/eos-check-claude-refs.py        # kontrola 21: każdy §N w tym pliku istnieje; sekcje po kolei
bash scripts/eos-check-shell-strict.sh          # kontrola 22: skrypty własne mają -u i pipefail (nie -e)
python3 scripts/eos-check-dod-refs.py           # kontrola 23: kopie listy z §6 wskazują na §6
python3 scripts/eos-check-optional-apps.py      # kontrola 24: manifest aplikacji opcjonalnych = receptury + obraz
bash scripts/eos-repos.sh pins --strict         # -> pins ok=25 drift=1 (non-allowlisted=0) split-pin=0
bash scripts/verify.sh --fast                   # etap `shell-lint`: skrypty własne, nie jeden glob
osv-scanner scan source --lockfile Cargo.lock
hadolint podman/*containerfile
gitleaks detect --config .gitleaks.toml --no-banner --redact
```

### Pakowanie i publikacja

```bash
EOS_REPO_SIGN_KEY=<ścieżka-poza-repo> bash scripts/publish-repo.sh x86_64-unknown-redox
```

Bez `EOS_REPO_SIGN_KEY` skrypt **odmawia** spakowania niepodpisanego indeksu. Obejście wymaga
jawnego `EOS_ALLOW_UNSIGNED=1` — i to jest wzorzec do naśladowania wszędzie indziej.

---

## 4. Styl, nazewnictwo i konwencje katalogów

- **Rust**: `rustfmt.toml` i `clippy.toml` są wspólne dla całego ekosystemu — jedna konfiguracja,
  nie dwadzieścia cztery. Kod własny E-OS ma **zero `unsafe`**; jeśli musisz go dodać, wymagany
  jest komentarz `SAFETY:` (bramka `ci-integrity.sh` kontrola 4).
- **Powłoka**: `set -euo pipefail`, `shellcheck` bez błędów. Obecny stan: **0 błędów** w 50 skryptach.
- **Commity**: Conventional Commits. Zakres to obszar, nie plik. Treść commita tłumaczy **dlaczego**
  i **co zmierzono**, nie powtarza diffa.
- **Końce linii**: `.gitattributes` jest jedynym źródłem prawdy. `CHANGELOG.md` jest przypięty na
  **CRLF** — bramka to sprawdza i psuje się to łatwo przy zapisie z Pythona w trybie tekstowym.
- **Nazewnictwo**: skrypty własne E-OS mają przedrostek `eos-`; skrypty odziedziczone z upstreamu
  zostają pod swoimi nazwami.
- **Dokumentacja**: nagłówek z tytułem, statusem, datą przeglądu i właścicielem.

---

## 5. Protokół weryfikacji — reguły twarde

Te reguły nie podlegają negocjacji ani ocenie sytuacyjnej. Każda z nich powstała po tym, jak jej
brak **coś zepsuł** — odniesienia są podane, żeby nie były abstrakcją.

### 5.1 Każda zmiana ma testy

Nowe albo zaktualizowane. Bez wyjątku milczącego.

**Jeśli testu napisać się nie da** — napisz wprost dlaczego i uzyskaj zgodę **przed** złożeniem
zmiany. „Nie dało się" bez uzasadnienia jest odmową, nie wyjaśnieniem.

### 5.2 Zmiana jest skończona dopiero, gdy przechodzą wszystkie

| Kontrola | Polecenie |
|---|---|
| build | `bash scripts/eos-build.sh <arch>` |
| pełny zestaw testów | `cargo test --release` w kontenerze **oraz** `cd tools/eos-repo-sign && cargo test` |
| lintery | `shellcheck`, `cargo clippy` |
| typy | `cargo check` |
| skanery bezpieczeństwa | `gitleaks`, `osv-scanner`, `hadolint` |
| bramka integralności | `bash scripts/ci-integrity.sh` |

**Zielony build nie jest dowodem.** Patrz §5.3.

### 5.3 Weryfikuj artefakt, nie kod wyjścia

**Każdą zmianę trzeba uruchomić, nie przemyśleć.** Do opisu zmiany wkleja się **prawdziwe wyjście
polecenia**, nie jego streszczenie.

Po zmianie dotykającej tego, co trafia do obrazu albo do indeksu, sprawdź **wytworzony plik**:

```bash
strings -a <binarka> | grep -q "<charakterystyczny ciąg nowej funkcji>"
grep -E "^(serial|expires)" repo.toml
# montowanie obrazu i odczyt jego zawartości
```

**Zmierzone trzy razy w ciągu jednego dnia** (`U-224`): build kończył się sukcesem, a zmiana nie
działała. `make` nie przebudowuje narzędzi hosta, więc indeks powstawał starą binarką i wychodził
bez pola, które źródło już potrafiło zapisać.

### 5.4 Bramka sprawdzająca obecność nie jest bramką

Każda kontrola musi mieć **test negatywny** — dowód, że potrafi odmówić.

Przykłady z tego repozytorium, wszystkie prawdziwe:
- `grep -q 'SYNC:' README.md` przechodzi przy dowolnej wartości markera. Marker deklarował `U-152`,
  gdy CHANGELOG był na `U-224` — **72 pozycje rozjazdu**, bramka zielona.
- `serial` z zamrożonego licznika zawsze spełnia `>= znacznik`. Zapadka wyglądała na uzbrojoną
  i nie chroniła niczego.
- `cmd | tail` w kontenerze oddaje status `tail`, nie `cmd`. `cargo: command not found` przejechało
  bez zatrzymania mimo `set -e`.

**Jeśli nie umiesz pokazać, kiedy kontrola pada — nie masz kontroli.**

### 5.5 Domyślnie fail-closed, wyjątek jawny

Budowa bez zabezpieczenia **wymaga jawnej zmiennej środowiskowej**. Wzorzec poprawny:
`publish-repo.sh` odmawia bez klucza, obejście to `EOS_ALLOW_UNSIGNED=1`.

Wzorzec błędny, wciąż obecny: brak klucza rozruchu daje bootloader **bez weryfikacji** i sukces
builda, a jedyne ostrzeżenie zjada `| tail -3` w `eos-build.sh:62` (znalezisko `C-2`).

### 5.6 Zmiany dotykające rozruchu, kryptografii, aktualizacji lub granic uprawnień

Wymagają **dodatkowo**, w opisie zmiany:

1. **pisemnej analizy ryzyka** — co się stanie, jeśli to zawiedzie, i kto to zauważy;
2. **planu wycofania** — konkretnych poleceń, nie „przywrócimy poprzednią wersję".

Obszary objęte: `recipes/core/bootloader`, `recipes/core/kernel`, `tools/eos-repo-sign`,
`src/cook/package.rs`, `src/bin/repo_builder.rs`, `config/*/eos.toml` w części `[[files]]`
dotyczącej kluczy i `login_schemes.toml`, oraz forki `eos-bootloader`, `eos-kernel`, `eos-pkgutils`.

### 5.7 Zakazy

- **Bez commitów na `main`.** Gałąź, potem merge request.
- **Bez `force-push`.** Nigdy, także „tylko na swojej gałęzi".
- **Bez sekretów.** Materiał klucza nie trafia do repozytorium ani do logu. Wygenerowanie klucza
  podpisującego jest **działaniem człowieka** i nie jest automatyzowane.
- **Bez niezwiązanych zmian w jednym MR.** Jedna zmiana logiczna na MR.
- **Bez ręcznej edycji plików generowanych.** `Cargo.lock`, `cookbook.lock`, `sbom/*.cdx.json`,
  `docs/reference/third-party-licenses.md` — **regeneruj**, nie poprawiaj.
- **Bez `--wipe-caches`.**
- **Bez ręcznej edycji repozytoriów typu B.**

### 5.8 Dokumentacja w tym samym MR

`README.md`, `CHANGELOG.md`, `ROADMAP.md` i `ARCHITECTURE.md` aktualizuje się **w tej samej zmianie**,
która ich dotyczy. Nie w następnej, nie „przy okazji".

Audyt znalazł w tym repozytorium README twierdzące, że klucz nie istnieje, gdy istniał i był wpięty
w obraz, oraz wymieniające dwie aplikacje, których w obrazie nie ma. To jest koszt odkładania.

### 5.9 Testowanie wielostopniowe — jeden kierunek to za mało

Jeden test sprawdzający jedną rzecz w jeden sposób daje **jeden** rodzaj pewności i **fałszywe
poczucie** reszty. Ta sesja dostarczyła na to tyle przykładów, że przestaje to być teorią:

| co pokazało zieleń | czego nie sprawdzało |
|---|---|
| `make build/fstools.tag` → „up to date" | binarka instalatora miała datę sprzed **dwóch miesięcy** |
| `cargo test` → „ok" | test uruchomiono na **starej** kompilacji, bo `cp -p` przeniósł datę pliku |
| `_ => bail!("block size not supported")` | gałąź **nieosiągalna** — wartość była stałą 512 |
| `grep BOOTX64` na całym obrazie | trafiał w ciąg **wewnątrz roota**, nie w ESP |
| `pins --strict` → DRIFT | porównywał z **lustrem GitHuba**, nie z GitLabem |
| „wszystkie gałęzie scalają się czysto" | lokalny klon miał **nieaktualne referencje** |

Dlatego każda zmiana warta testu jest testowana na **kilku poziomach**, a nie na jednym.
Nie wszystkie poziomy dotyczą każdej zmiany — ale pominięcie poziomu jest **decyzją do
uzasadnienia**, nie domyślnym zachowaniem.

**Poziom 1 — kontrakt.** Test jednostkowy na to, co funkcja obiecuje. Wejście, wyjście, błąd.

**Poziom 2 — mutacja.** *Czy ten test w ogóle potrafi zawieść?* Zepsuj celowo to, czego test
pilnuje, i sprawdź, że pada — **i że pada właśnie ten test, a nie inny**. Test, którego nigdy
nie widziałeś na czerwono, jest hipotezą, nie kontrolą. Przy `R-607a` mutacja przepuszczająca
4096 zabiła dokładnie jeden z trzech testów; to jest ten dowód.

**Poziom 3 — ścieżka porażki.** Sprawdź, co się dzieje, gdy jest **źle**: brak pliku, złe hasło,
przerwane zasilanie, urządzenie zgłaszające bzdurę. Większość defektów tej sesji siedziała
w ścieżkach, których nikt nie przeszedł, bo wszyscy testowali sukces.

**Poziom 4 — kontrola przeciwna.** Uruchom ten sam pomiar na kodzie **sprzed** zmiany. Jeżeli
przed i po wygląda tak samo, nie zmierzyłeś swojej zmiany. Przy `R-612a` dopiero to pokazało
różnicę: stary kod → `FAT12, 1× BOOTX64`, nowy → `brak systemu plików, 0× BOOTX64`.

> **Mierz to polecenie, które wykona się w produkcji, nie to, które wpisałeś ręcznie.** Zmierzone
> 2026-09-03 (`PR-008`): ustaliłem ręcznie, że `cargo zigbuild --target x86_64-unknown-linux-gnu`
> buduje produkt na Linuksa — i to była prawda. Potem napisałem `packaging/release.sh`, który dla
> Linuksa wołał **zwykłe `cargo build`**, i ogłosiłem cel za udowodniony. Nagłówek skryptu twierdził
> przy tym, że kros na Linuksa **nie działa** — co też kiedyś było prawdą i przestało nią być po
> włączeniu `fontconfig-dlopen`. Cztery niezależne przebiegi wpadły w to samo: każdy skompilował
> całość poprawnie i padł **na linkowaniu**, po ~20 minutach, na `ld: unknown options: --as-needed`.
> Pomiar był prawdziwy, a mimo to fałszywie uzasadniał zdanie o **skrypcie**, bo skrypt robił coś
> innego niż pomiar. Odtąd: dowodem na „cel X się buduje" jest **przebieg tej ścieżki, którą pójdzie
> CI i operator**, a nie równoważnego polecenia wpisanego z palca.

**Poziom 5 — integracja na prawdziwym poleceniu.** Nie na zastępniku. `make live`, nie „symulacja
make". Jeżeli produkt buduje się w kontenerze z `--device /dev/fuse`, to test bez tego urządzenia
mierzy inny system.

**Poziom 6 — artefakt.** Otwórz to, co powstało (§5.3). Sygnatury, rozmiary, zawartość — nie kod
wyjścia. `file` mówiące „bootable" i `dd` czytające `CD001` z offsetu 0x8001 to dwa różne dowody
tej samej rzeczy i warto mieć oba.

**Poziom 7 — adwersarz.** Przy zmianach dotyczących uprawnień, kluczy, rozruchu i aktualizacji:
spróbuj **złamać** gwarancję, nie potwierdzić ją. Zapis dowolnego pliku przez `/tmp/pkg_download`
został udowodniony podstawieniem dowiązania i zmierzeniem 868 992 bajtów zapisanych jako root —
żaden test funkcjonalny by tego nie pokazał.

**Poziom 8 — goły sprzęt.** QEMU nie dowodzi, że firmware uruchomi nośnik, że dysk 4Kn zostanie
poprawnie rozpoznany ani że sterownik zadziała na prawdziwym chipsecie. Co wymaga metalu, jest
oznaczone ⚙️ w roadmapie i **nie liczy się jako zweryfikowane**, dopóki ktoś tego nie uruchomi.

### 5.10 Pokrycie mierzone na bieżąco, z podłogą, która potrafi zawieść

Pokrycie jest **mierzone przy każdym przebiegu** `scripts/verify.sh`, nie raz na kwartał.

| zakres | reguła |
|---|---|
| `tools/eos-repo-sign` — kod własny E-OS | **bramka**: `cargo llvm-cov --fail-under-lines 38` |
| `Cargo.toml` w korzeniu — vendorowany `redox_cookbook` | **doradczo**: liczba wypisana, bez progu |

Asymetria jest celowa: bramkowanie pokrycia cudzego kodu to relitygowanie drzewa, którego nie
utrzymujemy (§11, typ B/C).

Trzy reguły, bez wyjątków:

1. **Podłoga nigdy nie spada.** Podniesienie progu jest zwykłym commitem. Obniżenie wymaga
   zgody właściciela i uzasadnienia w treści commita.
2. **Liczba bez kierunku jest bezużyteczna.** W opisie zmiany podaje się pokrycie **przed
   i po**, nie samo „po".
3. **Wysokie pokrycie nie jest dowodem.** Można mieć 100% linii i zero testów mutacyjnych —
   wtedy wiadomo, że kod się *wykonał*, nie że jest *sprawdzony*. Pokrycie mówi, czego
   **na pewno nie sprawdzono**; nie mówi, co sprawdzono dobrze.

Bieżący stan, zmierzony 2026-08-31 (`cargo llvm-cov --summary-only`): `tools/eos-repo-sign`
— **41,06 % linii** (263 linie, 155 niepokrytych), **38,12 % regionów**, **33,96 % funkcji**;
próg 38. Vendorowany
cookbook — 9 testów, bez progu.

### 5.11 Każda zmiana jest weryfikowana, zanim nazwie się skończoną — tabela: rodzaj zmiany → kontrola

Reguły §5.1–§5.10 mówią *jak* weryfikować kod. Ta tabela mówi, **co uruchomić dla każdego rodzaju
zmiany**, żeby żadna klasa plików nie wchodziła do `main` bez kontroli, która potrafi zaświecić na
czerwono. Zasada: **nie ma zmiany „tylko w dokumentacji", „tylko w konfiguracji" ani „tylko w
skrypcie" — jest zmiana, która ma swoją bramkę, albo zmiana, której nie wolno scalić.** Jeśli dla
rodzaju zmiany bramki nie ma, pierwszym krokiem jest ją dopisać (do `scripts/verify.sh` albo
`scripts/ci-integrity.sh`), a dopiero drugim — zrobić zmianę. Wynik każdej kontroli (prawdziwe
wyjście, nie „przeszło") wkleja się do opisu MR (§6).

| co zmieniasz | co musi przejść przed commitem | polecenie | test negatywny (§5.4) |
|---|---|---|---|
| kod własny (`tools/`, forki typu A) | fmt, clippy `-D warnings`, `cargo test`, pokrycie ≥ podłoga (§5.10), `cargo-deny`, `osv-scanner` | `bash scripts/verify.sh` | jeden test, który pada bez zmiany — pokazany na czerwono |
| kod vendorowany (typ B, `src/`, `recipes/**`) | forma upstreamu (`ADR-0003`), `ci-integrity.sh` kontrole 1/4/5, `cargo test` na manifeście głównym; pin blake3 dla tarballi (kontrola 12) | `bash scripts/verify.sh --fast && bash scripts/ci-integrity.sh` | zepsuty TOML receptury → `eos-check-tar-pins.py` BAD |
| `config/**/*.toml` | składnia TOML, kontrola 9 (`50_redox`/klucz), lista pakietów istnieje w `recipes/` (`eos-check-tar-pins.py`), boot-smoke tej architektury, gdy zmienia się zestaw pakietów lub init | `bash scripts/ci-integrity.sh && bash scripts/ci-boot-smoke.sh <arch>` | wpis pakietu bez receptury → czerwono |
| `mk/*.mk`, `Makefile`, `podman/*` | `make -n <cel>` na czysto, `hadolint` na containerfile'ach, `actionlint`/`yamllint` nie dotyczą; **każdy cel z `$(MAKE)` propaguje status** (P-14 nie dotyczy, ale `mk/repo.mk` — pułapka `;` vs `&&`) | `bash scripts/verify.sh --fast` + jeden pełny `eos-build.sh <arch>` przy zmianie ścieżki budowania | wymuszony błąd w celu podrzędnym → `make` kończy się ≠ 0 |
| `scripts/*.sh`, `scripts/hooks/*` | `shellcheck -S error` (blokuje) i `-S warning` (doradczo, ale nowe trafienia w skryptach **własnych** się usuwa), kontrole 5/13 (`set -u` w `$(( ))`, tablice pod `set -u`), **nagłówek z opisem i `--help`**, kod wyjścia 1 ≠ 2 (§13.1) | `bash scripts/verify.sh --fast` | uruchom skrypt na wejściu, na którym ma paść — musi paść, a nie zakończyć się 0 (§5.9, poziom 2) |
| `scripts/*.py` | `python3 -m py_compile`, kontrola 14 (ścieżki w dokumentach), `pyflakes` gdy jest | `bash scripts/ci-integrity.sh` | jak wyżej |
| `.gitlab-ci.yml`, `.github/workflows/*.yml` | `yamllint`, `actionlint` (GitHub), `glab ci lint` (GitLab); żadne nowe `allow_failure: true` bez zdania *dlaczego* w komentarzu; każda nowa bramka ma `rules`, które **kiedyś są prawdziwe** | `bash scripts/verify.sh --fast` (etap `actionlint`) + `glab ci lint` | `allow_failure` przypadkowo `true` → recenzent ma to zobaczyć w diffie; dla joba: podmień polecenie na `false` na gałęzi i sprawdź, że pipeline jest czerwony |
| dokumentacja (`*.md`, `docs/SUMMARY.md`) | kontrola 14 (`eos-check-doc-paths.py`), kotwice `](#...)` istnieją, **brak zdublowanych numerów podsekcji**, CRLF zachowane tam, gdzie przypięte (`CHANGELOG.md`), `lychee --offline` gdy jest, `mdbook build` gdy zmienia się `SUMMARY.md`; **ROADMAP:** kontrola 16 (`eos-check-roadmap.py`) sprawdza kotwice `](#…)`, brak zdublowanych numerów nagłówków, **jeden status na identyfikator** (reguła 3: defekt tylko, gdy ten sam ID ma dwa RÓŻNE znaczniki; wiersze bez znacznika i ID spoza `ID_RE` — `V2-MS*`, `V2-STD*`, `ADR-*` — pomija) i ✅ tylko z dowodem `U-NNN`/MR/#issue w tym samym wierszu; **unikalność nowego ID w rodzinie (Annex A) nie ma bramki** — drugi wiersz z tym samym ID i tym samym statusem przechodzi (zmierzone 2026-09-04/05: zdublowany wiersz `RH-018` ✅ → `298 identifiers, 0 defects`, `ci-integrity.sh` PASS; `R-F26` ma dziś dwa wiersze ✅, `ROADMAP.md:868` i `:1619`), więc przed dopisaniem sprawdź `grep -n '<ID>' ROADMAP.md` — ID może legalnie wracać tylko w tabelach bez statusu (Annex B/C, ROADMAP §18.4) | `python3 scripts/eos-check-doc-paths.py && bash scripts/ci-integrity.sh` + `scripts/eos-check-roadmap.py` (kotwice, zdublowane numery nagłówków, jeden status na ID, ✅ z dowodem — **nie** unikalność ID) | wstaw ścieżkę do nieistniejącego pliku → kontrola 14 czerwona; zdubluj `### 6.3` → skrypt czerwony; zdubluj wiersz ID ze **zmienionym** statusem → `FAIL: … has 2 statuses across rows …`; z tym samym statusem → zielony (bramki nie ma) |
| `docs/roadmap/index.html` (strona statusu) | kontrola 19 (`eos-check-roadmap-page.py`): każdy kafelek kamienia milowego **pokazuje** znacznik z `ROADMAP.md` §3.4, każdy cytowany identyfikator istnieje jako wiersz roadmapy, każdy `ADR-NNNN` jako plik w `docs/adr/`. Strona **nie jest** drugą roadmapą — jest jej widokiem | `python3 scripts/eos-check-roadmap-page.py && bash scripts/ci-integrity.sh` | przestaw znacznik po jednej ze stron → czerwono z nazwą kamienia; ukryj `ROADMAP.md` → **exit 2**, nie 1 |
| `CHANGELOG.md` | wpis `U-NNN`/MR z **czym zweryfikowano**; CRLF; numer nie użyty wcześniej; **wpis stoi w sekcji, do której należy** — kontrola 20 odmawia, gdy wiersz pod `## [x.y.z] - DATA` cytuje datę **późniejszą** niż to wydanie | `bash scripts/ci-integrity.sh` (CRLF, sekcje) | przenieś dzisiejszy wpis pod wydane `[0.2.0]` → czerwono z numerem wiersza |
| `CLAUDE.md` | każda cytowana strona `docs/…md` istnieje (kontrola 14 — regex w `eos-check-doc-paths.py:83` widzi **tylko** ścieżki `docs/…md`) i każde cytowane `§N` prowadzi do sekcji (kontrola 21, `eos-check-claude-refs.py`); **istnienie nazwanych `scripts/*` nie ma bramki** — żadna kontrola `ci-integrity.sh` nie czyta ścieżek `scripts/` z `CLAUDE.md`, a skasowanie skryptu, który `ci-integrity.sh` sam wykonuje, czerwieni wywołującą go kontrolę (np. 16 dla `eos-check-roadmap.py`) z mylącym komunikatem — kontrolę 14 tylko wtedy, gdy skasujesz jej własny `eos-check-doc-paths.py`; sprawdzaj ręcznie `ls` na każdej nazwanej ścieżce, a przy zmianie numeracji `grep -n 'CLAUDE.md §'` w repo | jak dokumentacja | wstaw ścieżkę `docs/<nie-ma>.md` → kontrola 14 czerwona; usunięcie nazwanego skryptu, którego żadna bramka nie wykonuje, **nie** czerwieni niczego (zmierzone 2026-09-04/05: `git rm scripts/eos-rebase-check.sh` — nazwany w `CLAUDE.md:512` — → kontrola 14 zielona, `ci-integrity.sh` PASS); skrypt, który `ci-integrity.sh` sam wykonuje, czerwieni swoją kontrolę z mylącym komunikatem, nigdy 14 |
| `keys/`, `.gitleaks.toml`, `osv-scanner.toml`, `deny.toml` | `gitleaks detect` na drzewie, `pins --strict`, dla kluczy: **wyłącznie publiczne** i opisane w `keys/README.md` | `bash scripts/verify.sh` (etapy `gitleaks`, `cargo-deny`, `osv-scanner`) | podłóż fałszywy klucz prywatny w tymczasowym pliku → `gitleaks` czerwony (i usuń go) |
| `assets/`, `docs/img/` | żaden plik > 5 MB bez pytania (§7); brak duplikatów (ta sama suma w dwóch katalogach); każdy obraz cytowany z dokumentu | `scripts/eos-check-assets.sh` | duplikat → czerwono |
| receptura nowego produktu / repozytorium typu A | pin w `repos.toml` **i** w recepturze zgodny (`pins --strict`), lustro GitHub zsynchronizowane, boot-smoke z nowym pakietem, wiersz w README *Shipped* | `bash scripts/eos-repos.sh pins --strict && bash scripts/ci-boot-smoke.sh <arch>` | rozjazd pinów → `pins --strict` ≠ 0 |

**Trzy pułapki, przez które ta tabela istnieje.** (1) Zmiana „tylko w dokumentacji" scaliła
`docs/architecture/overview.md` jako drugi punkt wejścia obok `ARCHITECTURE.md` i przez rok nikt nie
wiedział, który jest pierwszy (Annex C.2 roadmapy). (2) `ROADMAP.md` dostał dwa razy `### 6.3`
(2026-09-02) — kotwica wskazywała pierwszy, treść była w drugim; żadna bramka tego nie widziała.
(3) `.github/workflows/docs.yml:6` przez tygodnie wskazywał nieistniejącą ścieżkę, bo kontrola 14
wyłączała się na całej linii z URL-em (§1.4 roadmapy). Każda z tych trzech była „zmianą bez ryzyka".

---

## 6. Definicja ukończenia

**To jest jedyna pełna lista.** `CONTRIBUTING.md` podaje **polecenia** do uruchomienia, a szablon
merge requesta — **kształt opisu**; żadne z nich nie jest krótszą wersją tej listy i oba na nią
wskazują. Zmierzone 2026-09-03: były trzy listy (18 / 14 / 8 pozycji), a szablon twierdził, że
**jest** definicją ukończenia i cytował „trzy bramki”, których ten dokument nie ma. Trzy kopie
jednej reguły to trzy odpowiedzi na jedno pytanie (`RH-011`). Kontrola 23 pilnuje, żeby kopie
wskazywały tutaj, zamiast rywalizować.

Zmiana jest skończona, gdy **wszystkie** punkty są prawdziwe:

- [ ] Build przechodzi — `bash scripts/eos-build.sh <arch>` kończy się `Done.`
- [ ] Testy przechodzą — pełny zestaw, nie wybrany podzbiór
- [ ] `shellcheck` bez błędów, `clippy` bez ostrzeżeń w kodzie własnym
- [ ] `bash scripts/ci-integrity.sh` → `integrity: PASS`
- [ ] **Kontrola z tabeli §5.11 dla każdego rodzaju zmienionego pliku** uruchomiona, wynik wklejony; brak bramki dla rodzaju = najpierw bramka
- [ ] `gitleaks`, `osv-scanner`, `hadolint` bez nowych trafień
- [ ] **Artefakt sprawdzony** — nie tylko kod wyjścia (§5.3)
- [ ] Test **negatywny** istnieje dla każdej dodanej kontroli (§5.4)
- [ ] **Mutacja wykonana** — kontrola widziana na czerwono, i to ta właściwa (§5.9, poziom 2)
- [ ] **Kontrola przeciwna** — ten sam pomiar na kodzie sprzed zmiany (§5.9, poziom 4)
- [ ] **Pokrycie przed i po** w opisie zmiany; podłoga nie spadła (§5.10)
- [ ] Poziomy testowania z §5.9 przejrzane; każdy pominięty **uzasadniony**, nie przemilczany
- [ ] Prawdziwe wyjście poleceń wklejone do opisu MR
- [ ] Dokumentacja zaktualizowana w tym samym MR (§5.8)
- [ ] **Doc-comments** — `//!`/`///` na każdym nowym elemencie publicznym (`pub fn/struct/enum/trait/mod`); ten sam punkt stoi w szablonie MR (`.gitlab/merge_request_templates/Default.md:19`), który twierdzi, że powtarza tę listę — do 2026-09-02 twierdził nieprawdę, bo tej pozycji tu nie było. `eos-ui` egzekwuje to lintem `#![warn(missing_docs)]`; pozostałe crate'y własne jeszcze nie (`API-003`)
- [ ] Przy obszarach z §5.6 — analiza ryzyka i plan wycofania
- [ ] `CHANGELOG.md` ma wpis z odniesieniem do commita
- [ ] Commit podpisany, Conventional Commits, jedna zmiana logiczna

---

## 7. Zakazy — zebrane w jednym miejscu

Pełne uzasadnienia w §5.7. Tutaj lista do szybkiego sprawdzenia:

- commit na `main` · `force-push` · sekret w repozytorium lub w logu
- niezwiązane zmiany w jednym MR · ręczna edycja pliku generowanego
- ręczna edycja repozytorium typu B · `--wipe-caches`
- generowanie klucza podpisującego przez narzędzia (to działanie człowieka)

---

## 8. Pułapki tego repozytorium

Każda zmierzona, nie wydedukowana.

| # | Pułapka | Objaw | Obejście |
|---|---|---|---|
| P-1 | ~~**`make` nie przebudowuje narzędzi hosta**~~ — **NAPRAWIONE `f667d9c12`, 2026-08-30**: `mk/fstools.mk:72` daje `$(FSTOOLS_TAG)` 29 prerekwizytów źródłowych przez `COOKBOOK_HOST_SRC` (`:70`). Wpis zostaje jako historia, bo `eos-build.sh` nadal przebudowuje je jawnie — to już pas bezpieczeństwa, nie obejście | — | — |
| P-2 | **`make all` melduje „Nothing to be done"** i składa obraz ze starych artefaktów | obraz z poprzedniego kodu, bez ostrzeżenia | usuń `build/<arch>/<cfg>/repo.tag` przed budowaniem |
| P-3 | **`cmd \| tail` w kontenerze** oddaje status `tail` | błąd przejeżdża mimo `set -e` | `set -o pipefail` **po stronie kontenera** |
| P-4 | **Przekierowanie tworzy plik przed poleceniem** | zerowy plik udający artefakt | etapuj przez `.partial`, potem `mv` |
| P-5 | **Katalog projektu na exFAT** | podman nie podmontuje; `make` z katalogu nie działa | `scripts/eos-build.sh` |
| P-6 | **`redoxfs` nie ma trybu tylko-do-odczytu** | montowanie obrazu **go modyfikuje**; wielokrotne montowanie potrafi go uszkodzić | montuj **kopię**, nigdy oryginał |
| P-7 | **Nieudane `hdiutil attach -mountpoint`** zostawia pusty katalog blokujący kolejne montowania | objawy udają uszkodzenie APFS | `hdiutil detach -force`, potem `attach` **bez** `-mountpoint` |
| P-8 | **CHANGELOG jest CRLF** | zapis z Pythona w trybie tekstowym psuje końce linii; bramka pada | zapisuj binarnie, łącz przez `\r\n` |
| P-9 | **`eos-sync-buildtree.sh` kopiuje tylko pliki śledzone** | nowy plik nie trafia do drzewa budowania | `git add` przed synchronizacją |
| P-10 | **SELinux MCS na wolumenach podmana** | `EACCES` mimo uid 0 i `CAP_DAC_OVERRIDE` | `chcon -l s0` na pliku |
| P-11 | **`grep -c` wypisuje `0` i zwraca status ≠ 0** | `\|\| echo 0` dokleja drugie zero i psuje arytmetykę | sprawdzaj status osobno |
| P-12 | **Odczyt surowych urządzeń wymaga roota** | „błąd 5" z `fsck_apfs` **nie jest** dowodem uszkodzenia | nie diagnozuj na tej podstawie |
| P-13 | **Powłoką hosta jest zsh, a on nie wypełnia `PIPESTATUS`** | `${PIPESTATUS[0]}` i `${PIPESTATUS[1]}` są **puste**, więc `EXIT=` wychodzi puste i wygląda jak sukces | w zsh użyj `${pipestatus[1]}` (od 1); w skryptach wołaj `bash`, gdzie `PIPESTATUS` działa |
| P-14 | **`eos-build.sh:33` synchronizuje repozytorium do drzewa budowania przed KAŻDĄ budową** (`eos-sync-buildtree.sh --apply`) | łatka diagnostyczna wstawiona w `/work/redox/config/...` **znika** przed kompilacją, a przebieg wygląda na wykonany — 2026-09-02 dwa przebiegi „diagnostyczne" testowały niezmienioną konfigurację i niemal doprowadziły do fałszywego wniosku „to nie ten getty" | zmiany plików **śledzonych** (konfiguracja, skrypty) testuj w repozytorium; drzewo nadaje się tylko na łatki w miejscach, których sync nie dotyka (np. `recipes/*/source`). Po budowie sprawdź, że zmiana **jest** w drzewie, zanim uwierzysz w wynik |
| P-15 | **Bash 3.2 (powłoka systemowa macOS) kończy SKRYPT kodem 0, gdy `set -u` trafi na nieustawioną nazwę wewnątrz `$(( ))`** | zmierzone 2026-09-02: `echo "$UNSET"` → status 1, ale `x=$(( 1 + UNSET ))` → status **0**, mimo wypisanego `unbound variable`. Bramka przerywa się w połowie i melduje CI sukces. Złapane w `ci-boot-smoke.sh`: wywołanie `<obraz> --arch x86_64` (forma z jego własnej linii użycia) wstawiało `--arch` do `TIMEOUT`, a stamtąd do arytmetyki | nie wpuszczaj wartości pochodzących z argumentów do `$(( ))` bez walidacji (`case "$X" in ''|*[!0-9]*) ... esac`). Uzupełnia P-13: zsh nie ma `PIPESTATUS`, bash 3.2 gubi kod wyjścia — obie psują wnioskowanie po statusie |
| P-16 | **`mktemp -d` na macOS ignoruje `TMPDIR`** — bez szablonu BSD `mktemp` pyta system o katalog tymczasowy (`_CS_DARWIN_USER_TEMP_DIR`) i **nie patrzy na zmienną środowiskową**, więc `TMPDIR=/duzy/wolumen` nie przekierowuje niczego | zmierzone 2026-09-03: `TMPDIR=/Volumes/EOS-Podman/tmp bash -c 'mktemp -d'` → `/var/folders/…/tmp.Sri6BifKTz`; to samo w podpowłoce wnuka. Skutek: `eos-esp-add-cert.sh` kopiuje obraz 1400 MiB na **dysk wewnętrzny**, a nie tam, gdzie wskazano. Przy 578 MiB wolnego 40-minutowa budowa padła na **ostatnim** kroku (`fcopyfile failed: No space left on device`), po poprawnym złożeniu obu obrazów | podawaj szablon jawnie: `mktemp -d "${TMPDIR:-/tmp}/nazwa.XXXXXX"`. I sprawdzaj miejsce **przed** kopiowaniem obrazu, nie po — §21.1 mówi „zmierz, który dysk boli”, a ten krok nie mierzył żadnego |
| P-17 | **Budowanie na cel Redoksa bez krosowego kompilatora cookbooka mierzy HOSTA i melduje to jako wynik o platformie** — `rustup toolchain link` na `prefix/<arch>/rust-install` daje poprawny `std`, więc `cargo build --target x86_64-unknown-redox` **rusza** i wygląda wiarygodnie, ale każdy crate z krokiem `cc` (tu `blake3`) woła `cc` z `PATH`, czyli kompilator hosta | zmierzone 2026-09-04: ten sam stos skanera dał **błąd** `blake3_sse2_x86-64_unix.S` przez host-owy `cc`, a po dołożeniu krosowego — **Finished in 31,51 s**. Fałszywy negatyw był o **jeden export** od opublikowania jako „blake3 nie buduje się na Redoksa". Symlink `toolchains/redox` wskazuje przy tym na prefiks **ostatnio budowanej** architektury, więc sam w sobie nie mówi, który cel mierzysz | `export PATH="$P/gcc-install/bin:$PATH"`, `CC`, `AR`, `CC_<target>`, `CARGO_TARGET_<TARGET>_LINKER` — albo po prostu `cookbook_redoxer env`, bo to jest polecenie, które wykonuje się w produkcji (§5.9 poziom 4) |
| P-18 | **zsh nie dzieli nieocytowanych rozwinięć na słowa** — `pair="a b"; set -- $pair; echo $#` daje w zsh **1**, w bashu **2**; pętla `for spec in "repo gałąź"; do set -- $spec` dostaje jeden łańcuch | zmierzone 2026-09-04: skrypt podmieniający piny przeleciał przez sześć repozytoriów z jednym argumentem zamiast dwóch; to **druga** pułapka zsh obok P-13 (`PIPESTATUS`) | `bash -c '…'`, `${=pair}` (zsh) albo cytuj i rozbijaj jawnie |
| P-19 | **W zsh `log` jest wbudowane** — `log show --predicate …` zjada argumenty i zwraca pusto, więc dziennik systemowy „nic nie dał" | zmierzone 2026-09-04: `whence -w log` → `builtin`; przez `/usr/bin/log show --last 3h --predicate 'process == "diskarbitrationd"'` widać, że dwa zniknięcia `EOS-Podman` (13:47, 14:30) zaczęły się od odmontowania exFAT `/dev/disk4s1` (eject przez `hdiejectd`), po czym `diskimages-helper` zakończył sparsebundle | zawsze `/usr/bin/log` albo `command log` |
| P-20 | **Cookbook nie odświeża `recipes/<r>/source/`, gdy zmienia się `rev`** — bump pina w recepturze zostawia stary checkout, a cook buduje stare bajty pod nowym numerem | zmierzone 2026-09-04: sześć receptur z `source/` na starych rewizjach po bumpie; `eos-build.sh` odmówił eksportu („refusing to export: the build tree does not match the pins") — to §12 typ B krok 5 jako kod | po bumpie: `rm -rf recipes/gui/<r>/source recipes/gui/<r>/target` w wolumenie (odtwarzalne przez `make r.<r>`), potem cook; strażnik w `eos-build.sh` ma zostać |
| P-21 | **`eos-build.sh` synchronizuje bieżące drzewo robocze** (`git ls-files`) do wolumenu — buduje tę gałąź, którą masz **wymeldowaną**, nie tę, o której myślisz | zmierzone 2026-09-04: obraz „dla `!119`" zbudował się z `docs/…`, bo w chwili synchronizacji (17:37) gałąź pinów nie była wymeldowana; strażnik z P-20 tego **nie** złapał, bo stare piny zgadzały się ze starymi `source/`; smoke na tym obrazie dowodził niewłaściwego artefaktu | przed `eos-build.sh`: `git branch --show-current` i `git status --porcelain` w tym samym poleceniu; przy równoległej pracy na innej gałęzi używaj `git worktree` |
| P-22 | **`make r.<receptura>` nie dotyka `repo.tag`** — cel `r.%` (`mk/repo.mk:103`) jest celem `FORCE`, który tylko gotuje; `$(REPO_TAG)` (`mk/repo.mk:3`) zależy od `prefix`, konfiguracji i fstools, **nie** od wyników receptur, a `harddrive.img` i medium instalacyjne (`mk/disk.mk:3,20`) zależą od `repo.tag`. Po ręcznym cooku `make all` uznaje obraz za aktualny | zmierzone 2026-09-04 (`!119`): `make r.<r>` ×6 ugotowało wszystko poprawnie, a `eos-build.sh` zameldował „make produced NOTHING” (`scripts/eos-build.sh:123`) i nie wyeksportował nic nowego — to był czwarty z pięciu przebiegów, zanim obraz z nowymi pinami powstał | po ręcznym cooku usuń w wolumenie trzy produkty składania: `build/<arch>/eos/{repo.tag,harddrive.img,<medium>.img}` (to samo robi cel `rebuild`, `Makefile:43`), potem `eos-build.sh <arch>`. **Poprawna kolejność po bumpie pina:** P-20 (`rm -rf recipes/<grupa>/<r>/{source,target}`) → `make r.<r>` → usuń trzy produkty → `eos-build.sh <arch>` → kontrola „ugotowane == przypięte” (`eos-check-source-revs.py`, w `eos-build.sh`) → `ci-install-smoke.sh` |
| P-23 | **`cargo llvm-cov` odrzuca `--workspace` przy podkomendzie `run`, a `report` bez `--workspace` liczy tylko pakiet bieżący** — `--workspace` jest dozwolone tylko dla `[test,nextest,nextest-archive,show-env,clean,report,no subcommand]` (statyczna kontrola argumentów, `cli.rs:1389`; `run` przyjmuje `-p`), a `report` bez `--workspace`/`-p` wybiera pakiet, do którego prowadzi manifest z cwd (`context.rs:346-352`), i wycina źródła pozostałych członków domyślnym `ignore-filename-regex`, choć ich dane leżą w tych samych `.profraw` | zmierzone 2026-09-04 (`cargo-llvm-cov 0.9.0`, `cargo 1.98.0`, `~/eos-guard-work` @ `8972181`): `cargo llvm-cov --no-report --locked --workspace run -- --selftest` → `error: --workspace is specific to […] and not supported for subcommand 'run'`, exit 1 po ~16 ms, bez tworzenia `CARGO_TARGET_DIR`; identyczny błąd zakończył job 16317716478 (`checks-heavy`, `eos-guard!6` @ `b447f3f9`, `.gitlab-ci.yml:285`) „ERROR: Job failed: exit status 1”. Po `--no-report --locked --workspace` (25 testów `eos-fsintegrity` + 1 `eos-guard`) i `--no-report --locked run --no-default-features -- --selftest` ten sam zestaw 57 `.profraw` daje: `report --summary-only` → 4 pliki, 312 linii / 175 niepokrytych / **43,91 %**; `report --summary-only --workspace` → 7 plików, 952 / 216 / **77,31 %**; `report -p eos-fsintegrity` → 640 / 41 / 93,59 %. Sekwencja CI z domyślnymi cechami (lokalne powtórzenie): 311/174 → **44,05 %** bez `--workspace`, 951/215 → **77,39 %** z nim — tyle stoi w komentarzu `.gitlab-ci.yml:294-295`, a job 16317937966 na `main` drukuje 77,39 %; różnica 1 linii `main.rs` wynika z cech budowania przebiegu selftestu | `--workspace` na przebiegu **testowym** i na `report`, nigdy na `run`; pokrycie członka widać też przez `report -p <członek>` albo `report` z cwd w katalogu członka. `main` `8972181` ma to już w `.gitlab-ci.yml:288,297` |
| P-24 | **Trzeci argument `redoxfs` (`[block in hex]`) to numer bloku 4 KiB w zapisie szesnastkowym, bez prefiksu `0x`** — `mount.rs:365` `u64::from_str_radix(opts, 16)`: dziesiętne `512` czyta się jako `0x512` = blok 1298, a `0x200` odpada już na parsowaniu argumentów (`print_err_exit`, `mount.rs:120-124`); podany blok musi zawierać ważny nagłówek z 256-blokowego pierścienia, bo `FileSystem::open` sprawdza wtedy **tylko** ten blok (`block_opt.map_or(0..65536, \|x\| x..x + 1)`), a bez argumentu skanuje bloki 0..65536 | zmierzone 2026-09-05 00:09 (22:09Z) na **kopii** `harddrive.img` (P-6; fstools `redoxfs` z `58824d70`; nagłówek RedoxFS pod bajtem 2097152 = blok `0x200` = sektor 4096, trzecia partycja GPT — indeks 2, nazwa `REDOX`): `redoxfs <kopia>.img /mnt/a 512` → `failed to open filesystem …: No such file or directory` + `not able to mount path …`, exit 1 (ENOENT z `FileSystem::open`, nie brak pliku); `… 200` → montuje (`ls /mnt/a/usr/bin`: `[`, `audiod`, `autopoint`), exit 0; `… 0x200` → `invalid block '0x200': invalid digit found in string` + linia użycia, exit 1, bez próby montowania; bez argumentu → montuje, exit 0. Wszystkie 256 bloków pierścienia `200..2FF` mają ważny nagłówek, więc `201`, `2FF` i `+200` montują tak samo, a `1FF` i `300` padają jak `512` (zmierzone w trybie demona; `512`, `200`, `0X200`, `1ff` powtórzone w `-d` z identycznymi kodami wyjścia) | podawaj numer bloku 4 KiB gołym hexem (`200`) albo pomiń trzeci argument, gdy pierścień leży w pierwszych 256 MiB; `mk/disk.mk:56,71,81,91` i `scripts/mount-redoxfs.sh:115` nie przekazują go wcale |
| P-25 | **RedoxFS zapisuje rekordy plików (128 KiB) skompresowane LZ4, gdy się opłaca, więc szukanie fragmentów binarki `dd`/`grep` w surowym `harddrive.img` daje fałszywe negatywy i fałszywe pozytywy** — `transaction.rs:1912-1940` (redoxfs 0.9.1 `58824d70`; identyczny kod w upstreamowym 0.8.0/0.9.1, bez cechy ani przełącznika) zapisuje rekord jako 2 B długości + blok `lz4_flex`, gdy `comp_len+2 <= 65536`, inaczej surowo pod blokiem wyrównanym do 4 KiB; odczyt dekompresuje (`transaction.rs:407-425`). Decyduje ściśliwość rekordu, nie offset w pliku | zmierzone 2026-09-04/05 na `eos-control` (16 891 424 B, sha256 `f9ac179b…`): 27 ze 129 rekordów leży skompresowanych (0, 6-10, 31-32, 72-73, 108, 110-113, 117-128 — nagłówek ELF, kawałki `.text`, brzegi `.rodata`, `.eh_frame`, całe `.data.rel.ro`), 102 surowo; ponowne przepuszczenie rekordów przez `lz4_flex 0.11.6` odtwarza tę decyzję i każdy `comp_len` co do bajta. Fragment 4 KiB z `skip=4`, `256`, `1024` → 0 trafień, `skip=2048` → 1, `skip=3000` → 7 (jedno własne + sześć kopii tych samych bajtów w `eos-drive/guard/notes/sheets/slides/store`); fragmenty rekordów surowych trafiają się zawsze (100/100), rekordów skompresowanych nigdy pod własnym adresem wyrównanym do 4 KiB (0/27; pierwsze fragmenty rekordów 72 i 110 trafiają się przypadkiem, nie wyrównane — 72 w bajtach `eos-notes`, 110 w ciągu literałów własnego bloku LZ4). Krótkie łańcuchy nie ratują: okna 32 B z rekordów skompresowanych 91/788 wobec 247/247 z surowych. Kopia partycji zamontowana `fstools/bin/redoxfs` oddaje plik bajt w bajt (`cmp` exit 0, ta sama sha256) | artefakt sprawdzaj na zamontowanej **kopii** (P-6): `cmp`/`sha256sum` pliku z `/mnt/<kopia>/usr/bin/<plik>` wobec binarki stage. Surowy `grep` mówi coś tylko o rekordach, które `lz4_flex` zostawia surowe (`comp_len+2 > 65536`), przy wyrównaniu 4 KiB i pełnym dopasowaniu 128 KiB — czyli po przeliczeniu, nie z pamięci |
| P-26 | **`NIE SPRAWDZONO` nie odróżnia `eos-control` od `eos-guard`, a `grep -a` po surowym obrazie nie liczy wystąpień w binarce** — łańcuch to format `scope_note` wspólnej skrzynki `eos-fsintegrity` (`crates/eos-fsintegrity/src/db.rs:170` w repo Guarda; `eos-control` ciągnie ją przez git, `Cargo.toml:34`) plus po jednym asercie w `selftest.rs` każdego produktu, więc ma go każdy konsument silnika; liczba trafień w obrazie zależy od tego, które rekordy RedoxFS zostały skompresowane (P-25) | zmierzone 2026-09-04/05: binarki stage `eos-guard` (`658d84e2…`) i `eos-control` (`f9ac179b…`) mają po 2 wystąpienia, surowy `harddrive.img` (22:21) pokazuje 2 (nie 4), a `target.img` (19:14) — 1, bo jego `/usr/bin/eos-control` (`fe20b895…`, z zamontowanej kopii) to **starsza** budowa bez tego łańcucha (jego `eos-guard`, `d2e07dc9…`, też jest starszy), a trafienie pochodzi z `eos-guard` — drugie, UI-owe wystąpienie Guarda leży tam zniekształcone przez LZ4 pod bajtem 319394574. Surowy `grep` „potwierdził” więc łańcuch w obrazie, w którym `eos-control` go nie ma. Łańcuchy specyficzne dla nowej wersji (`no REMOVED finding for a file that really went missing`, `eos-fsintegrity`) są w nowym `eos-control` 1×, a w surowym `harddrive.img` 0× | produkt rozpoznawaj po `GUARD-SELFTEST-OK` / `EOS-CONTROL-SELFTEST-OK` (po jednym w `/usr/bin/eos-guard` i `/usr/bin/eos-control`, w żadnym innym pliku obu obrazów) — to identyfikuje produkt, nie budowę (stary `eos-control` też go ma). Że **nowa** binarka trafiła do obrazu, dowodzi tylko sha256 pliku z zamontowanej kopii (P-6, P-25) |
| P-27 | **`cargo metadata --no-deps` wypisuje `packages` z członkami workspace'u przed pakietem głównym, więc `['packages'][0]` po dodaniu członka wskazuje silnik, nie produkt** — cargo 1.98.0 (także nightly 1.100.0) emituje wpisy z `members` (kolejność listy; globy posortowane ścieżką), a manifest główny dopisuje na końcu (chyba że `.` stoi w `members` — wtedy według listy); `default-members` nie zmienia kolejności, cwd też nie, a `workspace_default_members` zwraca id pakietu głównego | zmierzone 2026-09-04, powtórzone 2026-09-05, w `~/eos-guard-work` @ `89721810` (`[workspace] members = ["crates/eos-fsintegrity"]`): `['eos-fsintegrity', 'eos-guard']`, `workspace_default_members` = `path+file:///…/eos-guard-work#eos-guard@0.2.0`. `packaging/release.sh` w `eos-control`, `eos-notes`, `eos-sheets`, `eos-slides`, `eos-drive` i `eos-store` (ref `main`, 8721 B, sha256 `42d003ef…`; `meta()` w linii 132 czyta `['packages'][0]`) jest dziś poprawny tylko dlatego, że żaden z tych sześciu `Cargo.toml` nie ma `[workspace]`; kopia Guarda (8991 B, `bf104edd…`, linie 132-134) wybiera pakiet o `manifest_path == workspace_root/Cargo.toml` i różni się od tamtych tylko tym hunkiem. Zdanie z `.gitlab-ci.yml` `eos-control` (linie 53-54) „the same file, byte for byte, in every E-OS product repository” jest nieprawdziwe dla jednego z siedmiu, a CI Guarda dalej nazywa plik „the shared template” (linia 205) | w skryptach wydania wybieraj pakiet po `manifest_path == workspace_root/Cargo.toml` (jak `release.sh` Guarda), nie po `[0]`; dodając workspace do kolejnego produktu przenieś tę poprawkę razem z nim i popraw komentarze o „byte for byte” |
| P-28 | **Hook `commit-msg` lefthooka odrzuca domyślny temat scalenia, więc `git merge --no-edit` (gdy nie jest fast-forwardem) zatrzymuje się z `MERGE_HEAD`, a następny `git commit -m 'docs: x'` staje się commitem scalającym o tym temacie** — `lefthook.yml:39-45` przyjmuje tylko tematy Conventional Commits, a `Merge branch '…'` i `Merge remote-tracking branch 'origin/main' into …` odpadają (`grep` exit 1); git melduje „Not committing merge; use 'git commit' to complete the merge”, zostawia `MERGE_HEAD` i w pełni przygotowany indeks. Fast-forward nie tworzy commitu i hooka nie woła; `merge.commit`/`merge.ff`/`core.editor`/`core.hooksPath` są nieustawione | zmierzone 2026-09-04 (git 2.55.0, lefthook 2.1.12; plik hooka z 2026-09-03 13:42:57, reguła w `lefthook.yml` od `f45cf1fdb`, 2026-07-16): w meta-repo `git merge --no-edit origin/main` na czystym drzewie (rodzice scalają się czysto, `git merge-tree --write-tree` exit 0) wypisał `Nie składanie scalenia; użyj „git commit”, aby ukończyć scalanie.`, a `git add CHANGELOG.md && git commit -F -` dał dwurodzicielski `e13f1ec87` (22:04) z tematem `docs(changelog): …`. W repozytorium jednorazowym z tą samą sekcją hooka: `git merge --no-edit other` → `commit must be Conventional Commits`, exit 1, `MERGE_HEAD` obecny, `git status --short` = `A  b.txt`; `git commit -m 'docs: x'` → commit o 2 rodzicach. Drugi wpis `commit (merge)` w reflogu, `637b1aeb0` (18:51), to konflikt treści w `CHANGELOG.md` — tam hook tylko wymusił konwencjonalny temat commitu rozwiązującego | scalaj z tematem konwencjonalnym: `git merge --no-edit -m 'chore(merge): …' origin/main` (exit 0, bez `MERGE_HEAD`); `LEFTHOOK=0`/`--no-verify` omijają hook, `skip: [merge]` w sekcji `commit-msg` zwalnia tylko scalenia. Po zatrzymaniu dokończ `git commit -m 'chore(merge): …'` — bez `-m` hook odrzuci domyślny temat ponownie, a w powłoce bez tty `git merge X` i tak działa jak `--no-edit` |
| P-29 | **`cmd 2>&1 \| tail -N` w sondzie gubi treść błędu, nie tylko status — `set -o pipefail` z P-3 tego nie naprawia** — `tail -6` zostawia sześć ostatnich linii, a po błędzie kompilacji `cargo`/cook drukują jeszcze podpowiedź `To reuse those artifacts…`, `redoxer cargo: exit status: 101`, `redoxer env: exit status: 1`, `cook … - failed`, `Failed to run […]`, `make: *** … Error 1`: sam błąd `rustc` jest już poza oknem. To mechanizm znaleziska `C-2` (§5.5; `eos-build.sh` nadal ma `\| tail -2` w `:66` i `\| tail -3` w `:92`), tylko w skryptach sond | zmierzone 2026-09-04: pierwszy cook `mkisofs-rs` (`s15.sh:18`: `… r.mkisofs-rs 2>&1 \| tail -6`, `rc=${PIPESTATUS[0]}`) zostawił w `s15.log:28-33` dokładnie 6 linii i `rc=2`, bez `E0635`/`failed to compile`; drugi cook (`s15b.sh:9`: `grep -aE 'error…' \| tail -25`, 19 linii) pokazał `error[E0635]: unknown feature proc_macro_span_shrink` w linii 14 z sześcioma liniami po nim — że ten sam błąd stał poza oknem pierwszego przebiegu, jest wnioskiem (surowy strumień nie przetrwał), nie pomiarem. `rc=2` w logu pochodzi z `${PIPESTATUS[0]}`, nie z `pipefail`: na hoście (bash 3.2.57) polecenie drukujące błąd + 10 linii, exit 101, przez `tail -6` daje 6 linii bez błędu, `pipefail` zmienia tylko `$?` (0 → 101), `${PIPESTATUS[0]}` = 101 z nim i bez; to samo w kontenerze (bash 5.2.37, GNU tail 9.7) z poleceniem o statusie 2: `$?` 0 → 2, `${PIPESTATUS[0]}` = 2 w obu wariantach, błąd przeżywa dopiero od `tail -9` | w sondach nie ucinaj: `2>&1 \| tee "$LOG" \| tail -6` zachowuje pełny strumień i `${PIPESTATUS[0]}`, albo filtruj `grep -aE` po `error` zamiast `tail`; log w całości do `dowody/`. `pipefail` zostaw dla statusu (P-3), ale nie licz na niego przy diagnozie |
| P-30 | **Heredoc Pythona z `assert` przed `open(p,'w').write(s)`, po którym w NASTĘPNEJ linii stoi `git add … && git commit -m 'docs: …'`, robi commit „o zmianie”, której nie ma** — nieudany `assert` zostawia plik bajt w bajt (zapis nieosiągnięty, exit 1), ale nowa linia to separator sekwencyjny, nie `&&`: `git add && git commit` idzie dalej, a narzędzie Bash sesji (zsh 5.9) melduje status tylko ostatniego polecenia. Commit powstaje zawsze, gdy po `git add` indeks różni się od HEAD — wcześniejsza niezacommitowana zmiana tego pliku, plik nieśledzony, cokolwiek innego już w indeksie, `-a` z obcą zmianą | zmierzone 2026-09-04 (Python 3.14.7, bash 3.2.57, zsh 5.9, git 2.55.0, repo jednorazowe): `s=s.replace('DOES_NOT_EXIST','gamma = 3'); assert 'gamma' in s; open(p,'w').write(s)` → `AssertionError`, exit 1, sha256 `target.txt` bez zmiany; przy czystym drzewie `git commit` odmawia (`nothing to commit, working tree clean`, exit 1; z obcą niezaindeksowaną zmianą `no changes added to commit`), ale z wcześniejszą zmianą w pliku powstał `8ec441f` z tematem obiecującym `gamma` i 0 jego wystąpieniami, a przez narzędzie Bash sesji `9f930b8` bez zgłoszonego błędu. Prawdziwy łańcuch `python3 - <<EOF && git add … && git commit …` zatrzymuje się (exit 1, bez commitu), `set -e` też — ale nie gdy krok Pythona stoi w potoku (`2>&1 \| tee py.log`) bez `set -o pipefail` (commit `c48a162` powstał). `PYTHONOPTIMIZE=1`/`python3 -O` wycina `assert` (exit 0, plik przepisany tymi samymi bajtami), a `assert` wewnątrz `with open(p,'w')` obcina plik do 0 B | sprawdzaj wynik podmiany, nie status: po kroku `git diff --stat -- <plik>` i `grep -c '<nowy tekst>' <plik>` w tym samym poleceniu, dopiero potem `git add <plik>` (nie `-A`/`-a`) i `git commit`; jeśli łańcuch, to `&&` w linii heredoca albo `set -e -o pipefail`, nigdy w kolejnej linii |
| P-31 | **`install-smoke-drive.py` naciskał Enter „na ślepo” po stałych 12 s, a menu trybu wideo bootloadera czeka na klawisz bez limitu czasu** — `EOS_SMOKE_SLOW` skalował okna kroków, ale nie ten `time.sleep(12)`; klawisz wysłany przez monitor QEMU, zanim menu istnieje, ginie, a gość stoi na menu w ciszy do końca budżetu z żywym QEMU — dokładnie sygnatura przebiegu z 20:03 2026-09-04 (92 min w etapie 2, FAIL na budżecie), gdy równolegle kompilował runner `local-gates` | zmierzone 2026-09-05 na kopii zainstalowanego dysku z linią QEMU etapu 2 (`dowody/smoke-menu-fix-2026-09-05/`): stary sterownik bezczynnie → `login:` w 19 s; stary + 64 procesy `yes` → menu widoczne, `usr/lib/boot/kernel` nigdy, FAIL po budżecie 150 s; nowy + 64 `yes` → PASS w 57 s; nowy bezczynnie → 10 s; nowy z błędnym gniazdem monitora → trzy ponowienia i FAIL (harness dalej umie paść). Ścieżka produkcyjna `ci-install-smoke.sh … 5400 --arch x86_64`: bezczynnie PASS 83 s, pod 64 `yes` PASS 6 min 22 s | Enter dopiero po markerze menu na serialu (`Arrow keys and enter select mode`, okno `w(60)`), potwierdzenie, że rozruch poszedł dalej (`usr/lib/boot/kernel`, okno `w(15)`), inaczej ponowienie do 3 razy; ślepe 12 s zostaje tylko jako zapasowa ścieżka dla bootloadera bez tekstu menu. Tak samo robił już `ci-boot-smoke.sh:116-140`. Wniosek ogólny: FAIL harnessu pod obciążeniem sprawdź na kopii dysku z hogami, zanim uznasz go za wadę obrazu |
| P-32 | **Weryfikacja binarki w obrazie: montaż kopii partycji REDOX z kontenera `redox-base` pada, gdy offset liczy `fdisk`, a blok podaje się dziesiętnie** — `fdisk` w obrazie kontenera nie ma (a skrypt uruchomiony `bash /tmp/x.sh` bez `-l` nie ma nawet `/usr/sbin` w PATH), więc offset z `fdisk -l` wychodzi pusty i `redoxfs` dostaje blok 0 (`failed to open filesystem … No such file or directory`, potem `not able to mount path`); trzeci argument `redoxfs` to pierwszy blok partycji **szesnastkowo** (`200` = LBA 4096/8) — dziesiętne `512` pada tak samo. Cztery nieudane próby z rzędu 2026-09-05. Sama binarka **istnieje**: `build/fstools/bin/redoxfs` i `build/build/fstools-target/release/redoxfs` są `cmp`-identyczne (pierwsza wersja tego wiersza, `!134`, twierdziła po `ls … \| head -5`, że jej nie ma — listing obcięty po `redox_installer*`; sceptyk handoffu obalił to tego samego dnia, poprawka `!135`) | `cmp`/`sha256sum` na `/mnt/eos/usr/bin/<app>` melduje „No such file" — dowód „binarka w obrazie = `stage/`" nie powstaje, choć `cook` i `eos-build.sh` są zielone | `podman run --rm --cap-add SYS_ADMIN --device /dev/fuse -v eos-work:/work … bash -l skrypt`; kopia `build/x86_64/eos/harddrive.img` → `/work/mount-copy.img`; offset z GPT (Python `struct`: nagłówek pod LBA 1, wpisy pod LBA 2; partycja REDOX zaczyna się od LBA 4096), `build/fstools/bin/redoxfs /work/mount-copy.img /mnt/eos 200` (4096/8 = 512 = `0x200`) montuje w ~1 s; potem `cmp` ze `stage/usr/bin/<app>`, `strings -c`, `fusermount -u`, kopię usuń. Zmierzone przy `e-os!133`: `/usr/bin/eos-guard` `6353dcdc…` identyczny ze `stage/` |
| P-33 | **Dowód on-image okna GUI: QMP `input-send-event` **z identyfikatorem urządzenia** ubija QEMU 11.0.2 pod `-display none`; bez identyfikatora działa** — `{"execute":"input-send-event","arguments":{"device":"kbd0",…}}` kończy się `Unexpected error in object_property_find_err() … Property 'qemu-fixed-text-console.device' not found` (Abort trap 6) i maszyna znika razem z gościem, natomiast ta sama komenda **bez** pola `device` odpowiada `{"return": {}}` dla `rel`, `btn` i `key` (pierwsza wersja tego wiersza, `!134`, zabraniała `input-send-event` w całości — za szeroko; sonda bezdyskowa z 2026-09-05 to obaliła) | harness kończy się bez PNG; przyczyna tylko w `qemu.log`, serial urywa się bez słowa | klawiatura: QMP `send-key` (jeden klawisz na znak, `ret`, `tab`) — greeter Orbitala tak przyjmuje login, także gdy w maszynie jest `usb-tablet`; `screendump` z `"format":"png"` na `-vga std`. **Mysz jest zawodna:** względna mysz PS/2 (`query-mice` → `QEMU PS/2 Mouse`, `ps2d` żywy) **nigdy** nie ruszyła kursora Orbitala w czterech przebiegach, a `-device usb-tablet` (bezwzględny) trafił kursorem 1 raz na 3 przy identycznej linii poleceń — więc okno aplikacji otwieraj z powłoki roota na serialu (`eos-guard &` → okno nad greeterem, a po zalogowaniu nad pulpitem), a klikanie w ikonę traktuj jako opcję, nie jako ścieżkę pomiaru. **Nigdy nie wpisuj `dmesg`** (ani niczego, co czyta `/scheme/sys/log`) do powłoki roota na serialu tego gościa: nie wraca, `^C` nie ratuje, zostaje tylko QMP `quit`. Stderr sesji Orbitala i notki zadań iona lądują na serialu **po** prompcie, więc parser musi się resynchronizować. Komplet: `dowody/pr004-onimage-2026-09-05/{onimage.sh,onimage-drive.py,screenshot.sh,screenshot-drive.py,serial-selftest.sh,png-check.py}` (zmierzone 2026-09-05 na klonach zainstalowanego dysku; okno Guarda z trzema liniami zaufania w `new-disk-display/04-run.png`) |
| P-34 | **Gołe `cargo` w skrypcie receptury przepisuje `Cargo.lock` meta-repo, a nie locka receptury** — skrypt `[build]` startuje z katalogiem roboczym `${COOKBOOK_BUILD}` (`src/cook/cook_build.rs:421` `command.current_dir(&cookbook_build)`), który przy szablonie `custom` jest **pusty**; `cargo` nie znajduje tam `Cargo.toml`, więc idzie w górę drzewa i trafia na `/work/redox/Cargo.toml` — workspace cookbooka | polecenie melduje sukces na zupełnie innym pakiecie, kompilacja bierze starą wersję z `source/Cargo.lock`, a w drzewie budowania cicho zmienia się `Cargo.lock` meta-repo (`eos-sync-buildtree.sh --apply` przywróci go dopiero przy następnej budowie) | zmierzone 2026-09-05 na `recipes/wip/tools/mkisofs-rs` (§15 wiersz 33): `cargo update -p proc-macro2` w skrypcie wypisało `Updating proc-macro2 v1.0.103 -> v1.0.107` (wersje z `/work/redox/Cargo.lock`, w repo `1.0.103`), po czym `cookbook_cargo` skompilował `proc-macro2 v1.0.46` z `recipes/wip/tools/mkisofs-rs/source/Cargo.lock` i padł na `error[E0635]`; `find …/target -name Cargo.lock` nie znalazł żadnego locka w katalogu budowania. Obejście: adresuj manifest jawnie (`cargo update --manifest-path "${COOKBOOK_SOURCE}/Cargo.toml" -p <pakiet>`) albo dostarcz poprawiony `Cargo.lock` łatką receptury; po każdej takiej próbie sprawdź `grep -A1 'name = "<pakiet>"' /work/redox/Cargo.lock` i przywróć plik z repo (`podman run --rm -i -v eos-work:/work … 'cat > /work/redox/Cargo.lock' < Cargo.lock` — bind-mount z exFAT nie działa, P-5) |
| P-35 | **Prompt iona na serialu jest kolorowany i poprzedzony sekwencją tytułu, więc `root:` nie występuje w bajtach dosłownie** — sterownik dopasowujący prompt do **surowego** bufora czeka do końca okna nad gościem, który stoi bezczynnie przy prompcie: bajty to `\x1b]0;root: /home/root\x07\x1b[1;38;5;85mroot\x1b[39m:\x1b[38;5;75m~\x1b[39m# \x1b[0m` (tytuł OSC zawsze przed promptem; między `root` a `:` siedzi zmiana koloru, a po `# ` reset SGR) | przebieg wygląda na zawieszony na jednym poleceniu (`[window 1260 s]`), choć transfer się skończył i serwer HTTP odnotował `200`; dwa przebiegi po ~20 min do kosza (`row30` run 4 i 6, 2026-09-05, **nie dołączone do dowodów** — logi skasowane przy sprzątaniu klonów) | **lekarstwem jest samo zdjęcie sekwencji, nie zmiana wzorca**: `ANSI = re.compile(r"\x1b\][^\x07]*\x07\|\x1b\[[0-9;?]*[a-zA-Z]")`, potem `PROMPT_END.search(ANSI.sub("", buf[marker:]))` — sceptyk zmierzył, że **stary** wzorzec `(?:root:[^\n]*# \|:~# )[ \t]*$` na buforze po zdjęciu ANSI też zwraca `True` na wszystkich promptach w `run10`/`run11`; tolerancja na końcowe sekwencje, którą przy okazji dopisałem, jest nadmiarowa. Na surowych bajtach: stary wzorzec `False`, po zdjęciu `True`; poprawiony sterownik przeszedł ten sam scenariusz w 5 min (`dowody/s15-row30-2026-09-05/serial-selftest-driver.py`, `runs/run{8,10,11,12}-serial.log`) |
| P-36 | **W gościu `/tmp` to świeży system plików w RAM przy każdym rozruchu, a domem roota jest `/home/root`, nie `/root`** | zmierzone 2026-09-05 na tym samym dysku zaraz po przebiegu, który zostawił w `/tmp` 1 MiB danych (`dowody/s15-row30-2026-09-05/runs/p36-evidence-serial.log`): `ls -la /tmp` → tylko `.` i `..`; `echo $HOME` → `/home/root`; `curl -o /root/probe-p36.bin …` → `Warning: Failed to open the file /root/probe-p36.bin: No such file or directory` i `curl: (23) client returned ERROR on write of 16384 bytes`, a `ls -la /root/probe-p36.bin` → `No such file or directory` — **transfer HTTP przy tym działa**: to samo pobranie do `/tmp` kończy się plikiem 1 048 576 B | wszystko, co sonda potrzebuje, dostarczaj i uruchamiaj **w jednym rozruchu**; jeśli coś ma przeżyć restart, pisz do `/home/root` (istnieje, `drwx------ root root`, z `.config` i `.local`) |
| P-37 | **Budowa przerwana w pół (odpadnięcie wolumenu, `kill`) zostawia w `recipes/<grp>/<r>/target/` obcięty plik, a następna budowa pada z komunikatem o TOML-u, nie o przerwaniu** | zmierzone 2026-09-06: po odpadnięciu `/Volumes/Project itp` (§21.7) w trakcie `eos-build.sh x86_64` kolejny przebieg stanął na `missing field 'packages'` z `file: Some("recipes/core/base/target/x86_64-unknown-redox/auto_deps.toml")` i `make: *** [mk/repo.mk:7: build/x86_64/eos/repo.tag] Error 1`; sam plik był pusty. `P-20` każe czyścić `source` i `target` po **podbiciu pina** — to jest ten sam katalog, ale z innego powodu i bez zmiany pina | po każdym przerwanym `make` usuń `recipes/<grp>/<r>/target` (oraz `build/<arch>/eos/*.partial` i `repo.tag`) **zanim** zaczniesz szukać błędu kompilacji: komunikat wskazuje na receptury, a przyczyną jest przerwanie |
| P-38 | **Drzewo wniesione do kontenera przez `tar`/`podman cp` przychodzi ze STARYM mtime, więc cargo uznaje je za zbudowane i uruchamia stary plik binarny — czerwień lub zieleń, która niczego nie mierzy** | zmierzone 2026-09-07: poprawione `partitionlib` wniesione tarem do `/work/pl-x` zaraz po przebiegu drzewa *bez* poprawki dało `FAILED` w tym samym teście, który na hoście był zielony; źródła, obraz testowy i skrzynia `gpt` były md5-identyczne po obu stronach — jedyną różnicą był mtime plików, starszy niż obiekty z poprzedniego przebiegu, więc `cargo test` nie przebudował nic. Tydzień wcześniej to samo w drugą stronę zrobiłoby fałszywą zieleń. 2026-09-10 recenzent zmierzył wariant tej pułapki na drzewie współdzielonym z innymi agentami: `Finished in 0.34s` mimo `touch` i wynik z cudzego pliku | po każdym `tar xf`/`podman cp` do drzewa, w którym już budowano: `find <crate> -type f -exec touch {} +`, a na początku transkryptu `md5sum` każdego wejścia — ten wiersz md5 jest częścią dowodu, nie ozdobą. Agentom mierzącym równolegle daj **prywatną kopię** (`cp -r /work/pl-x /work/rev-<nazwa>`), nigdy wspólne drzewo |
| P-39 | **Budowa z niezacommitowanego podbicia pinu nazywa w logu i w indeksie repo commit-rodzica** — `eos-build.sh` synchronizuje drzewo robocze (P-21), ale nagłówek logu podaje `git rev-parse HEAD`, a `serial` indeksu (`EOS_REPO_SERIAL`) to `git rev-list --count HEAD` | zmierzone 2026-09-11: budowa pinów `eos-base` `e2a61358` / `eos-installer` `26dc944a` ruszyła o 03:33 na drzewie `4a1cf483c` + cztery zmienione pliki, commit `b02bf16cd` powstał dopiero o 04:10. Wejścia budowy okazały się bajt w bajt równe commitowi, ale log mówi „@ 4a1cf483c", a `repo/x86_64-unknown-redox/repo.toml` niesie `serial = 10692` — licznik rodzica (`b02bf16cd` = 10693, scalenie = 10694). Smoke i akceptacja w gościu dotyczyły tych samych obrazów, więc stanu, którego żaden commit nie nazywa | commit podbicia pinu (na gałęzi) **przed** `eos-build.sh`; po budowie sprawdź, że nagłówek logu i `serial` w `repo/<arch>/repo.toml` równają się `git rev-parse --short HEAD` / `git rev-list --count HEAD` |
| P-40 | **Nocna ciężka budowa ze schedule'u pracuje w tym samym kontenerze i wolumenie `eos-work` co sesja** — schedule „nightly heavy build (aarch64 image + boot-smoke)" (`0 3 * * *` Europe/Warsaw) uruchamia `build-image` na runnerze `eos-heavy` (ten Mac, executor shell), który robi `podman exec "$EOS_CONTAINER"` (`eosbuild`) `… make CI=1 ARCH=aarch64 … all` w `/work/redox` | zmierzone 2026-09-11: `build-image` (pipeline 2839329553, job 16436617442) trwało 03:12–03:38 CEST, `make` od 03:12:06. W wolumenie powstały wtedy `build/aarch64/eos/{harddrive,installer}.img`, `repo.tag`, `repo/aarch64-unknown-redox/*.pkgar` i `repo.toml` bez `serial`, a `build/fstools.tag` odświeżył się o 03:12 — 15 min po tym, jak sesja usunęła `recipes/core/{base,installer}/source` pod podbicie pinu (P-20); zadanie jeszcze trwało, gdy sesja gotowała (03:30) i budowała (03:33–03:36). W transkrypcie sesji nie ma po tym śladu: wyglądało to jak niewyjaśnione mtime, dopóki `glab api …/pipelines?updated_after=` nie wskazało zadania | przed pracą w wolumenie między ~02:50 a ~03:45 (Europe/Warsaw) sprawdź `glab api projects/E-ForgeDev%2Fe-os/pipeline_schedules` i trwające zadania runnera `eos-heavy`; po nocnej budowie zweryfikuj rewizje źródeł na nowo (`eos-check-source-revs.py`, robi to `eos-build.sh`) i nie traktuj mtime w `build/`/`repo/` jako śladu własnej pracy. Od 2026-12-28 na runnerze z Linuksem nocna budowa ma osobny wolumen z kluczami testowymi (`docs/operations/ci.md`, „Signing keys on the runner"); ten wpis dotyczy hosta, na którym `eosbuild` montuje `eos-work` |

---

## 9. Skrypt weryfikacyjny

Jedno polecenie uruchamiające cały §5.2 **istnieje** — ta sekcja przez tygodnie twierdziła, że nie
(nazywała je `eos-verify.sh` i „PENDING"), podczas gdy `scripts/verify.sh` miał 16 etapów i chodził
przed każdym commitem (§13.1). Poprawione 2026-09-03; to samo zdanie stoi w ROADMAP §11.3.

```bash
bash scripts/verify.sh              # 20 etapów (2026-09-04; było 16); --fast pomija wolne skany i mówi o tym w podsumowaniu
```

Haki lokalne są w `lefthook.yml`. **Zmierzone 2026-09-03 rano: na tym hoście nie były
zainstalowane** (`.git/hooks` zawierał tylko pliki `*.sample`, `core.hooksPath` pusty), więc
opisywany w README i `docs/security/index.md` „zamknięty na czerwono" skan sekretów przed commitem
**nie chodził** na tej maszynie, a `scripts/hooks/pre-push` też nie. **Naprawione tego samego dnia**
(`RH-006`): `lefthook install` + linia `hygiene`, której żąda nagłówek `.pre-commit-config.yaml`,
więc dziesięć hooków z tego pliku wreszcie gdziekolwiek chodzi. Sprawdzaj artefakt, nie kod wyjścia:

```bash
brew install lefthook pre-commit && lefthook install && ls .git/hooks | grep -v sample
bash scripts/verify.sh --fast   # etap `hooks` — pada, gdy w TEJ kopii roboczej haka nie ma
```

**Dowód, że hak naprawdę odmawia**, a nie tylko istnieje: podstawiony token kształtu
`glpat-<20 znaków>` daje `leaks found: 1`, `git commit` kończy się **kodem 1**, czubek gałęzi się
nie zmienia. Uwaga na pułapkę pomiaru — pierwsza próba użyła **przykładowego klucza AWS
z dokumentacji**, który reguły `gitleaks` mają na liście dozwolonych: wynik brzmiał
`no leaks found`, commit przeszedł i wyglądało to **dokładnie jak zepsuty hak**. Mutacja, która
chybia, jest nie do odróżnienia od bramki, która nie działa (§5.9 poziom 2).

`.pre-commit-config.yaml` **nie jest** drugim menedżerem haków — jego własny nagłówek każe wywoływać
go *z* lefthooka, i od 2026-09-03 ta linia w `lefthook.yml` stoi.

Ma to znaczenie praktyczne, ale **nie tak jednoznaczne, jak tu wcześniej stało**. Limit minut
współdzielonych GitLaba wyczerpuje się **z przerwami**, a nie na stałe od 2026-08-28: był
wyczerpany od 2026-08-28 do rana 2026-09-01, potem tego dnia przeszło **kilkadziesiąt** w pełni
zielonych przebiegów, a późnym popołudniem wyczerpał się ponownie. Warstwa **własnego** runnera
minut nie zużywa i chodzi niezależnie — `build-image` przeszedł 2026-09-01 o 19:14 UTC.
Bramki lokalne **nie są** więc jedyną działającą kontrolą; są jedyną, o której z góry wiadomo,
że się wykona. Szczegóły:
[`docs/audit/03-security-audit-2026-08-30.md`](docs/audit/03-security-audit-2026-08-30.md) §2.

---

## 10. Dokumentacja i jej utrzymanie

`README.md`, `CHANGELOG.md`, `ROADMAP.md`, `ARCHITECTURE.md` — aktualizowane **w tym samym MR**
co zmiana, którą opisują (§5.8). Nagłówek każdego dokumentu w `docs/` niesie tytuł, status,
datę przeglądu i właściciela.

Marker `<!-- SYNC: ... -->` w `README.md` deklaruje, do którego wpisu CHANGELOG-a README jest
zsynchronizowane. **Bramka sprawdza jego obecność, nie wartość** — utrzymanie zgodności jest
obowiązkiem człowieka, dopóki kontrola nie zostanie zaostrzona (ROADMAP, `S-4` sąsiedztwo).

---

## 11. Ekosystem — typy repozytoriów

**37 repozytoriów** w `repos.toml`. GitLab jest źródłem prawdy, GitHub lustrem tylko do odczytu
(`ADR-0001`). **Pomylenie typu repozytorium jest najkosztowniejszym błędem, jaki tu można popełnić.**

Listy poniżej są **sprawdzane maszynowo** wobec `repos.toml` przez `scripts/eos-check-repo-types.py`
(kontrola 7 w `ci-integrity.sh`). Rozjazd między tym plikiem a manifestem wywala bramkę — i o to chodzi.

### Typ A — komponenty własne E-OS

`E-OS` · `eos-control` · `eos-setup` · `eos-guard` · `eos-notes` · `eos-sysmon` · `eos-ui` · `eos-sheets` · `eos-slides` · `eos-drive` · `eos-store` · `eos-website` · `eos-support`

### Typ B — vendorowane lustra upstreamu *(READ-ONLY)*

`eos-extrautils` · `eos-ion` · `eos-liborbital` · `eos-netdb` · `eos-netutils` · `eos-orbclient` · `eos-orbterm` · `eos-redox-fatfs` · `eos-redoxer`

### Typ C — forki z łatkami E-OS

`eos-base` · `eos-bootloader` · `eos-coreutils` · `eos-installer` · `eos-kernel` · `eos-orbdata` · `eos-orbital` · `eos-orbutils` · `eos-pkgar` · `eos-pkgutils` · `eos-redoxfs` · `eos-relibc` · `eos-userutils` · `eos-users`

### Typ D — repozytoria artefaktowe

`eos-pkg-aarch64` · `eos-pkg-x86_64`

---

## 12. Praca z lustrami i forkami

**Typ B — nigdy nie edytuj ręcznie.** Synchronizacja wyłącznie przez `scripts/sync-forks.sh`,
który **jest w tym repozytorium**. Każda ręczna zmiana to dywergencja, którą trzeba ponosić przy
**każdej** kolejnej synchronizacji — a nikt jej nie zobaczy, dopóki nie zaboli.

Lustro wolno mieć własne: `README*`, `LICENSE*`, `COPYING*`, `.gitlab-ci.yml`, `.github/*`,
`.gitignore`. Lista jest wymuszona w `scripts/eos-mirror-drift.sh:29`.
**Cokolwiek poza nią czyni z repozytorium typ C** — nie dlatego, że tak brzmi definicja, tylko
dlatego, że kodu nikt nie audytuje ani nie testuje w repo opisanym jako lustro.

> Ma to bezpośrednią konsekwencję dla dokumentacji: dołożenie do lustra `CHANGELOG.md`,
> `CLAUDE.md` czy `.editorconfig` **przekwalifikuje je na typ C** i wywali `eos-mirror-drift.sh`.
> Jeśli dokumentacja ma tam trafić, najpierw rozszerz listę w skrypcie — osobną zmianą,
> z uzasadnieniem.

**Typ C — utrzymuj rebaseowalność.** Łatki małe, tematyczne, każda z uzasadnieniem w treści
commita i ze statusem wobec upstreamu (*zgłoszona / przyjęta / lokalna na stałe*). Łatka bez
uzasadnienia jest długiem, którego nikt nie umie spłacić. Sprawdza to `scripts/eos-rebase-check.sh`.

**Typ B — vendorowane lustro**
1. Zmiana pochodzi **wyłącznie** z `sync-forks.sh`, nigdy z ręki.
2. Różnica wobec upstreamu jest **zerowa** albo świadomie udokumentowana z powodem.
3. Pin podbity w `repos.toml` **i** w przepisie; `pins --strict` zielone.
4. Obraz przebudowany, `boot-smoke` PASS — synchronizacja lustra potrafi zmienić ABI.
5. **Sprawdzone, że to, co zbudowane, to to, co przypięte** (`eos-source-rules.sh`, §9).

**Typ C — fork z łatkami**
1. Wszystko z typu A, plus:
2. Każda łatka ma uzasadnienie i status wobec upstreamu.
3. `git rebase` na aktualny upstream **przechodzi bez konfliktów** albo konflikt jest
   rozwiązany i opisany.
4. Push na **oba** hosty przed podbiciem pina, każdy zweryfikowany `git ls-remote` (§20.5).

**Typ D — repozytorium pakietów**
1. Zmiana wyłącznie przez `publish-repo-pages.sh` / `publish-repo.sh`.
2. `repo.toml` **podpisany** — publikacja bez podpisu jest odmawiana, chyba że świadomie
   `EOS_ALLOW_UNSIGNED=1` (`U-120`), czego **nie robimy** dla niczego publicznego.
3. Żadnych luster (§11, typ D).
4. Klient potrafi zweryfikować manifest — a to **sprawdza się w artefakcie**, nie w forku
   (`U-164`).

**Lustra GitHub repozytoriów produktowych (typ A) — krok ręczny do czasu `RH-019`.** Nikt ich nie pcha automatycznie (push mirroring wymaga PAT-a — zadanie operatora), więc po każdym merge'u na GitLabie lustro zostaje w tyle, a `pins --strict` — który porównuje z **oboma** hostami — melduje `MIRROR-BEHIND`, albo gorzej: gdy stare lustro równa się pinowi, `OK(tip)` na kłamstwie (zmierzone 2026-09-04, sześć repozytoriów). Wyrównanie, w każdym klonie `~/eos-<repo>-work`:

```bash
git fetch origin main && git push https://github.com/E-ForgeDev/<repo>.git refs/remotes/origin/main:refs/heads/main
```

Kopie `eos-base`, `eos-relibc` i `eos-userutils` są od 2026-12-28 pod `E-ForgeDev`, z gałęzią `eos-july`, a kopie `eos-orbital`, `eos-orbutils`, `eos-orbdata`, `eos-redoxfs` i `eos-coreutils` od 2026-12-29 i `eos-installer` od 2027-01-01, z gałęzią `master`, tak jak `eos-kernel` (gałąź `eos-july`) i `eos-pkgutils` (gałąź `eos`); adres każdej kopii podaje pole `github` w `repos.toml`.

Wyłącznie fast-forward, nigdy `-f`; potwierdzenie to `git ls-remote` obu hostów z tym samym `main`.

## 13. CI/CD jako egzekutor, nie jako sugestia

**Stan faktyczny (17 zadań, 5 etapów):** `secret-scan` (gitleaks, pełna historia) ·
`integrity` (24 kontroli niezmienników plus sonda przyrządów jako kontrola 0) · `pin-check` (`pins --strict`) · `docs-currency` ·
`renovate` · `rust-checks` (fmt, clippy `-D warnings`, `cargo test` na **obu** manifestach,
`cargo-deny check advisories`) · `shell-lint` (shellcheck: błędy blokują, ostrzeżenia
doradcze) · `pages` · `docs-pdf` · `semantic-release` · `build-image` ·
`build-image-x86_64` · `coverage` · `sbom` · `rustdoc` · oraz dwa zadania **scheduled**,
które wymagają sieci i klonują upstreamy: `mirror-drift` (blokujące) i `rebase-check`
(doradcze). Zaplanuj je w *Settings → CI/CD → Schedules*; dziennie w zupełności wystarczy.

**Zasada:** bramka na `|| true` jest **ozdobą**, nie bramką (`U-140`). Jeśli sprawdzenie
nie może zapalić się na czerwono, nie istnieje.

**Druga strona tej samej zasady (`U-177`): czerwone musi mówić, CO jest złamane — drzewo
czy przyrząd.** Kontrola, która nie mogła się wykonać, i kontrola, która wykryła usterkę,
wymagają przeciwnych reakcji, więc nie wolno im wypisywać tego samego komunikatu. Gorszy
wariant tej samej wady to zielone: `git grep` bez gita wypisuje pusto, a pusto czyta się
jak „czysto". Stąd w `ci-integrity.sh` osobne `FAIL (instrument):` i sonda narzędzi przed
pierwszą kontrolą — §20.6 zastosowane do samej bramki.

**Docelowo pipeline ma padać przy:**

| Warunek | Stan dziś |
|---|---|
| wykryty sekret (gitleaks) | ✅ **działa**, hook + CI na pełnej historii |
| CVE w zależnościach (`cargo-deny check advisories`) | ✅ **działa** na obu manifestach (`U-159`) |
| błędy shellcheck w `scripts/` | ✅ **działa** (ostrzeżenia jeszcze doradcze) |
| niezgodność pinów | ✅ **działa** (`pins --strict`) |
| składnia bash 4 na hoście z bash 3.2 | ✅ **działa** (kontrola 5) |
| **spadek pokrycia testami** | ✅ **działa** (`U-168`) — `coverage` gatuje `tools/eos-repo-sign` progiem 38% (zmierzona baza 38,84%); vendorowany manifest raportowany, nie gatowany |
| **typ repo niezgodny z tym, co fork faktycznie niesie** | ✅ **działa** (`U-169`) — `mirror-drift` porównuje `type` z `repos.toml` z pomiarem na forku i **pada**; offline'owy odpowiednik to kontrola 7 (`CLAUDE.md` §11 vs `repos.toml`) |
| **przepis z forkiem E-OS pobierany jako binarka upstreamu** | ✅ **działa** (`U-168`, kontrola 6) — `cookbook.lock` jest śledzony, a bramka pada z nazwą przepisu |
| **ciche znormalizowanie końców linii** | ✅ **działa** (`U-173`, kontrola 8) — `.gitattributes` powstrzymuje gita, kontrola 8 edytor: pada przed pushem, nazywając plik, któremu zniknął CRLF |
| **pusta tablica rozwijana pod `set -u`** | ✅ **działa** (kontrola 13) — skrypt PARSUJE się w bashu 3.2 i pada dopiero w czasie wykonania, na jednej gałęzi, więc kontrola 5 (wzorce składniowe) tego **nie widziała**. Zmierzone: `ci-install-smoke.sh` padł na `VIDEO_ARGS[@]: unbound variable`, a `ci-integrity` w tym samym drzewie wypisał `ok` i kod 0. Bramka wskazuje plik, linię i zmienną |
| **bramka, która nie mogła się wykonać** | ✅ **działa** (`U-177`) — brak `git`/`grep`/`awk` albo katalog spoza drzewa roboczego przerywa `ci-integrity.sh` **przed** pierwszą kontrolą; brak `python3` lub pliku pomocniczego pada jako `FAIL (instrument):` w kontroli 6 i 7, nigdy jako złamany niezmiennik |
| **konflikt rebase łatek** | ⚠️ **doradcze** (`U-169`) — `rebase-check` wykrywa konflikt przez `git merge-tree`, ale nie blokuje: ruch upstreamu to nie nasza usterka, chodzi o to, by dowiedzieć się **teraz**, a nie przy następnej synchronizacji |
| **`cargo-audit`** | ⚠️ świadomie pominięty w CI jako nadmiarowy wobec `cargo-deny`; lokalnie w `local-scan.sh` |

Braki są wypisane w **TODO** na końcu tego dokumentu. Nie udawaj, że istnieją.

### 13.1 `scripts/verify.sh` — jedno polecenie przed **każdym** commitem

```sh
bash scripts/verify.sh            # pełny łańcuch
bash scripts/verify.sh --fast     # bez wolnych skanów — NIE jest pełną weryfikacją
bash scripts/verify.sh --help
```

Skrypt przechodzi cały łańcuch — format → lint → typecheck → build → test → bramki projektu →
skany bezpieczeństwa — i **kończy się kodem niezerowym przy dowolnej porażce**. **Wywołuje** te
same polecenia co pipeline'y (`ci-integrity.sh`, `cargo fmt/clippy/check/build/test`,
`shellcheck`, `actionlint`, `hadolint`, `cargo-llvm-cov`, `gitleaks`, `cargo-deny`,
`osv-scanner`, `semgrep`), a nie opisuje ich reguł po raz drugi — druga kopia reguły to kopia, która się
rozjeżdża (§6, `U-164`).

**Dlaczego wymagane, a nie zalecane.** Trzy pomiary, nie trzy opinie: bramki GitLaba padają
w ~0 s na `ci_quota_exceeded` od 2026-08-28 (C-7); GitHub Actions dla tego repozytorium **w
ogóle się nie uruchamia** — 2026-08-30 minimalny workflow `on: push` na świeżej gałęzi nie
wyprodukował **żadnego** przebiegu, ani zakolejkowanego, ani czerwonego (pomiar zostaje
powtarzalny **nie jest** — `.github/workflows/_canary.yml` nie ma ani na `main`, ani na żadnym
z obu zdalnych; został tylko jako nieaktualna referencja śledząca w jednym klonie. Albo wrócić
z pobieralnym kanarkiem, albo nie obiecywać powtarzalności); a C-6 mówi, że każdy commit w historii szedł
prosto na `main`, więc nawet działający pipeline sprawdzałby kod **po** publikacji i
zlustrzaniu. Przebieg na własnej maszynie jest dziś jedyną bramką, o której wiadomo, że się
wykona.

| Zachowanie | Dlaczego tak |
|---|---|
| brak narzędzia = `SKIPPED` **i kod niezerowy** | `gitleaks \|\| true` przepuścił podłożony klucz, drukując zielone (`U-140`); skaner nieobecny daje ten sam wynik co skaner wyłączony. Świadome odstępstwo: `--allow-missing` — wtedy podsumowanie wypisuje, czego **nie** zmierzono |
| `exit 1` ≠ `exit 2` | 1 = bramka **znalazła wadę**, naprawiasz drzewo. 2 = bramka **nie mogła się wykonać**, naprawiasz przybornik. Ten sam podział co `FAIL (instrument):` w `ci-integrity.sh` (`U-177`) |
| `--fast` pomija coverage, `cargo-deny`, `osv-scanner`, `semgrep` | …i mówi o tym w podsumowaniu: zielone z `--fast` **nie jest** pełną weryfikacją |
| każdy etap wykonuje się także po porażce wcześniejszego | jeden przebieg ma dać cały obraz, a nie pierwszą skargę |

**Czego `verify.sh` NIE dowodzi** — i nie udaje, że dowodzi: `pin-check` (**nie klonuje** —
robi po jednym `git ls-remote` na przypięty fork, 26 z nich, czyli 26 rund do github.com;
poprawione w przeglądzie 2026-08-30, wcześniej ten akapit i nagłówek `verify.sh` mówiły
„klonuje", czego `scripts/eos-repos.sh:104` nie robi), `docs-currency` (potrzebuje bazy diffa
MR), `mirror-drift` / `rebase-check` (zadania scheduled, te **klonują** każdy fork i jego
upstream), `build-image` + `ci-boot-smoke.sh` (podman i 37 GB cache'u, runner `eos-heavy`)
oraz `dependency-review` z `security.yml` — to zadanie **blokuje**, ale porównuje graf
zależności między bazą a głową pull requesta przez API GitHuba, a na laptopie nie ma pary
baza/głowa. Te uruchamiasz osobno — §20.5 i tabela wyżej.

**Zmierzone 2026-08-31 na tym drzewie** (macOS, `/bin/bash` 3.2), **16 etapów** *(2026-09-04: 20 etapów — `grep -c '^run_stage ' scripts/verify.sh`)*:

| przebieg | wynik | kod |
|---|---|---|
| pełny, **przed** doinstalowaniem narzędzi | 13 PASS · 0 FAIL · 2 `SKIPPED (could not run)` | **2** |
| pełny, **po** `cargo install cargo-llvm-cov cargo-deny` | **15 PASS · 0 FAIL · 0 SKIPPED** | **0** |
| pełny, po dołożeniu etapu `release-pack` (`R-611b`) | **16 PASS · 0 FAIL · 0 SKIPPED** | **0** |

Ta para wierszy jest tu celowo — pokazuje **kierunek**, nie samą liczbę (§5.10 reguła 2).
Dwa `SKIPPED (could not run)` w pierwszym przebiegu to `coverage` i `cargo-deny`; obu
narzędzi po prostu nie było na hoście, i dlatego skrypt kończył się kodem **2**
(nie 1 — bramka nie znalazła wady, tylko nie mogła się wykonać).

**Poprawka wobec zapisu z 2026-08-30 (§18 pkt 6).** Poprzednia wersja tej tabeli mówiła
o **trzech** pominiętych etapach, w tym `tar-pins` „bramki nie ma". Bramka **jest** —
`scripts/eos-check-tar-pins.py` powstał 2026-08-30 wieczorem, a ten akapit i tekst pomocy
`verify.sh` nie zostały wtedy zaktualizowane. To ten sam koszt odkładania, o którym mówi
§5.8, popełniony w dokumencie, który tego zakazuje.

Bramka `tar-pins` przeszła **kontrolę mutacyjną** (§5.9 poziom 2), i to dwustopniową, bo
pierwsze podejście było fałszywe: usunięcie `blake3` z `recipes/libs/atk` dało wyłącznie
`advisory` i **exit 0** — `atk` nie leży w domknięciu obrazu, więc mutacja nie dotknęła
ścieżki blokującej. Dopiero usunięcie `blake3` z `recipes/terminal/bash` (jedna z **15**
receptur w domknięciu, które pinują tarball) dało **exit 1** z nazwą receptury; po
przywróceniu — exit 0 i czyste drzewo. Mutacja, która trafia obok, wygląda dokładnie jak
bramka, która nie działa; różnicę widać tylko wtedy, gdy się ją sprawdzi.

Kontrola negatywna (§5.4), dwie, obie zmierzone, nie założone: po podmianie etapu
`hadolint` na plik z błędnie sformułowaną instrukcją przebieg daje `hadolint FAIL` i
`exit 1`; po przywróceniu wcześniejszej usterki etapu `osv-scanner` (`-L` wskazujące
`Cargo.toml` zamiast `Cargo.lock`) — `osv-scanner FAIL` i `exit 1`. Skrypt potrafi zapalić
się na czerwono, nie tylko na zielono.

**Poprawka z przeglądu 2026-08-30, zostawiona widoczna (§18 pkt 6).** Etap `osv-scanner`
podawał do `-L` **manifest** `Cargo.toml`, a nie plik blokady. `osv-scanner` nie traktuje
tego jako węższego skanu, tylko kończy się kodem 127 z `could not determine extractor
suitable to this file` — więc vendorowany graf (163 pakiety, ten z zależnościami `git`)
**nie był w ogóle sprawdzany**, a bramka meldowała to jako wadę drzewa. Po poprawce:
163 + 57 pakietów, `osv-scanner.toml` wczytany, `0 issues`. Dołożony został też etap
`hadolint`, bo `lint.yml` `containerfiles` **blokuje** na `podman/*containerfile`, a
`verify.sh` twierdził wcześniej, że żadne zadanie w tym drzewie hadolinta nie uruchamia.

Łańcuch jest dziś **kompletny na tym hoście** — ale zieleń 16/16 kupiona jest tym, że ktoś
doinstalował dwa narzędzia. Na czystej maszynie ten sam commit da 14 PASS · 2 SKIPPED i kod 2, i to jest
zachowanie **poprawne**: brak skanera daje ten sam wynik co skaner wyłączony, więc skrypt
odmawia nazwania tego zielonym. Nie zamykaj tego przez `--allow-missing`.

**Była tu znana flaga w vendorowanym manifeście — **naprawiona `758be384e`, 2026-09-01**.
`cook::cook_build::tests::file_system_loop_no_infinite_loop` padał, bo czytał globalną
konfigurację inicjowaną przez **inny** test w tym samym binarium. Nie był to wyścig o CPU, jak
tu wcześniej stało, tylko **deterministyczna zależność od zestawu celów**: przechodził pod
`cargo test` i padał pod `cargo test --tests`, którego używa `llvm-cov`. Jest teraz jedna
wspólna konfiguracja testowa, inicjowana przez tego, kto pierwszy jej potrzebuje. Zmierzone po
poprawce: **0 porażek na 20** przebiegów bezczynnych i **0 na 6** przy obciążonym procesorze.
Wpis zostaje jako historia; jeśli ta nazwa testu znów się zaczerwieni, to **jest** regresja.
`verify.sh` tego **nie
obchodzi** przez `--test-threads=1`: lokalna zieleń kupiona rozjazdem z CI to nadal czerwony
pipeline, a flaga w bramce jest wadą do naprawienia, nie do schowania w bramce.

### 13.2 Scalanie MR-a: najpierw zielona bramka, dopiero potem obniżenie ustawienia

`only_allow_merge_if_pipeline_succeeds` jest w projekcie **włączone** i **nie da się go dziś
spełnić**: z dziesięciu zadań pipeline'u dziewięć pada natychmiast na `ci_quota_exceeded` — kwota
współdzielonych runnerów jest wyczerpana i żadne z nich nawet nie rusza. Wykonuje się **jedno**:
`local-gates`, na własnym runnerze (macOS/arm64). Dlatego procedura scalania obniża ustawienie,
scala i przywraca je.

**To właśnie ta procedura jest treścią zarzutu w `R-F12`** — nie samo ustawienie. Zmierzone tam:
trzy kolejne MR-y scalone **1,3 do 2,5 s po utworzeniu rekordu pipeline'u**, czyli zanim
cokolwiek mogło się wykonać. Bramka była wtedy ozdobą w rozumieniu §13.

**Reguła:** obniż ustawienie **dopiero wtedy, gdy `local-gates` zgłosi `success`.** To jedyne
zadanie, które w ogóle bada kod, więc jest jedyną rzeczą, na którą warto czekać; czekanie na
cały pipeline nic nie da, bo pozostałe dziewięć zadań pada na kwotę niezależnie od treści zmiany.

```bash
P=projects/E-ForgeDev%2Fe-os
PID=$(glab api "$P/merge_requests/<iid>" | python3 -c 'import sys,json;print(json.load(sys.stdin)["head_pipeline"]["id"])')
glab api "$P/pipelines/$PID/jobs" | python3 -c 'import sys,json;print(next(j["status"] for j in json.load(sys.stdin) if j["name"]=="local-gates"))'
# dopiero przy `success`:
glab api -X PUT "$P" -f only_allow_merge_if_pipeline_succeeds=false
glab api -X PUT "$P/merge_requests/<iid>/merge" -f sha=<pełny SHA> -f should_remove_source_branch=true
glab api -X PUT "$P" -f only_allow_merge_if_pipeline_succeeds=true
glab api "$P" | python3 -c 'import sys,json;print(json.load(sys.stdin)["only_allow_merge_if_pipeline_succeeds"])'   # odczytaj z powrotem
```

Ostatnia linia nie jest ozdobna: przywrócenie ustawienia sprawdza się **odczytem**, nie kodem
wyjścia `PUT`-a (§5, „weryfikuj artefakt, nie kod wyjścia").

**Zmierzone 2026-09-07** na `!205`, `!206` i `!207`: pipeline utworzony, `local-gates` zielone po
2 min 10 s do 2 min 11 s, scalenie **21 do 28 s po zielonej bramce** i 151 do 160 s po utworzeniu
pipeline'u. To nie czyni bramki skuteczną — dziewięć zadań nadal nie startuje, a to jest sprawa
kwoty i należy do operatora (`R-F12` 🔑) — ale przenosi scalanie z „przed jakimkolwiek
sprawdzeniem" na „po jedynym, które istnieje".

## 14. Bezpieczeństwo — kierunek i etapy

**Model docelowy:** bezpieczeństwo oparte na **zdolnościach** (capability-based), z
mikrojądrem jako TCB. Schematy i przestrzenie nazw Redoksa są mechanizmem — root **nie
jest** wszechwładny, bo dostęp zależy od zdolności, nie od UID-a (co zmierzono w `U-161`:
`sudo` i root padają identycznie).

**Etapami, świadomie, bez udawania że już są:**

1. **Kompartmentalizacja w duchu Qubes OS** — pakiet `contain` jako odpowiednik AppVM;
   `Namespace::fork()` jest nieuprzywilejowany i potrafi wyłącznie **zawężać**. Dziś
   wyłączony; włączenie i polityka per aplikacja to `R-1010`/krok 10 planu.
2. **Niemutowalny root w duchu Talos Linux** — obraz podpisany, aktualizacja A/B z
   wycofaniem (`R-706`, `R-707`, `R-710`).
3. **Enklawy (Gramine/SGX)** — dopiero po (1) i (2); dziś **poza zakresem**, wpisane jako
   kierunek, nie jako plan.

**Klucze podpisujące pakiety:** docelowo **HSM lub Vault**. Dziś klucz **tajny** leży poza
repozytorium w rękach operatora (`keys/README.md`), a w drzewie jest tylko część publiczna.
Klucz hybrydowy (ed25519 + ML-DSA-65) opisany w `docs/security/index.md`.
**Generowanie klucza jest działaniem człowieka (§5.7).**

**`unsafe`:** każdy blok z `SAFETY:` (§4), a docelowo `#![deny(unsafe_code)]`
w komponentach krytycznych własnych E-OS. Każdy pozostawiony `unsafe` ma nieść
uzasadnienie **oraz plan usunięcia**.

## 15. Dokumentacja — struktura docelowa

**Jest dziś:** mdBook (`book.toml`, `docs/SUMMARY.md`), 109 śledzonych plików w `docs/`
(78 markdownów), w tym
`docs/architecture/overview.md`, `docs/security/threat-model.md`, `docs/reference/hardware-matrix.md`,
`docs/design-*.md`, `docs/adr`-podobne uzasadnienia rozsiane po CHANGELOG-u.
`mdbook-mermaid` jest wpięty w `pages` i `docs-pdf`.

**Cele i ich stan** (`U-168` domknęło część z nich — kolumna *Stan* jest
aktualizowana przy każdej zmianie, nagłówek nie zastępuje tabeli):

| Cel | Stan |
|---|---|
| `docs/architecture/` z diagramami **Mermaid** | ✅ **jest** (`U-168`): topologia repozytoriów i ścieżka budowania, wpisane do `SUMMARY.md` |
| `docs/THREAT_MODEL.md` | ⚠️ **świadomie zostaje** `docs/security/threat-model.md` — 19 odsyłaczy w 11 plikach, w tym historyczny wpis CHANGELOG-a; zmiana nazwy dla samej wielkości liter zerwałaby je albo wymusiła przepisanie zapisu historycznego (§18 pkt 6) |
| `docs/adr/` — decyzje architektoniczne (ADR) | ✅ **jest** (`U-168`): szablon + ADR-0001…0004 wyciągnięte z realnych decyzji; CHANGELOG pozostaje dowodem |
| `docs/hardware/` — macierz kompatybilności | ⚠️ jest `docs/reference/hardware-matrix.md` + `HARDWARE.md` |
| CHANGELOG generowany z Conventional Commits | ⚠️ `semantic-release` jest w CI, ale wpisy `U-NNN` pisane są ręcznie i **niosą dowody** — automat ich nie zastąpi |
| Dokumentacja HTML ze zrzutami z QEMU | ⚠️ mdBook + `assets/screenshots/`; **MkDocs nie jest używany** |
| `rustdoc` dla API | ✅ **jest** (`U-168`): zadanie `rustdoc` publikuje dokumentację `tools/eos-repo-sign` jako artefakt |

## 16. Testowanie

**Jest dziś:** `cargo test` na obu manifestach (15 testów vendorowanego cookbooka + 9
w `eos-repo-sign`), `ci-boot-smoke.sh` (dowód bootu w QEMU **x86_64 i aarch64** — obie PASS,
exit 0, zmierzone 2026-09-01; #15 zamknięte),
`repro-intx-lines.sh` (10-konfiguracyjny strażnik regresji z kolumną czasu),
`ci-install-smoke.sh` (dwuetapowy dowód instalacji), `--selftest` w aplikacjach GUI.

**Docelowo — nic z poniższych nie jest jeszcze wpięte:**

- **`cargo nextest`** zamiast `cargo test` (równoległość, czytelny raport) — ❌ brak.
- **Testy integracyjne w QEMU dla x86_64 *i* aarch64** — ✅ **obie działają**
  (`boot-smoke: PASS — reached userspace login`, exit 0, zmierzone 2026-09-01).
  aarch64 był zepsuty przez część sierpnia — LTO scalało ramki stosu ponad stos DXE
  firmware'u (#15, `known-issues.md`). `build-image-x86_64` jest `manual`.

  Do 2026-09-01 stało tu: *„aarch64 działa; x86_64 nigdy nie był bootowany na tym
  hoście”*. Pierwsza połowa **była prawdziwa i przestała być**; druga **nigdy nie była
  prawdziwa**. Dowody, że aarch64 bootował: `R-401b/c/d` RESOLVED 2026-06-08
  (`docs/reference/known-issues.md`), `hardware-matrix.md` „boots to `eos login:`”
  zweryfikowane 2026-06-18, `build-troubleshooting.md` boot-smoke PASS 2026-07-24,
  oraz zrzut ekranu greetera `docs/img/eos-aarch64-live-iso-greeter.png` (800×600,
  wniesiony `c3a55959c`, 2026-08-14). Dowody, że x86_64 bootował: `U-169` w
  CHANGELOG-u, `ci-boot-smoke.sh:11` (pomiar 2026-08-21) i pomiar dzisiejszy.

  **Zapisane, bo sam się na to nabrałem:** najpierw przeszukałem wyłącznie
  `~/eos-artifacts/` — same awarie — i napisałem „brak zapisu udanego bootu aarch64”.
  To był wniosek z **jednego** katalogu ogłoszony jako wniosek ze wszystkich źródeł.
  Dowody leżały w `docs/`. Zanim napiszesz „nie ma dowodu”, wymień miejsca, w których
  szukałeś.
- **`cargo-fuzz`** dla parserów wejścia niezaufanego (matcher katalogu sterowników,
  `repo.toml`, deskryptory HID) — ❌ brak.
- **`miri`** dla kodu `unsafe` — ❌ brak.
- **Pokrycie (`cargo-llvm-cov`)** — ✅ **jest** (`U-168`). Zmierzone przy `U-168`: `tools/eos-repo-sign` **38,84%**, vendorowany cookbook **2,92%**. **Ponownie 2026-09-01: 41,06% i 6,26%** — oba wzrosły, próg 38% ma dziś ~3 punkty zapasu. Stare liczby zostają, bo to one uzasadniają wybór progu. Bramka obejmuje wyłącznie kod własny; próg 38% ma łapać **regresję**, a nie certyfikować 38% jako dobry wynik. Sprawdzone, że potrafi paść (przy progu 60% kończy się błędem).

## 17. Wydania — odtwarzalność i łańcuch dostaw

**Jest dziś:** `scripts/make-release.sh` (sumy SHA256 + podpis **minisign**, odmawia
publikacji niepodpisanej bez `EOS_ALLOW_UNSIGNED=1`), katalog `sbom/`, tag adnotowany
i podpisany (`v0.2.0`), pipeline `semantic-release`.

**Docelowo:**

- **Build odtwarzalny** — ten sam wejściowy commit daje bit w bit ten sam obraz.
  ⚠️ Dziś **nie jest zweryfikowany**, a `.config`/`cookbook.lock` poza gitem wprost temu
  przeczą (§9, `R-F20`).
- **SBOM (`cargo-cyclonedx`)** — ✅ **wpięty** (`U-168`): zadanie `sbom` generuje CycloneDX
  1.3 dla obu manifestów jako artefakt (zweryfikowane: 47 komponentów dla
  `eos-repo-sign`). SBOM-y obrazów w `sbom/` nadal powstają ręcznie.
- **Podpis artefaktów (`cosign`)** — ❌ brak; dziś minisign.
- **Podpisany obraz ISO** — ❌ brak; obraz to `harddrive.img`, ISO nie jest publikowane.

## 18. Praca z AI w tym repozytorium

1. **Zanim cokolwiek zmienisz — ustal typ repozytorium (§11)** i zastosuj reguły tego typu.
2. **Niejasne? Pytaj, nie zgaduj.** Dotyczy zwłaszcza granicy B/C: repo wyglądające na
   czyste lustro potrafi nieść kod E-OS (`U-164`).
3. **Mierz, nie wnioskuj** (§5.3). Trzy razy w jednej sesji opublikowano błędny wniosek
   wyprowadzony z tego, gdzie urwał się log.
4. **Sprawdź instrument, zanim uwierzysz w wynik negatywny** (§20.6).
5. **Nie twierdź, że działa, jeśli nie uruchomiłeś testów.** Cytuj wynik.
6. **Poprawiaj własne opublikowane wnioski jawnie** (§5.3 — dowodem jest pomiar, nie zdanie, które napisałeś wcześniej).
7. **Nigdy nie dotykaj tokenów i kluczy** (§5.7, §7). Zadania wymagające poświadczeń
   oddajesz człowiekowi.
8. **Łatka diagnostyczna żyje wyłącznie w drzewie build kontenera**, nigdy w forku, i jest
   cofana przed commitem — a obraz po cofnięciu przebudowany i sprawdzony `boot-smoke`.


## 19. TODO — czego naprawdę brakuje

Ta lista jest tym, do czego odsyłają §13 i §16. Zasada: pozycja stąd znika dopiero, gdy
**da się wskazać dowód**, że rzecz działa — nie gdy została zaplanowana.

### Otwarte usterki (blokują `R-601`)

| ID | Rzecz | Stan |
|---|---|---|
| `R-F19` | `unmount_path` → `rmdir /scheme/<nazwa>` trafiało **do demona redoxfs**, nie do menedżera schematów, i odbijało się od korzenia (`EPERM`). | ✅ **naprawione** (`U-170`, `eos-redoxfs` `58824d7` + `eos-installer` `02be2b5`); **nie** potwierdzone end-to-end — ścieżka staje wcześniej na `R-F21` |
| `R-F21` | `package_files()` czytało bazę pakietów ze starej ścieżki `/pkg`. | ✅ **naprawione** (`U-171`) — czyta przez `PackageState::from_sysroot`; przepisane, bo klucz też się przeniósł do `packages.toml` |
| `R-F22` | `copy_file()` przewracało instalację na pierwszym pliku, który konfiguracja już zapisała (`/etc/issue`, 1 z 65 wpisów `[[files]]`). | ✅ **naprawione** (`U-171`) — istniejący cel pomijany; konfiguracja wygrywa |
| `R-601` | partycja → instalacja → reboot → login | ✅ **UDOWODNIONE** (`U-176`), potwierdzone ponownie **z poprawką `R-F18`** (`U-181`) |
| `R-F23` | Pod `hvf` gość ginie na `synchronous_exception_at_el0` przy obciążeniu — dwa razy, w dwóch różnych procesach, także przy `-smp 1`. | 🚧 P1 — harness zostaje na TCG; `EOS_SMOKE_ACCEL=hvf` odtwarza |
| `R-F24` | `try_fast_install()` czytał środowisko **procesu**, a zmienne live są w środowisku **jądra** (`/scheme/sys/env`). | ✅ **naprawione** (`U-176`) — 6,8 h → ~6 min |
| `R-F18` | Sterownik potwierdzał przerwanie **przed** sprawdzeniem, czy jego urządzenie coś zgłosiło — czyli odmaskowywał dzieloną linię za cudze przerwanie. | ✅ **naprawione** (`U-180`) — `virq 37` 16 829 830 → 8; 160 s → 16 s |

### Narzędzia, których w repo nie ma

| Narzędzie | Decyzja |
|---|---|
| `cosign` | ❌ Zadanie da się napisać, ale **klucz podpisujący generuje człowiek** (§5.7, §7) — narzędzie, które loguje, nie może go dotknąć. Do wykonania przez operatora, nie przez automat. |
| `nextest` | ⏳ Do podmiany za `cargo test`; korzyść to równoległość i czytelniejszy raport, nie nowa zdolność. Niski priorytet. |
| `miri` | ⛔ **Świadomie pominięty** — E-OS-owy kod Rust ma **zero** bloków `unsafe` (pilnuje tego kontrola 4), a `miri` bada właśnie UB w `unsafe`. Uruchamianie go na vendorowanym drzewie oznaczałoby utrzymywanie dywergencji (ADR-0003). |
| `cargo-fuzz` | ⛔ **Świadomie pominięty tutaj** — parsery warte fuzzowania (`pkgar`, RedoxFS, `redox_installer`) mieszkają w **forkach**, nie w tym repo. Miejsce dla nich to CI forka. |
| `cargo-audit` | ⛔ Nadmiarowy wobec `cargo-deny check advisories`; lokalnie w `local-scan.sh`. |

### Wymaga człowieka, nie automatu

- **`eos-setup-mirrors.sh --apply`** — potrzebuje PAT GitHuba. Nigdy nie podawaj tokenu
  narzędziu; to zadanie operatora (§5).
- **Klucz podpisujący** — generowanie jest **celowo** niezautomatyzowane.

### Nadal niezweryfikowane

- **Odtwarzalność builda** — ten sam commit → ten sam obraz bit w bit. `.config` i
  `cookbook.lock` są już **śledzone** (`U-168`, `U-169`), więc główna przeszkoda zniknęła,
  ale samego porównania **nikt jeszcze nie wykonał**. Dopóki nie wykona — to nie jest fakt.
- **SBOM obrazu** — `sbom` pokrywa manifesty Rusta; SBOM-y obrazów w `sbom/` nadal
  powstają ręcznie.
- **Podpisane ISO** — obraz to `harddrive.img`; ISO nie jest publikowane.

**Forki nie mają automatycznego lustra.** Push wymaga **dwóch** poleceń — na GitLab i na GitHub.
Repozytorium główne ma działające lustro; forki nie.

## 20. Higiena drzew — rób to na bieżąco, nie „potem"

Ten rozdział powstał z pomiarów, nie z przeczucia. Każda reguła ma pod sobą konkretną
usterkę, która realnie kosztowała czas.

### 20.1 To repozytorium **nie jest** tym, z czego buduje `make`

`make` buduje z `/work/redox` w wolumenie `eos-work` — **osobnego klonu** lustra GitHub.
Nic ich automatycznie nie synchronizuje. Objaw rozjazdu jest **cichy**: `U-185` pokazał
przypięcie klucza, które poprawnie trafiło do `config/aarch64/eos.toml` *tutaj*, podczas gdy
build użył kopii *tam* — i obraz wyszedł bez klucza, **bez jednego błędu po drodze**.

> **Przed każdym budowaniem, którego wynik ma coś dowodzić:**
> ```
> scripts/eos-sync-buildtree.sh          # pokaż różnice
> scripts/eos-sync-buildtree.sh --apply  # wyrównaj
> scripts/eos-build.sh [arch]           # albo: zsynchronizuj I zbuduj w wolumenie
> ```
> Bez tego zdanie „obraz zawiera X" jest twierdzeniem o **nieznanym** drzewie.

### 20.2 Katalogi `<fork>-<gałąź>/` są nieaktualnymi migawkami, nie źródłem prawdy

Obok tego repozytorium leżało ~80 katalogów w rodzaju `eos-base-eos-july/`,
`eos-kernel-master/`, zduplikowanych dodatkowo w `E-OS Github/`. **To nie są repozytoria
gita** — to rozpakowane archiwa. Nie da się z nich pchać, nie widać w nich historii i
**starzeją się w ciszy**: w `U-186` żaden z nich nie zawierał poprawek `R-F18` ani `R-F24`,
choć obie były wypchnięte, a `eos-base-eos-july` odpowiadał rewizji `816546df^` — **jeden
commit przed** przypięciem.

Zostały **przeniesione do `../_archiwum-migawek/`, którego dziś nie ma** — sprawdzone 2026-09-01:
katalog projektu zawiera `E-OS/` i cztery ukryte pliki, `find` i `mdfind` nie znajdują archiwum,
Kosz jest pusty. Zdanie o przeniesieniu zamiast usunięcia przestało obowiązywać, i nie wiadomo
od kiedy. Pierwotnie trafiły tam razem z
`PRZECZYTAJ-MNIE.md` wyjaśniającym, czym są. Katalog projektu zawiera teraz **wyłącznie
`E-OS/` i to archiwum**. Jeśli kiedyś znów pojawią się takie katalogi obok repozytorium —
przenieś je tam od razu, zamiast czytać.

> **Czytając kod forka, czytaj fork** — świeży klon albo `recipes/*/source` w drzewie
> budowania po `--apply`. Migawka nadaje się do szybkiego zerknięcia i **do niczego więcej**.
> Diagnoza postawiona na migawce po wypchnięciu poprawki będzie fałszywa.

### 20.3 `recipes/*/source` nie jest czystym klonem upstreamu

Cookbook nakłada tam łatki receptury. `git checkout -- .` w takim drzewie **usuwa je** i
build pada w miejscu bez związku z przyczyną — w `U-185` na `unresolved imports
nix::unistd::Group, User` w `nushell`. Żeby odzyskać czysty stan, **usuń `source/` i
`target/`** i pozwól cookbookowi pobrać oraz załatać od nowa.

### 20.4 Łatka diagnostyczna żyje wyłącznie w drzewie budowania

Nigdy w forku, nigdy w commicie. Cofnij ją, **zanim** przypniesz nową rewizję — inaczej
`git checkout <rev>` w drzewie receptury odmówi nadpisania i build stanie (`U-185`).
Po cofnięciu przebuduj i przepuść boot-smoke, żeby wiedzieć, co naprawdę mierzysz.

### 20.5 Po wypchnięciu zmiany w forku — domknij pętlę od razu

W jednym ciągu, nie „przy okazji":

1. `git push` do **obydwu** zdalnych (`origin` **i** `gitlab` — forki nie mają lustra, §20.5),
2. zaktualizuj `pinned_rev` w `repos.toml` **oraz** `rev` w `recipes/*/recipe.toml`,
3. `scripts/eos-repos.sh pins` — musi dać `drift=0`,
4. `scripts/eos-sync-buildtree.sh --apply`,
5. przebuduj i uruchom bramkę, która tę zmianę pokrywa.

Pominięcie kroku 4 to dokładnie usterka z §20.1: pomiar dotyczy wtedy starego kodu.

### 20.6 Sprawdź przyrząd, zanim uwierzysz w wynik

`U-186`: audyt szukający „pracy, której nigdzie nie wypchnięto" porównywał pliki przez
`git hash-object`. Dla pliku **spoza** repozytorium git nie stosuje filtrów z
`.gitattributes`, więc plik z CRLF dostaje inny skrót niż jego znormalizowany odpowiednik w
historii — i **każdy plik z CRLF wychodził jako „nieobecny"**. Poprawny wywołanie to
`git hash-object --path <ścieżka-względna> <plik>`. Po korekcie: **0 z 3657** zamiast 6.

> Zanim zgłosisz brak czegoś, **udowodnij, że przyrząd znajduje to, co istnieje** (§20.6).
> Wynik negatywny z niesprawdzonego narzędzia to nie wynik.

### 20.7 `pgrep` bez `-f` nie widzi długich nazw procesów

macOS obcina `comm` do 15 znaków, więc `pgrep qemu-system-aarch64` **nigdy** nie trafia.
W `U-181` każdy odczyt „qemu: 0" był fałszywy, a ja na tej podstawie uznałem żywe przebiegi
za martwe i uruchamiałem kolejne, spowalniając te działające. Używaj `pgrep -f` albo `ps`.

## 21. Sprzątanie — kasuje się **plik**, nigdy **katalog**

### 21.1 Najpierw zmierz, **który** dysk boli — prawie nigdy ten, na który patrzysz

Zmierzone 2026-08-29, przed sprzątaniem: dysk **zewnętrzny** (drzewo projektu) miał
**1,2 TiB wolnego**, a **wewnętrzny** — 23 GiB przy 89 % zajętości. Sprzątanie w katalogu
projektu zwalniało więc miejsce tam, gdzie go nie brakowało.

> **Zanim skasujesz cokolwiek „dla miejsca": wypisz `df -h` OBU dysków i powiedz, który
> sprzątasz.** Bez tego zdania sprzątanie jest ryzykiem bez zysku.

**Układ nośników jest myląco rozproszony i warto go znać, zanim ktoś zaproponuje „przeniesienie
buildów na zewnętrzny" — bo one już tam są** (zmierzone `U-214`, ustawione 2026-08-15):

| gdzie | co | nośnik |
|---|---|---|
| `/Volumes/Project itp` (exFAT, 1,8 TiB) | drzewo projektu, repo; `~/eos-artifacts` **nie**; **nie kładź tu `target/`** — 1 MiB klastry: sonda z 2,8 GiB treści zajęła 19 GiB (`R-D15`) | zewnętrzny |
| `/Volumes/EOS-Podman` (**APFS**, 300 GiB, sparsebundle na powyższym) | **dysk maszyny podmana** `eos-build-arm64.raw` (80 GB), a w nim wolumeny `eos-work` i `eos-root` | zewnętrzny |
| `~/.local/share/containers` | **dowiązanie** → `/Volumes/EOS-Podman/containers` — ten sam i-węzeł, nie kopia | — |
| `/System/Volumes/Data` (228 GiB) | system, `~/Library`; **`~/eos-artifacts` już nie** — od 2026-09-04 to symlink na `/Volumes/EOS-Podman/artifacts` (36 GiB przeniesione, gdy dysk był pełny w 100 %) | wewnętrzny |

Dwa wnioski, oba kosztowałyby czas, gdyby ich nie zapisać. Po pierwsze: **budowanie nie zajmuje
dysku wewnętrznego** — jedyne, co tam zostaje po pracy, to `~/eos-artifacts`. Po drugie:
sparsebundle jest **APFS-em na exFAT-cie**, więc maszyna dostaje porządny system plików mimo
nośnika — ale zależy od tego, żeby wolumen zewnętrzny był zamontowany i **czytelny**. Gdy
2026-08-29 macOS cofnął uprawnienie do wolumenów wymiennych, podman działał dalej wyłącznie
dlatego, że `diskimages-helper` trzymał już otwarte deskryptory; wymuszony `diskutil unmount`
wyrwałby wtedy nośnik spod działającej maszyny razem z 37 GB cache'u.

**`du` na exFAT myli się o rząd wielkości.** Jednostka alokacji to 1 MiB (`diskutil info` →
*Allocation Block Size*), więc każdy plik zajmuje minimum 1 MiB. Zmierzone: `recipes/` to
**6,6 GB według `du` i 1,9 MB realnej treści** w 3376 plikach — 99,97 % to puste miejsce
w klastrach, nie śmieci. Migawka forka Ion: **1,35 MiB treści w 906 MiB**. Cytuj **obie**
liczby — `du -sh` i sumę rzeczywistą — albo nie cytuj żadnej (§5.3).

### 21.2 Zasada nadrzędna — i dlaczego sama nie wystarcza

> **Kasuj wyłącznie to, co potrafisz odtworzyć jednym poleceniem — i zapisz to polecenie
> obok, we wpisie CHANGELOG-a, ZANIM skasujesz.**

Warunek **konieczny, nie wystarczający**. Dwa kontrprzykłady zmierzone w tym drzewie:

1. **Odtwarzalny ≠ te same bajty.** `release/*.tar.gz` odtwarza `publish-repo.sh` jednym
   poleceniem — ale skrypt **podpisuje manifest na nowo**, więc suma kontrolna wyjdzie inna.
   Pytanie brzmi nie „czy umiem to zbudować", tylko **„czy umiem odtworzyć TE bajty".**
2. **Odtwarzalny katalog potrafi zawierać nieodtwarzalny plik.** Drzewo w wolumenie `eos-work`
   jest w całości odtwarzalne — **poza `build/id_ed25519.toml`**, kluczem, którym podpisano
   78 opublikowanych pakietów, istniejącym w jednej kopii. `rm -rf build/` kasuje ten klucz;
   `rm build/jakiś-plik` — nie.

**Stąd forma reguły: kasujesz plik, nigdy katalog.** Wyjątek jest jeden i wprost usankcjonowany
w §20.3: `recipes/*/source` i `recipes/*/target`, bo cookbook odtwarza je od zera. Wszędzie
indziej **wylistuj pliki, przeczytaj listę, skasuj listę.**

Trzeci warunek, niezależny od odtwarzalności: **czy coś tego jeszcze nie czyta.**
`build/container.tag` ma **0 bajtów** i wygląda na pusty log — a `mk/podman.mk` czyni go
stemplem `make`. „Pliki zerowej długości" nie są bezpieczną kategorią; są kategorią, która
*wygląda* bezpiecznie. Tak samo `repo.tag` (`U-212`).

### 21.2b Gdy kontener nie czyta pliku, którego jest właścicielem — SELinux MCS

Objaw jest sprzeczny sam ze sobą i dlatego myli: `ls -n` pokazuje właściciela `0 0` i tryb `600`,
proces ma `CAP_DAC_OVERRIDE`, a odczyt zwraca `EACCES`. **Świeży plik `600` w tym samym katalogu
czyta się bez problemu** — i to jest krok, który rozstrzyga.

Przyczyna: maszyna podmana to Fedora CoreOS z SELinuksem w trybie `Enforcing`, a każdy kontener
dostaje **losową parę kategorii MCS**. Pliki dziedziczą kategorie kontenera, który je utworzył,
więc kontener z innymi kategoriami jest odcięty. Zmierzone (`U-218`) na kluczu podpisującym pakiety:

```
container_file_t:s0            id_ed25519.pub.toml   <- czytelny
container_file_t:s0:c22,c82    id_ed25519.toml       <- EACCES z każdego innego kontenera
```

Skutek był **cichy i kosztowny**: `cook` kończył się `Package archive error: Permission denied
… "Reading secret"`, więc **żaden pakiet x86_64 nie powstawał**, a `make` i tak składał obraz
z tego, co zastał. Rozpoznanie:

```bash
podman machine ssh eos-build 'sudo ls -Z <ścieżka-w-wolumenie>'
```

Naprawa to wyrównanie etykiety do katalogu (`s0`, jak reszta wolumenu) — **po sprawdzeniu, że
plik ma kopię zapasową**:

```bash
podman machine ssh eos-build 'sudo chcon -l s0 <ścieżka>'
```

Nie „naprawiaj" tego przez `--security-opt label=disable` — to wyłącza izolację dla całego
kontenera zamiast poprawić jeden plik.

### 21.3 Czego **nigdy** nie kasujesz

- **Klucze i wszystko bez kopii zapasowej.** `build/id_ed25519.toml`, `build/sb-signing/`,
  `build/boot-signing/`. Jeśli nie potrafisz wskazać drugiej kopii — to nie jest śmieć,
  to jedyny egzemplarz.
- **Wolumeny `eos-work` i `eos-root`** — 37 GB cache'u budowania. `--wipe-caches` nigdy.
- **Cokolwiek śledzonego przez gita.**
- **Artefakt, który jest dowodem.** Pułapka zmierzona w `U-214`: `eos-x86_64-harddrive.img`
  i `eos-x86_64-live.iso` wyglądały na automatyczny wypluwek builda i leżały **dokładnie pod
  ścieżką, którą `scripts/eos-build.sh` nadpisuje przy każdym uruchomieniu** — a były jedynymi
  nośnikami prawdziwego certyfikatu `CN=E-OS Secure Boot`. Dowód, którego nie da się odtworzyć
  jednym poleceniem, **przenieś do `~/eos-artifacts/dowody/` i nazwij tym, czego dowodzi.**

### 21.4 Wolno bez pytania

Tylko to, i tylko po przejściu §21.2:

| co | polecenie odtwarzające — **zapisz je we wpisie** |
|---|---|
| `tools/*/target/` | `cargo build --release --manifest-path tools/<nazwa>/Cargo.toml` |
| `recipes/*/source`, `recipes/*/target` | `make c.<przepis>` — procedura w §20.3 |
| `prefix/` w katalogu projektu | pobierze się sam z `static.redox-os.org`; build i tak używa kopii w wolumenie |
| sidecary `._*`, `.DS_Store` | `dot_clean -m .` — Finder odtwarza je sam, 0 śledzonych w gicie |
| twoja sonda / łatka diagnostyczna | ona i tak miała zniknąć — §20.4 |
| obrazy, których dowód jest **już zapisany** w CHANGELOG-u | `scripts/eos-build.sh <arch>` |
| **twoje** klony dysków do przebiegów w gościu (`work-*.img`) — **kasuj na bieżąco**, niżej | `cp -c <obraz źródłowy> work-<przebieg>.img` z nazwą **i sumą `md5`** obrazu źródłowego, zapisane w katalogu dowodu przebiegu, nie w CHANGELOG-u; bez tej linii nie kasuj (sprawdzenie 4 niżej) |

**Swoje klony dysków z przebiegów w gościu kasuj na bieżąco, nie na koniec sesji** (decyzja właściciela
2026-09-11, podjęta o 25 klonach własnej sesji). Swoje, czyli utworzone przez ciebie albo przez agenta,
którego sam uruchomiłeś i który już zwrócił wynik. Klon innej sesji — zakończonej czy wciąż działającej —
tej reguły nie podlega: to §21.5, lista z rozmiarami i pytanie do właściciela. Klon `cp -c` obrazu do jednego
przebiegu jest jednorazowy: pisze do niego tylko ten przebieg, a następny zaczyna od świeżego klonu. Gdy
przebieg się skończył i jest zarchiwizowany w `~/eos-artifacts/dowody/<co-dowodzi>/`, skasuj klon **od razu,
po nazwie pliku** (§21.2), po czterech sprawdzeniach:

1. **nic go nie trzyma i nic go zaraz nie otworzy** — `lsof <klon>` **i** `pgrep -fl <nazwa klonu>` (§20.7)
   nic nie wypisują. `row30-*.sh` dostaje klon jako argument, a QEMU otwiera go dopiero chwilę później, więc
   przebieg, który właśnie startuje, widać tylko w `pgrep`; smoke instalacji i drugi przebieg w gościu potrafią
   działać w tym samym czasie. Klon o stałej nazwie, którą skrypt odtwarza przy każdym uruchomieniu
   (`rm -f work-pins.img && cp -c …`), może już być świeżym klonem pod następny przebieg — kasuj go tylko,
   gdy wiesz, że to klon **tego** skończonego przebiegu: sam go zrobiłeś albo wyjście `row30-*.sh` kończy
   się linią `serial-selftest: exit N`, a nowszego klonu tej nazwy nikt nie przygotował;
2. **wynik jest w `dowody/`** — katalog dowodu tego przebiegu to ten, w którym leży kopia jego
   `qemu-cmdline.txt` o tej samej sumie `md5` (`row30-*.sh` zapisuje go przed startem QEMU, więc ma go też
   przebieg, który nie wystartował; ścieżki gniazd i zmiennych firmware z `st<PID>` powłoki przyrządu
   odróżniają go od sąsiednich przebiegów). W **tym** katalogu `serial.log` przebiegu ma kopię
   o tej samej sumie (nazwa może być inna). Pusty `serial.log` nie jest dopasowaniem — ma sumę każdego
   pustego pliku — więc wtedy w tym katalogu muszą leżeć kopie `driver.out` i `result.txt` o tych samych
   sumach. Nie ma takiego katalogu → przebieg nie jest zarchiwizowany i klon zostaje, dopóki go nie zarchiwizujesz;
3. **klon nie jest sam dowodem** — dysku po instalacji albo po awarii, który ktoś ma jeszcze zbadać, linia
   `cp -c` nie odtworzy: niesie to, co przebieg na nim zapisał. Taki dysk **nie zostaje pod nazwą
   `work-*.img`** (§21.3): przenieś go (`mv`) do katalogu dowodu przebiegu, nazwij tym, czego dowodzi,
   i zapisz w README, po co jest. `mv` nic nie kopiuje, bo `~/eos-artifacts` leży na tym samym wolumenie
   `EOS-Podman` (§21.1), a pod starą nazwą skasowałby go skrypt, który zaczyna od świeżego klonu;
4. **linia odtwarzająca jest już zapisana** — w katalogu dowodu przebiegu (w README, w skrypcie, który
   zrobił klon, albo w jego zapisanym wyjściu — skrypt, który liczy `md5 -q` dopiero przy uruchomieniu, ma
   sumę tylko w wyjściu) stoi `cp -c <obraz źródłowy> work-<przebieg>.img` **z sumą `md5` obrazu źródłowego
   sprzed przebiegu**. Sama nazwa nie wystarcza: `scripts/eos-build.sh` zapisuje każdy eksport pod
   `eos-<arch>-harddrive.img` (§21.3), więc po następnym buildzie ta sama linia sklonuje inne bajty. Poprzedni
   eksport zostaje tylko wtedy, gdy ktoś przemianował go przed buildem na nazwę z datą (robił to skrypt sesji,
   nie repozytorium); przed odtworzeniem porównaj `md5`. Linii nie ma → dopisz ją **przed** `rm` (§21.2), ale
   sumę weź z zapisu z chwili klonowania (np. `md5 -q` wypisane w twojej sesji obok `cp -c`). Plik, który
   **dziś** leży pod nazwą eksportu, wolno zsumować tylko wtedy, gdy jego `stat -f %Sc` jest wcześniejszy niż
   chwila klonowania — nowy eksport i zmiana nazwy przesuwają `ctime`. Inaczej to może być inny obraz
   (`row30-*.sh` zapisuje tylko ścieżkę klonu), a porównanie `md5` przed odtworzeniem przejdzie potem na złym:
   2026-09-11 przebieg na klonie `work-schemes3.img` (źródło `61e99b8a…`) skończył się o 08:37:52, a od 08:40:11
   pod tą nazwą leżał `7663cc42…`. Nie ustalisz sumy żadną z tych dróg → nie zgaduj: klon zostaje i pokazujesz
   go właścicielowi (§21.5).

Polecenie odtwarzające, którego wymaga §21.2, jest w tym przypadku linią z punktu 4 w katalogu dowodu, nie
wpisem CHANGELOG-a — `row30-*.sh` dostaje gotowy klon jako argument i nie zapisuje, z czego go zrobiono. Ta
linia odtwarza dysk sprzed przebiegu, nie skasowany klon; wystarcza, bo wynik jest w `dowody/` (2), a klon
nie jest dowodem (3). Klony APFS dzielą bloki z obrazem, więc `du` zawyża to, co zwolni ich skasowanie —
zmierz `df` przed i po.

Zmierzone 2026-09-11 na 25 klonach w `/Volumes/EOS-Podman/xbuild/accept-2026-09-11/`: `du` katalogu spadł
z 35 121 MiB do 121 MiB, a wolne miejsce wolumenu `EOS-Podman` wzrosło z 17 466 do 17 520 MiB — o **54 MiB**;
klon kosztuje tylko to, co przebieg do niego zapisał. Tamto kasowanie sprawdzało tylko punkty 1 i 2, w słabszej
postaci (`lsof`, suma `serial.log` gdziekolwiek w `dowody/`), a źródeł nie zapisało przed `rm`: pod
`~/eos-artifacts/eos-x86_64-harddrive.img` leżały tego dnia po kolei trzy różne obrazy (`61e99b8a…` z 03:35,
`7663cc42…` z 08:40, `4426b44e…` z 11:52), więc źródło każdego klonu trzeba było odtworzyć po fakcie
z dowodów: 10 z 25 z zapisu (README, suma wypisana przy klonowaniu, `mtime` klonu równy `mtime` źródła),
15 tylko z godziny startu przebiegu (`dowody/clone-cleanup-2026-09-11/deleted-clones.txt`). Stąd punkty 3 i 4.

### 21.5 Wymaga pytania właściciela

Kosz systemowy, cudze projekty, archiwa, cokolwiek starszego niż bieżąca praca. Zmierz,
pokaż listę z rozmiarami i **poczekaj na odpowiedź** — nawet gdy jesteś pewien. Przy
`_archiwum-migawek` (51 GB) pewność była uzasadniona co do 16 713 z 16 715 plików; te dwa
pozostałe nie istniały nigdzie w gicie, bo publikacja orphan-commitem zniszczyła historię forka.
Kasowanie „całości, bo wszystko odtwarzalne" straciłoby je bezpowrotnie.

### 21.6 Trzy pułapki, które udają sukces

Wszystkie trzy zmierzone tego samego dnia (`U-224`), wszystkie kończyły się **zielonym buildem**:

1. **`make` NIE buduje narzędzi hosta.** `REPO_BIN` w `mk/config.mk` to zwykła ścieżka do
   `./target/release/repo`; make używa tego, co tam leży. Zmiana w `src/bin/repo_builder.rs`
   nie działa, dopóki ktoś ręcznie nie zbuduje binarki — build przechodzi, indeks wygląda
   poprawnie, a nowe pole **po prostu go nie ma**. `eos-build.sh` buduje je teraz zawsze.
2. **`cmd | tail` w kontenerze oddaje status `tail`, nie `cmd`.** `set -euo pipefail` w skrypcie
   zewnętrznym **nie obowiązuje** wewnątrz `bash -lc` — `cargo: command not found` przewinęło
   się bez zatrzymania czegokolwiek. Trzeba `set -o pipefail` po stronie kontenera.
3. **Przekierowanie tworzy plik zanim polecenie ruszy.** `podman run ... cat brak > plik`
   zostawia **plik zerowy**, który wygląda jak artefakt do wydania. Etapuj przez `.partial`
   i nie zostawiaj pustych.

Wspólny mianownik: **kontrola, która potrafi tylko przejść, nie jest kontrolą.** Po każdej
zmianie sprawdzaj sam artefakt (`strings` na binarce, `grep` na wygenerowanym pliku), a nie to,
że polecenie zwróciło zero.

### 21.7 Wolumen EOS-Podman: nie montuj przez `-mountpoint`

Nieudane `hdiutil attach -mountpoint /Volumes/EOS-Podman` **zostawia pusty katalog**, który
blokuje każdą kolejną próbę montowania — objaw wygląda wtedy jak uszkodzenie APFS
(„niemontowalny system plików", `mount_apfs: Input/output error`, `fsck` melduje zły
superblok). Katalogu nie usuniesz bez roota, bo `/Volumes` należy do roota. **Lekarstwo:**
`hdiutil detach /dev/diskN -force`, potem `hdiutil attach` **bez** `-mountpoint`. Uwaga: odczyt
surowych urządzeń (`dd if=/dev/rdiskN`) wymaga roota, więc „błąd 5" z `fsck_apfs` uruchomionego
jako użytkownik **nie jest dowodem uszkodzenia** — nie diagnozuj na tej podstawie.
Ten rozdział powstał z prośby o porządek („kasować niepotrzebne pliki, stare buildy, żeby nie
zajmowały miejsca") i z pomiaru, który tę prośbę **przeformułował** (`U-214`). Pomiar pokazał
trzy rzeczy naraz: sprzątano dysk, na którym było 1,2 TiB wolnego; prawie cały raportowany
rozmiar okazał się artefaktem systemu plików; a katalog, który każdy kasuje odruchowo, trzyma
klucz istniejący w **jednej kopii bez backupu**.

**Kolejność ratowania, zmierzona dwa razy 2026-09-06.** Sparsebundle **leży na** exFAT
(`/Volumes/Project itp/Podman/podman-data.sparsebundle`), więc odpadnięcie `Project itp` zabiera ze
sobą `EOS-Podman`; wtedy najpierw `diskutil mount disk4s1`, dopiero potem sparsebundle. Gdy odpada
sam `EOS-Podman`, `diskutil mount disk6s1` odmawia („Volume on disk6s1 failed to mount") — działa
dopiero `hdiutil detach -force /dev/disk5`, a po nim `hdiutil attach` na pliku sparsebundle.
**Pierwszy objaw, jaki zobaczysz, nie wygląda na problem z dyskiem:** `~/eos-artifacts` to symlink
w głąb `EOS-Podman`, więc razem z wolumenem znikają handoff i wszystkie dowody, a zapis do nich pada
z `FileNotFoundError` — zanim uznasz, że plik został skasowany, sprawdź `ls /Volumes`.

**Po ponownym podpięciu maszyna podmana nie wraca sama** (zmierzone dwa razy 2026-09-04): `podman volume ls` kończy się `ssh: handshake failed` albo brakiem `~/.local/share/containers/podman/machine/machine` (to symlink w głąb `EOS-Podman`). Wtedy `podman machine stop eos-build && podman machine start eos-build`; wolumeny `eos-work`/`eos-root` wracają nietknięte. **A po restarcie maszyny nie wraca sam kontener** (zmierzone dwa razy 2026-09-10): `podman exec eosbuild …` odpowiada `can only create exec sessions on running containers: container state improper` — trzeba jeszcze `podman start eosbuild`. Pełna kolejność, oba warianty odpadnięcia: `ls -ld /Volumes/EOS-Podman` i `hdiutil info | grep podman-data` (pusty katalog albo wciąż podpięty `/dev/diskN` → `hdiutil detach -force`), `hdiutil attach …sparsebundle` **bez** `-mountpoint`, `podman machine stop eos-build && podman machine start eos-build`, `podman start eosbuild`, a potem `podman exec eosbuild df -h /work` jako dowód, że wszystko stoi.

### 21.8 Gałęzie i tagi — kasuj scalone **na bieżąco**, nie ruszaj historii

**Zmierzone 2026-09-11** na wszystkich 37 repozytoriach z `repos.toml`:

| gdzie | ile | z tego do skasowania |
|---|---|---|
| GitLab, `E-OS` | 66 gałęzi | **57 zawartych w `main`** (liczone gitem, nie flagą API) |
| GitHub, `E-OS` | **211 gałęzi** | **201 zawartych w `main`**; **145 istnieje wyłącznie na GitHubie** (wieczorem 155 — patrz niżej) |
| GitHub, pozostałe 35 luster | 1–9 każde (~95 łącznie) | tam bałaganu nie ma |
| tagi, wszystkie repozytoria | ~241 | **zero** — 238 to tagi wydań upstreamu, 3 nasze |

**Skąd gałęzie tylko na GitHubie — zmierzone 2026-09-11 wieczorem, i to obala zdanie, które sam tu
wpisałem rano.** To nie są pozostałości po dawnym `push --mirror`. GitLab ma **włączone lustro
wypychające** (`projects/E-ForgeDev%2Fe-os/remote_mirrors`, id `4061808`, `enabled: true`,
`only_protected_branches: false`, `keep_divergent_refs: true`, ostatnie powodzenie
`2026-09-11T19:38:06Z`). Wypycha **każdą** gałąź, a `keep_divergent_refs` sprawia, że **nie przenosi
skasowań**. Dowód mieści się w jednym MR-ze: `docs/rf65-enumerator-framing-refuted` powstała wyłącznie
na GitLabie (krok lustrzany w `meta-merge.sh` wysyła tylko `main`), mimo to pojawiła się na GitHubie,
a gdy GitLab skasował ją przy scaleniu (zdarzenie `19:40:16Z`), **ref na GitHubie został**.

Konsekwencja: liczba rośnie o jeden na każdy scalony MR i sama nie spadnie. Stan po sprzątaniu tego
samego dnia, liczony `git ls-remote --heads`, nie API: GitLab **57**, GitHub **212**, wyłącznie na
GitHubie **155**, wyłącznie na GitLabie **0**. Dziś skasowano na GitLabie **15** gałęzi: **13** z nich
nadal istnieje na GitHubie, a **dwie** (`docs/claude-branch-tag-hygiene`, `fix/install-smoke-arch-arg`)
nie trafiły tam **wcale** — lustro chodzi okresowo, więc gałąź powstała i skasowana między dwoma jego
przebiegami mija je w całości. Narasta zatem tylko to, co przeżyło choć jeden przebieg. (Poranny audyt
naliczył 145 gałęzi wyłącznie na GitHubie, wieczorny 155; różnicy **nie** rozkładam na konkretne
gałęzie, bo część dzisiejszych skasowań była już wliczona rano.)
Kasowanie na GitLabie jest więc konieczne, ale **nie wystarcza** — lustro wymaga osobnego
przebiegu, co jest zadaniem operatora (§21.5).

**Kasuj bez pytania, zaraz po scaleniu MR-a** — gałąź źródłową, na GitLabie i na lustrze. Warunek jest
jeden i sprawdza go git, nie API:

```bash
git merge-base --is-ancestor <gałąź> <gałąź-domyślna>   # rc=0 => zawarta => można kasować
```

W JSON-ie MR-a ustawiaj `"remove_source_branch": true`, żeby GitLab kasował ją sam przy scaleniu.

**Nigdy nie kasujesz:**

* gałęzi **przypiętych w `repos.toml`**: `master` (16 repozytoriów), `main` (8), `eos-july` (4),
  `eos-rebased` (1), `eos` (1). `pins --strict` rozwiązuje się względem nich — skasowanie którejś psuje
  bramkę pinów w 30 repozytoriach.
* gałęzi **cytowanych w śledzonych dokumentach**: dziś `lts/0.1` (10 plików: `CONTRIBUTING.md`,
  `SECURITY.md`, `ROADMAP.md` `R-1002`, cztery dokumenty architektury…), `archive/pre-migration-de-phase1`
  (4, w tym `CHANGELOG.md`, który każe ją czytać przez `git show`), `archive/redox-0.4.1` (1),
  `archive/redox-mirror-2019` (1).
* **żadnego tagu** bez wyraźnego polecenia właściciela. Prawie wszystkie to historia wydań upstreamu
  (`eos-redoxer` 0.2.60 z 2025-11-20, `eos-installer` 0.2.39–0.2.42 ze stycznia–marca 2026,
  `eos-orbclient` 0.4.x), a nasze trzy — `v0.1.0`, `v0.2.0`, `eos-base-2026-06-06` — to wydania i punkt
  kontrolny.
* gałęzi **upstreamu odziedziczonych z forka**: `orbcalculator` (2020), `Canvas`/`box_shadow` (2018),
  `tokio` (2017), `no_std` (2019), `rfcs` (2018), `slint-*` (2022), `update-crate` (2023), `imgbot`.
  To historia, nie śmieci.

**Trzy pułapki, każda zmierzona tego samego dnia przy tym samym audycie:**

1. **Flaga `merged` z API GitLaba bywa nieaktualna.** Dla gałęzi scalonej kilka minut wcześniej API
   mówiło `unmerged`, a `--is-ancestor` — zawarta (1 rozbieżność na 65). Myli się **zachowawczo**, ale
   licz zawieranie gitem.
2. **`while IFS=… read -r name path`** — zsh wiąże `$path` z `$PATH`; pętla zgubiła `python3` w połowie
   i wypisała 37 pustych wierszy. Nie używaj `path` jako nazwy zmiennej (patrz pułapki zsh).
3. **`git grep -hoE '\blts/0\.1\b'` zwrócił ZERO cytowań**, a prawdziwa odpowiedź to dziesięć plików.
   Do pytania „czy coś cytuje tę gałąź" używaj **stałych łańcuchów**: `git grep -aF -l '<gałąź>' --
   '*.md' '*.toml'`. Fałszywe zero **właśnie tutaj** kasuje gałąź, na której stoi dokumentacja.

**Kolejność:** `git grep -aF` po dokumentach → `--is-ancestor` → wypisz listę → dopiero potem
`git push --delete`. Masowe kasowanie na lustrze GitHuba jest **zadaniem operatora** (§21.5): asystent
mierzy i przygotowuje listę z `--dry-run`, kasuje właściciel — PAT lustra nie jest w rękach asystenta.

### 21.9 Zanim skasujesz plik — udowodnij, że nic go nie potrzebuje

§21.2 pyta „czy umiem to odtworzyć", §21.3 wymienia, czego nie wolno ruszać. Brakowało trzeciego
pytania, a to na nim wykładałem się najczęściej: **czy cokolwiek jeszcze się na ten plik powołuje.**
Wszystkie pułapki niżej są zmierzone w tym projekcie, każda kończyła się fałszywym „nic tego nie
używa" — czyli dokładnie tym zdaniem, na podstawie którego się kasuje.

**Procedura jest obowiązkowa dla każdego kasowania, które nie jest klonem z §21.4.**

1. **Wypisz listę — bez filtra.** `find <kat> -maxdepth 2 | wc -l`, `du -sh <kat>/*`, pełne `ls -la`.
   Nigdy `ls | head`. *2026-09-10:* `ls /work/probes | head -8` pokazał osiem katalogów sond, na tym
   poszło `rm -rf /work/probes` — a katalog trzymał jeszcze `scratch/` innej sesji. Nic unikalnego nie
   przepadło, ale to był przypadek, nie metoda.

2. **`find -L`, gdy korzeń może być dowiązaniem.** *2026-09-11:* `find ~/eos-artifacts -name '*.iso'`
   zwrócił **0**, bo `~/eos-artifacts` to symlink na `/Volumes/EOS-Podman/artifacts`, a `find` nie
   schodzi w dowiązany **korzeń** bez `-L`. Z `-L` — trzy trafienia, `probe.iso` był na miejscu przez
   cały czas. Najpierw `ls -ld <korzeń>`.

3. **Szukaj odwołań w **każdym** pliku tekstowym — logi też.** *2026-09-11:* sprawdzając, czy starsze
   obrazy w `xbuild/` są gdzieś cytowane, wykluczyłem `*.log`, „żeby było szybciej", i powiedziałem
   właścicielowi, że nie ma do nich żadnych odwołań. Każdy z nich jest wymieniony w
   `install-smoke.log` swojego katalogu dowodu jako obraz **celowo zachowany**. Wykluczenie typu
   pliku jest takim samym filtrem jak `head`. Zmierzone ponownie pełnym audytem 2026-09-11/12: cztery obrazy
   `xbuild/rf32`, `rf32b`, `rf36`, `rf38` (~7,6 GiB) wyglądają na czysty brudnopis, a każdy z nich jest
   wymieniony w swoim `install-smoke.log` z `EOS_SMOKE_KEEP_IMAGES=1` — harness dostał **polecenie**
   zachować je jako dowód do `R-F31`/`R-F32`.

4. **Stałe łańcuchy, nie wyrażenia regularne.** `git grep -aF -l '<nazwa>' -- '*.md' '*.toml'` oraz
   `/usr/bin/grep -raF -l '<nazwa>' ~/eos-artifacts/dowody ~/eos-artifacts/prompts`. *2026-09-11:*
   `git grep -hoE '\blts/0\.1\b'` zwrócił **zero** cytowań gałęzi, którą cytuje **dziesięć** plików —
   i było to sprawdzenie, które miało chronić przed skasowaniem gałęzi nośnej dla dokumentacji.
   Markdown dokłada swoje: wiersz `does **not** stop` nie pasuje do wzorca `does not stop`.

5. **Pusty plik nie jest dopasowaniem.** `d41d8cd98f00b204e9800998ecf8427e` to suma **każdego** pustego
   pliku. *2026-09-11:* sprawdzenie „czy ten `serial.log` ma kopię w dowodach" dopasowało pusty log
   nieuruchomionego przebiegu do niezwiązanego `qemu.log` sprzed pięciu dni i uznało archiwizację za
   udowodnioną. Porównuj z kopią w **tym** katalogu dowodu, a pusty plik traktuj jako „nie ma czego
   porównać". Reguła jest szersza niż pusty plik: **każda stała treść ma stałą sumę**. Zmierzone
   2026-09-11/12: `md5` 4 GiB samych zer to `c9a5a6878d97b48cc965c1e41859f034`, a 1 468 006 400 zer —
   `491c9abe5d3ac6c73d737be2411703b6`. Trafienie w taką sumę nie dowodzi, że to *ten* plik; dowodzi, że
   plik jest pusty w środku.

6. **Żywotność sprawdzaj dwoma narzędziami i wiedz, czego nie widzisz.** `lsof <plik>` **i**
   `pgrep -fl <nazwa>`. `lsof` to migawka: build między wywołaniami kompilatora nie trzyma
   deskryptora, a mimo to katalog jest w użyciu. *2026-09-11:* kopia robocza `.claude/worktrees/…`
   miała `lsof` = 0 i zero własnych commitów, ale **10 906 plików zmienionych tego samego dnia** i 30
   żywych procesów sesji w tle. Zero z `lsof` nie jest dowodem nieużywania — dołóż `mtime`
   (`find <kat> -newermt '<dziś>' | wc -l`) i sprawdź, czyja to kopia (§21.5). To samo powtórzyło się w audycie 2026-09-11/12: tezę
   o braku aktywności pod `xbuild` obalił licznik **117 plików zmienionych w ostatnich 12 h** (30 w ostatnich
   6 h), a najnowszy zapis leżał **wewnątrz katalogu zgłoszonego do skasowania**.

7. **Zerowa długość nie jest bezpieczną kategorią** (§21.2): `build/container.tag` ma 0 bajtów i jest
   stemplem `make`.

8. **Kasuj listę, nie glob.** Zapisz listę do pliku, przeczytaj ją oczami, skasuj po tej liście.
   `rm -rf <katalog>` jest dozwolone tylko tam, gdzie §20.3 wprost na to pozwala
   (`recipes/*/source`, `recipes/*/target`).

9. **Zmierz zysk, zanim uznasz, że warto** (§21.1): `df -h` **obu** dysków przed i po. Na exFAT `du`
   myli się o rząd wielkości (klaster 1 MiB), a klony APFS dzielą bloki — 25 klonów o `du` 35 GiB
   zwolniło w rzeczywistości **54 MiB**. Sprzątanie na dysku, na którym nie brakuje miejsca, jest
   ryzykiem bez zysku.

**Zapis obowiązkowy.** Zanim `rm`: lista skasowanych ścieżek, polecenie odtwarzające (§21.2) i wynik
sprawdzenia odwołań trafiają do katalogu dowodu albo do wpisu CHANGELOG-a. Bez tego zapisu kasowanie
jest nieodwracalne **i** nieudokumentowane, więc następna sesja nie wie nawet, czego szukać.

**Gdy którekolwiek sprawdzenie nie daje jednoznacznej odpowiedzi — plik zostaje.** Nie zgadujesz:
pokazujesz właścicielowi listę z rozmiarami i pytasz (§21.5). Fałszywe „nic tego nie używa" kosztuje
plik; niepotrzebnie zachowany plik kosztuje miejsce, którego — jak mówi §21.1 — zwykle i tak nie
brakuje na tym dysku.
