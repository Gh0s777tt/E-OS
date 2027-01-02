<!-- SYNC: v0.2.0 · Unreleased U-230 · 2027-01-02 — keep this file in step with CHANGELOG.md and ROADMAP.md.
     NOTE: ci-integrity.sh check 3 verifies that this marker EXISTS, not that its value is current.
     Keeping it accurate is a human obligation until that gate is tightened (see ROADMAP, P0). -->

`[en]` · [`[pl]`](README.pl.md)

<p align="center"><img src="assets/readme/banner.svg" alt="E-OS: An operating system in Rust that checks itself before it starts" width="100%"></p>

[![pipeline status](https://gitlab.com/E-ForgeDev/e-os/badges/main/pipeline.svg)](https://gitlab.com/E-ForgeDev/e-os/-/pipelines) ![version: 0.2.0](assets/readme/version.svg) ![license: AGPL-3.0](assets/readme/license.svg)

[**Install**](docs/getting-started/install.md) · [**Documentation**](docs/getting-started/index.md) · [**Roadmap**](ROADMAP.md)

E-OS is a hardened distribution of [Redox OS](https://www.redox-os.org): a small kernel, drivers that run outside it, and signatures on everything between the power button and the desktop.

<img src="assets/readme/installer.png" alt="The first of eight steps of the E-OS installer: the language and the keyboard layout" width="100%">

## What works

<table>
<tr>
<td width="33%" valign="top"><strong>Checked boot</strong><br>The kernel and initfs are verified before a single byte is used</td>
<td width="33%" valign="top"><strong>Signed packages</strong><br>ed25519 together with post-quantum ML-DSA-65</td>
<td width="33%" valign="top"><strong>Encrypted disk</strong><br>The whole disk, offered by the installer</td>
</tr>
<tr>
<td width="33%" valign="top"><strong>Drivers outside the kernel</strong><br>A fault stops a driver, not the system</td>
<td width="33%" valign="top"><strong>Its own desktop</strong><br>Grafit: dock, launcher, notifications</td>
<td width="33%" valign="top"><strong>Installer in a window</strong><br>Eight steps, in Polish and English</td>
</tr>
</table>

## What is missing

Wi-Fi, a firewall, limits for single programs and package updates on x86_64. The [roadmap](ROADMAP.md) says what comes next.

## Try it

Build an image and start it in a virtual machine. You need Linux or macOS, podman and about 90 GB of free space.

```sh
git clone https://gitlab.com/E-ForgeDev/e-os.git && cd e-os
bash scripts/eos-build.sh x86_64
bash scripts/ci-boot-smoke.sh ~/eos-artifacts/eos-x86_64-harddrive.img 300 --arch x86_64
```

## Repositories

| Part | Where the code is |
|---|---|
| Boot and kernel | [eos-bootloader](https://gitlab.com/E-ForgeDev/eos-bootloader) · [eos-kernel](https://gitlab.com/E-ForgeDev/eos-kernel) · [eos-base](https://gitlab.com/E-ForgeDev/eos-base) · [eos-relibc](https://gitlab.com/E-ForgeDev/eos-relibc) |
| Disk and packages | [eos-redoxfs](https://gitlab.com/E-ForgeDev/eos-redoxfs) · [eos-installer](https://gitlab.com/E-ForgeDev/eos-installer) · [eos-pkgutils](https://gitlab.com/E-ForgeDev/eos-pkgutils) · [eos-pkgar](https://gitlab.com/E-ForgeDev/eos-pkgar) |
| Accounts and commands | [eos-userutils](https://gitlab.com/E-ForgeDev/eos-userutils) · [eos-users](https://gitlab.com/E-ForgeDev/eos-users) · [eos-ion](https://gitlab.com/E-ForgeDev/eos-ion) · [eos-coreutils](https://gitlab.com/E-ForgeDev/eos-coreutils) |
| Desktop | [eos-orbital](https://gitlab.com/E-ForgeDev/eos-orbital) · [eos-orbutils](https://gitlab.com/E-ForgeDev/eos-orbutils) · [eos-orbdata](https://gitlab.com/E-ForgeDev/eos-orbdata) |
| Programs | [eos-setup](https://gitlab.com/E-ForgeDev/eos-setup) · [eos-control](https://gitlab.com/E-ForgeDev/eos-control) · [eos-notes](https://gitlab.com/E-ForgeDev/eos-notes) · [eos-guard](https://gitlab.com/E-ForgeDev/eos-guard) · [eos-ui](https://gitlab.com/E-ForgeDev/eos-ui) |
| All of them | [Ecosystem map](docs/architecture/ecosystem.md) |

## More

[The project in detail](docs/reference/project-overview.md) · [Architecture](ARCHITECTURE.md) · [Contributing](CONTRIBUTING.md) · [Changes](CHANGELOG.md) · [Questions](https://gitlab.com/E-ForgeDev/eos-support)

---

[Report a vulnerability](SECURITY.md) · [AGPL-3.0-or-later](LICENSE) · Built on Redox OS ([NOTICE](NOTICE)) · Developed on GitLab, copied to GitHub
