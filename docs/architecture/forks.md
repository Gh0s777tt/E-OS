---
title: E-OS forks & vendored components
status: current
last-reviewed: 2027-01-02
owner: E-ForgeDev
---

# 🍴 E-OS forks & vendored components

E-OS vendors the **Redox-authored OS components** it ships into the
[`E-ForgeDev`](https://github.com/E-ForgeDev) account, so the whole
boot→desktop operating system is under E-OS control — editable freely and
independent of `gitlab.redox-os.org` availability. Third-party software *ports*
(the ~1900 cookbook recipes for `vim`, `curl`, `gcc`, the COSMIC desktop from
pop-os, etc.) are **not** vendored — they are upstream projects, not Redox, and
each recipe still fetches from its own upstream.

All copies live under [`E-ForgeDev`](https://github.com/E-ForgeDev) since 2027-01-02. The old ones under `Gh0s777tt`
are no longer updated, because access to that account was lost. `eos-bootloader` is the exception: its copy under `E-ForgeDev` is not public, so its `github` field and its pin stay as they were.
The `github` field in `repos.toml` is the authority.

Every recipe below pins an exact `rev`, so a fresh clone builds reproducibly
from our mirrors.

## Modified forks (carry E-OS commits)

These are rebased onto current Redox mainline (July) and carry E-OS fixes; they
are **not** plain mirrors. Updating them means rebasing our commits onto new
upstream (see [known-issues.md](../reference/known-issues.md), U-033), not a fast-forward.

| Fork | Upstream | E-OS work |
|---|---|---|
| [`eos-kernel`](https://github.com/E-ForgeDev/eos-kernel) | redox-os/kernel | aarch64 FEAT_RNG emul, INTx, sched_yield, virtual-timer, INTx-EOI deadlock fix; futex, timed waits and stale events |
| [`eos-base`](https://github.com/E-ForgeDev/eos-base) | redox-os/base | nvmed INTx, pcid `_PRT`, virtio-core INTx; USB hubs, `igcd`; disk cache flush |
| [`eos-relibc`](https://github.com/E-ForgeDev/eos-relibc) | redox-os/relibc | static-TLS layout / TLSDESC / TPOFF fix; fork and exec with threads |
| [`eos-userutils`](https://github.com/E-ForgeDev/eos-userutils) | redox-os/userutils | `eos login:` prompt + first-boot OOBE (R-602) |
| [`eos-bootloader`](https://github.com/E-ForgeDev/eos-bootloader) | redox-os/bootloader | red/black theme + banner |
| [`eos-orbdata`](https://github.com/E-ForgeDev/eos-orbdata) | redox-os/orbdata | greeter, wallpaper, launcher icon |
| [`eos-redoxfs`](https://github.com/E-ForgeDev/eos-redoxfs) | redox-os/redoxfs | hardware AES-XTS (ARMv8 crypto) for FDE; disk flush and group commit |
| [`eos-coreutils`](https://github.com/E-ForgeDev/eos-coreutils) | redox-os/coreutils | `shutdown` syncs the filesystem first |
| [`eos-orbutils`](https://github.com/E-ForgeDev/eos-orbutils) | redox-os/orbutils | Grafit desktop (dock, top bar, wallpaper), `eos-settings`, `orblogin` greeter |
| [`eos-pkgar`](https://github.com/E-ForgeDev/eos-pkgar) | redox-os/pkgar | `read_at` hostile-input panic fix (R-F03) |
| [`eos-pkgutils`](https://github.com/E-ForgeDev/eos-pkgutils) | redox-os/pkgutils | manifest-signature verification (R-703), signed catalog, safe updates — on branch `eos` |
| [`eos-installer`](https://github.com/E-ForgeDev/eos-installer) | redox-os/installer | GUI 0-byte-EFI fix (U-082), `get_target()` (U-085), network pane; shared disk list, `--setup` |

## Vendored mirrors (pure mirrors, unmodified — yet)

The rest of the E-OS boot→desktop OS. Currently plain mirrors of upstream at a
pinned rev; edit any of them the moment you need to, then bump its `rev` pin.

| Mirror | Upstream | Role |
|---|---|---|
| [`eos-orbital`](https://github.com/E-ForgeDev/eos-orbital) | redox-os/orbital | display server |
| [`eos-orbterm`](https://github.com/E-ForgeDev/eos-orbterm) | redox-os/orbterm | terminal |
| [`eos-orbclient`](https://github.com/E-ForgeDev/eos-orbclient) | redox-os/orbclient | orbital client lib |
| [`eos-liborbital`](https://github.com/E-ForgeDev/eos-liborbital) | redox-os/liborbital | orbital C lib |
| [`eos-ion`](https://github.com/E-ForgeDev/eos-ion) | redox-os/ion | default shell |
| [`eos-extrautils`](https://github.com/E-ForgeDev/eos-extrautils) | redox-os/extrautils | extra commands |
| [`eos-netutils`](https://github.com/E-ForgeDev/eos-netutils) | redox-os/netutils | network commands |
| [`eos-netdb`](https://github.com/E-ForgeDev/eos-netdb) | redox-os/netdb | name resolution data |
| [`eos-redoxer`](https://github.com/E-ForgeDev/eos-redoxer) | redox-os/redoxer | build/test helper |
| [`eos-redox-fatfs`](https://github.com/E-ForgeDev/eos-redox-fatfs) | redox-os/redox-fatfs | FAT filesystem |

## Keeping them current

`scripts/sync-forks.sh` reports, for each **pure mirror**, whether ours is
up-to-date / behind / diverged versus upstream; `--push` fast-forwards the
behind ones. After syncing, bump the `rev` pins in the recipes and rebuild.

Programs link `eos-relibc` statically, so a new relibc needs all of them rebuilt. Both build scripts
do this through `scripts/eos-relibc-fresh.sh`; plain `make` does not.
**Every repo in the "Modified forks" table above is excluded from
fast-forwarding** — they carry E-OS commits, so updating them means rebasing our
commits onto new upstream (see [known-issues.md](../reference/known-issues.md), U-033), never
a fast-forward. If you add E-OS commits to a repo listed as a pure mirror, move
its row into the modified table in the same change.

## Why not vendor everything?

The cookbook has ~2000 recipes; only ~70 are Redox-authored, and E-OS ships
~22 of those in the boot→desktop image — that is what we vendor. Mirroring the
~1900 third-party ports (or the Redox dev/test/demo repos we never touch) would
be pure maintenance cost for no benefit: those already build from their own
upstreams and are not part of the OS we control.
