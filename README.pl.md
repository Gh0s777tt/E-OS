<!-- I18N-SOURCE: README.md@e591d48655a2ac498488cecff711631a26865f1d
     Tłumaczenie README.md z tej rewizji. Gdy README.md dostanie nowy commit, a ten znacznik zostanie
     w tyle, bramka i18n (ci-integrity.sh) ma paść i wypisać, o ile commitów. To ma być sprawdzenie
     WARTOŚCI, nie obecności — znacznik `SYNC:` sprawdzany przez `grep -q` zdążył się zestarzeć
     dokładnie dlatego, że sprawdzano tylko, czy istnieje. -->

[`[en]`](README.md) · `[pl]`

<p align="center"><img src="assets/readme/banner.pl.svg" alt="E-OS: System operacyjny w Ruście, który sprawdza się, zanim wystartuje" width="100%"></p>

[![stan potoku](https://gitlab.com/E-ForgeDev/e-os/badges/main/pipeline.svg)](https://gitlab.com/E-ForgeDev/e-os/-/pipelines) ![version: 0.2.0](assets/readme/version.svg) ![license: AGPL-3.0](assets/readme/license.svg)

[**Instalacja**](docs/getting-started/install.md) · [**Dokumentacja**](docs/getting-started/index.md) · [**Plan**](ROADMAP.md)

E-OS to utwardzona dystrybucja [Redox OS](https://www.redox-os.org): małe jądro, sterowniki działające poza nim i podpisy na wszystkim, co dzieje się między włącznikiem a pulpitem.

<img src="assets/readme/installer.png" alt="Pierwszy z ośmiu kroków instalatora E-OS: język i układ klawiatury" width="100%">

## Co działa

<table>
<tr>
<td width="33%" valign="top"><strong>Sprawdzany start</strong><br>Jądro i initfs są weryfikowane, zanim użyty zostanie choć jeden bajt</td>
<td width="33%" valign="top"><strong>Podpisane pakiety</strong><br>ed25519 razem z postkwantowym ML-DSA-65</td>
<td width="33%" valign="top"><strong>Szyfrowany dysk</strong><br>Cały dysk, do wyboru w instalatorze</td>
</tr>
<tr>
<td width="33%" valign="top"><strong>Sterowniki poza jądrem</strong><br>Awaria zatrzymuje sterownik, a nie system</td>
<td width="33%" valign="top"><strong>Własny pulpit</strong><br>Grafit: dok, menu programów, powiadomienia</td>
<td width="33%" valign="top"><strong>Instalator w oknie</strong><br>Osiem kroków, po polsku i angielsku</td>
</tr>
</table>

## Czego jeszcze nie ma

Wi-Fi, zapory sieciowej, ograniczeń dla pojedynczych programów i aktualizacji pakietów na x86_64. [Plan](ROADMAP.md) mówi, co będzie następne.

## Wypróbuj

Zbuduj obraz i uruchom go w maszynie wirtualnej. Potrzebne są Linux albo macOS, podman i około 90 GB wolnego miejsca.

```sh
git clone https://gitlab.com/E-ForgeDev/e-os.git && cd e-os
bash scripts/eos-build.sh x86_64
bash scripts/ci-boot-smoke.sh ~/eos-artifacts/eos-x86_64-harddrive.img 300 --arch x86_64
```

## Repozytoria

| Część | Gdzie jest kod |
|---|---|
| Start i jądro | [eos-bootloader](https://gitlab.com/E-ForgeDev/eos-bootloader) · [eos-kernel](https://gitlab.com/E-ForgeDev/eos-kernel) · [eos-base](https://gitlab.com/E-ForgeDev/eos-base) · [eos-relibc](https://gitlab.com/E-ForgeDev/eos-relibc) |
| Dysk i pakiety | [eos-redoxfs](https://gitlab.com/E-ForgeDev/eos-redoxfs) · [eos-installer](https://gitlab.com/E-ForgeDev/eos-installer) · [eos-pkgutils](https://gitlab.com/E-ForgeDev/eos-pkgutils) · [eos-pkgar](https://gitlab.com/E-ForgeDev/eos-pkgar) |
| Konta i polecenia | [eos-userutils](https://gitlab.com/E-ForgeDev/eos-userutils) · [eos-users](https://gitlab.com/E-ForgeDev/eos-users) · [eos-ion](https://gitlab.com/E-ForgeDev/eos-ion) · [eos-coreutils](https://gitlab.com/E-ForgeDev/eos-coreutils) |
| Pulpit | [eos-orbital](https://gitlab.com/E-ForgeDev/eos-orbital) · [eos-orbutils](https://gitlab.com/E-ForgeDev/eos-orbutils) · [eos-orbdata](https://gitlab.com/E-ForgeDev/eos-orbdata) |
| Programy | [eos-setup](https://gitlab.com/E-ForgeDev/eos-setup) · [eos-control](https://gitlab.com/E-ForgeDev/eos-control) · [eos-notes](https://gitlab.com/E-ForgeDev/eos-notes) · [eos-guard](https://gitlab.com/E-ForgeDev/eos-guard) · [eos-ui](https://gitlab.com/E-ForgeDev/eos-ui) |
| Wszystkie | [Mapa ekosystemu](docs/architecture/ecosystem.md) |

## Więcej

[Projekt szczegółowo](docs/reference/project-overview.pl.md) · [Architektura](ARCHITECTURE.md) · [Jak pomóc](CONTRIBUTING.md) · [Zmiany](CHANGELOG.md) · [Pytania](https://gitlab.com/E-ForgeDev/eos-support)

---

[Zgłoś lukę w zabezpieczeniach](SECURITY.md) · [AGPL-3.0-or-later](LICENSE) · Zbudowane na Redox OS ([NOTICE](NOTICE)) · Rozwijane na GitLabie, kopia na GitHubie
