---
title: Known Issues
status: current
last-reviewed: 2027-01-02
owner: E-ForgeDev
---

# 🐞 Known Issues

Both **aarch64** and **x86_64** boot to userspace (`boot-smoke: PASS`, exit 0, 2026-09-01).
aarch64 was broken for part of August; the cause and the fix are recorded below.
Resolved items are kept below for the record.

---

## `sudo` in a pipe ends with an error

`sudo cat file | less` prints `Bad file number` and stops (measured 2027-01-02, x86_64, COSMIC Terminal).
`sudo` asks for the password on its standard output, which is the pipe here and not the terminal
(`eos-userutils` `src/bin/sudo.rs`, `read_passwd(&mut io::stdout())`). Without the pipe it works.

## "Restart" in E-OS Control does not restart

Read from the source, not measured: `eos-power` writes `reboot` to `/scheme/sys/kstop`, and the kernel
knows `reset`; the installer had the same mistake and got `Invalid argument`. Use `sudo shutdown -r`.

## 🟢 A new file could be overwritten with the contents of a deleted one (FIXED 2027-01-02)

Opening E-OS Guard, closing it and then opening E-OS Notes left `notes.db` with Guard's data in it, and
Notes did not start again. Measured in QEMU x86_64. RedoxFS kept the pages of a memory-mapped file by
node id after the last close. SQLite deletes its shared-memory file on close, the next new file gets
the same id, and its first `fsync` wrote the old pages into it.

**Fix:** the pages of a deleted file are dropped before its id is used again, and `fsync` writes only
ranges that a program still maps (`eos-redoxfs!7`). With the fix the same steps work, and a saved note
is there after Notes is closed and opened.

**What remains:** images built before this fix have the fault, and a file it damaged cannot be repaired.
Not measured on aarch64 or on a real computer.

## 🟢 The installer said "finished" before the disk had stored the system (FIXED 2027-01-02)

The installer never told the disk to empty its write cache: `File::flush` in Rust does nothing. Right
after an installation the disk could hold the bootloader and only a part of the system, and a power cut
or a stick pulled out at that moment would leave it so. Found by reading the code and seen in a trace of
QEMU's NVMe disk: no flush at the end of an installation. No damaged installation was observed.

**Fix:** the installer syncs the disk before it writes the bootloader, and again before it reports that
it is done (`eos-installer!11`, used by the window since `eos-setup!3`). The trace now shows both. The
installer also copies the system with the current `eos-redoxfs`, so the fault above is gone there too.

**What remains:** `redox_installer --skip-partition` still does not sync. Not measured with a power cut,
on aarch64 or on a real computer.

## 🟢 A power cut could make the disk unbootable, because nothing flushed the drive's cache (FIXED in QEMU 2026-12-29, `R-706`)

RedoxFS writes new blocks first and the header that points to them last. That is safe only if the
drive keeps this order. Drives with a write cache may not, unless told to with a flush command, and
E-OS never sent one. In QEMU x86_64, 6 of 6 VMs killed during or right after `pkg update` did not
boot again; the log said `READ_BLOCK: INCORRECT HASH` and `Failed to open RedoxFS`.

**Fix:** the NVMe, AHCI, virtio-blk and USB drivers have a flush operation (`eos-base!34`, `!35`).
RedoxFS uses it before and after it writes a header, and on `fsync` (`eos-redoxfs!5`). While
mounted, several transactions share one header (`eos-redoxfs!6`), and `shutdown` syncs `/` first
(`eos-coreutils!2`). The last two must ship together, or files written right before a shutdown are
lost.

**Measured on an unmodified x86_64 image, QEMU/KVM, qcow2:**

| Test | Result |
|---|---|
| power cut on NVMe, AHCI and virtio-blk while copying, writing with `fsync`, or adding and removing a package | 18 of 18 booted, no damage, every confirmed write kept |
| power cut while writing to a USB disk | 3 of 3 without damage, every confirmed write kept |
| 50 files written right before `shutdown` or `shutdown -r` | all 50 kept, 9 of 9 |

**What remains:**

- A power cut may undo up to about 0.2 s of the newest changes that no program confirmed with
  `fsync`. It never leaves a mix of old and new.
- Not measured on real drives, or on aarch64.
- `usbscsid` does not notice when a USB disk rejects a write, and USB writes are slow: 0.5 MB takes
  about 6 s in QEMU.
- A program that writes to `/scheme/sys/kstop` itself skips the sync that `shutdown` does.

## 🟡 Slint 1.17.1 cannot build for Windows without an implicit feature (OPEN upstream, found 2026-09-03, `PR-008`)

Building any E-OS Slint product for `x86_64-pc-windows-gnu` fails in a dependency, not in our code:

```
error[E0026]: variant `WinitWindowOrNone::HasWindow` does not have a field named `muda_adapter`
   --> i-slint-backend-winit-1.17.1/winitwindowadapter.rs:916:13
    |
916 |             muda_adapter: maybe_muda_adapter,
    |             ^^^^^^^^^^^^ help: `WinitWindowOrNone::HasWindow` has a field named `frame_throttle`
```

**Cause, read in the crate rather than guessed.** In `i-slint-backend-winit` 1.17.1 the field is
declared under `#[cfg(muda)]` (`winitwindowadapter.rs:171`), and `build.rs:15` defines that cfg as
`muda = all(feature = "muda", any(target_os = "windows", target_os = "macos"))`. But the pattern
match at `winitwindowadapter.rs:913` is gated `#[cfg(target_os = "windows")]` **alone**. The two
gates disagree, so on Windows with the feature off the code references a field that does not exist.

**Why the feature is off by default and easy to miss.** `muda` is not listed in `[features]` at all
— it is the *implicit* feature that cargo creates for the optional dependency declared at
`Cargo.toml:239`. Reading `[features]` therefore suggests no such knob exists.

**Consequence:** with `default-features = false` — which every E-OS product uses, because the Redox
target must not pull a windowing backend — `i-slint-backend-winit` 1.17.1 **cannot compile for
Windows at all**. macOS is unaffected: the mismatched match arm is behind `target_os = "windows"`.

**Our workaround**, in each product's `Cargo.toml`:

```toml
[target.'cfg(target_os = "windows")'.dependencies]
i-slint-backend-winit = { version = "1.17", default-features = false, features = ["renderer-software", "muda"], optional = true }
```

Measured after the change: `eos-sheets.exe`, 22 818 304 bytes,
`PE32+ executable (console) x86-64, for MS Windows`, built in 1 m 23 s from macOS via
`cargo zigbuild`.

**Upstream status: not yet reported.** The one-line fix is to gate the match arm
`#[cfg(all(target_os = "windows", muda))]`. Filing it is a public action on someone else's
tracker and belongs to the owner (`CLAUDE.md` §18.7 in spirit: the account is theirs, not the
tool's). This entry is written so the report can be sent without re-deriving anything.

---

## 🟡 Cross-compiling a Slint product to Linux needs `fontconfig-dlopen`, and an emulated container is not an alternative (RESOLVED for us 2026-09-03, `PR-008`)

`cargo zigbuild --target x86_64-unknown-linux-gnu` fails before compiling any of our code:

```
thread 'main' panicked at yeslogic-fontconfig-sys-6.0.1/build.rs:8:48:
called `Result::unwrap()` on an `Err` value: "pkg-config has not been configured to support
cross-compilation. Install a sysroot for the target platform and configure it via
PKG_CONFIG_SYSROOT_DIR and PKG_CONFIG_PATH, or install a cross-compiling wrapper for pkg-config"
```

The dependency arrives through `fontique` ← `i-slint-common` / `parley` ← `i-slint-core`, i.e. from
Slint's font handling, not from anything we wrote.

**The fix is a feature, not a sysroot.** Both `fontique` and `i-slint-common` carry
`fontconfig-dlopen`, which makes `yeslogic-fontconfig-sys` open libfontconfig at **runtime** instead
of linking it at build time. `slint` does not re-export it, so the way to reach it is a direct,
target-scoped, optional dependency on the internal crate, pinned exactly:

```toml
[target.'cfg(target_os = "linux")'.dependencies]
i-slint-common = { version = "=1.17.1", default-features = false, features = ["fontconfig-dlopen"], optional = true }
```

Cargo's feature unification then applies it to the whole graph. The cost is stated rather than
hidden: this pins an *internal* Slint crate by exact version, so a Slint bump has to move both
lines together.

Measured after the change: 17 001 800 bytes,
`ELF 64-bit LSB pie executable, x86-64, dynamically linked, for GNU/Linux, stripped`, 3 m 08 s.

**The obvious alternative was measured and does not work.** Building Linux x86_64 inside an
emulated amd64 container on this Apple-Silicon host dies before it reaches our code — rustc itself
segfaults under qemu-user:

```
qemu: uncaught target signal 11 (Segmentation fault) - core dumped
error: process didn't exit successfully: `.../bin/rustc -vV` (signal: 11, SIGSEGV)
```

An arm64 Linux container runs natively and would give an `aarch64` ELF, which is a different
product, not a substitute. So the zig cross above is the only path that produces the binary most
Linux users can run, and that is why the feature pin is worth its maintenance cost.

---

## ✅ aarch64 stopped booting — LTO merged stack frames past the DXE stack (RESOLVED 2026-09-01, issue #15)

A freshly built aarch64 image does not reach userspace under QEMU `virt`:

```
ConvertPages: failed to find range 140000000 - 140038FFF
Error: Image at 000BFB5D000 start failed: Aborted
```

The bootloader starts, finds RedoxFS and draws its menu, then cannot place the
kernel. `0x140000000` is 5 GiB, and on `virt` RAM starts at 1 GiB, so with the
harness's `-m 2048` the address is far past the end of memory. Raising RAM to
6144 MiB gets past the allocation and into a different failure:
`ESR 0x9600000B` — data abort, access-flag fault at level 3, faulting address
`0x47667A50`, which sits at the stack pointer. Level 3 means a 4 KiB granule,
so those are the firmware's tables, not the bootloader's 1 GiB identity blocks.

**Why this is a regression and not a never-worked.** aarch64 booted to the
greeter repeatedly: `R-401b/c/d` RESOLVED 2026-06-08 (below), `hardware-matrix.md`
verified 2026-06-18, `build-troubleshooting.md` records a boot-smoke PASS on
2026-07-24, and `docs/img/eos-aarch64-live-iso-greeter.png` is a real 800×600
capture of the greeter, added 2026-08-14. Something between mid-August and now
broke it.

**Cause, established 2026-09-01.** Not the allocation at all. The bootloader dies in a
compiler stack probe (`__chkstk`) on the firmware's own DXE stack, before
`ExitBootServices`: `ESR 0x9600000B`, access-flag fault at level 3, `FAR = SP - 0x8000`,
eight probe steps down. `ELR` lands on `ldr xzr, [x17]` at helper+0x10.

`87b214b5` put `lto = true` + `codegen-units = 1` in the bootloader's **workspace-wide**
`[profile.release]`, because the BIOS stage3 is padded to a hard 384 KiB and Ed25519
overflows it without LTO. That reason is real. But the profile is global, so aarch64 got
LTO too — and LTO merges callee frames into their caller, making locals that were live one
at a time live simultaneously:

| | probed frames | total | note |
|---|---|---|---|
| `lto=true` | 12 | 229 808 B | carries a 36 704 B frame absent from every non-LTO build |
| `lto=false` | 15 | 235 456 B | **more** in total, and it boots |

The total is not what matters; the peak on one call path is. QEMU `virt` gives ~124 KiB of
usable DXE stack and the kernel-load path needs ~128 KiB with LTO.

**Fix:** `CARGO_PROFILE_RELEASE_LTO=false` in `mk/aarch64-unknown-uefi.mk` only, so the BIOS
and x86_64 targets keep exactly what they had. Proven with a matched control — same revision,
same `verify-boot`, same key, only the setting differing: the LTO rebuild fails identically at
both 2048 and 6144 MiB; the fix reaches `eos login:` at both.

**This restores a margin, it does not create headroom.** The path needs ~124 KiB of a ~124 KiB
stack. The next frame growth brings it back. A durable answer is either lower stack demand or
the bootloader switching to its own stack before `ExitBootServices`.

**The `ConvertPages` message above is not the failure.** It records a failed `AllocateAddress`
at the PE's preferred ImageBase followed by a successful relocation, and appears on a
*successful* x86_64 boot to `eos login:`. At 2048 MiB the image relocates and still crashes,
at a different address but the same offset into the binary.

**Rejected en route,** so nobody spends the time twice: the harness is not at
fault (unmodified `ci-boot-smoke.sh` reproduces it); the firmware is not at fault
(same firmware, empty disk, zero exceptions); the ESP holds the correct
`BOOTAA64.EFI` (196152 B, read from the FAT directory — grepping the whole image
hits the installer binary in the rootfs and proves nothing).

---

## 🟡 `cosmic-comp` does not run on either arch — the session is orbital (OPEN, recorded 2026-08-15, U-127, R-D12)

Does **not** block anything: E-OS never used it. Recorded here because the docs
repeatedly said "COSMIC desktop", which reads as *the COSMIC compositor session*
and is what `U-127` corrected across the tree.

**What actually runs.** `config/desktop-minimal.toml` starts
`orbital orblogin launcher` — orbital is display server, window manager and
software compositor in one process, with the E-OS DE (`eos-orbutils`: greeter,
launcher, wallpaper, desktop icons) on top. `config/desktop.toml` adds
**COSMIC applications** as clients (`cosmic-edit`, `cosmic-files`, `cosmic-term`,
plus `cosmic-icons` as a theme) — apps, not a compositor.

**Why `cosmic-comp` isn't there.** Its recipe lives under `recipes/wip/` and opens
with `#TODO: performance issues, no keyboard input`; `libinput` is commented out
in its dependencies because Redox has no evdev/udev implementation. The only
config that names it, `config/wayland.toml`, is referenced by no Makefile target,
script or CI job — the default is `CONFIG_NAME?=desktop` and CI pins
`CONFIG_NAME: eos`.

**Consequence for the roadmap.** A COSMIC *session* is not a near-term option, so
anything needing a settings/control surface must target the native E-OS shell
(`R-D01`).

> **Do not read this as "`cosmic-settings` is blocked on `cosmic-comp`" — it is not.**
> `cosmic-settings` is an application; like `cosmic-files`/`cosmic-term` it renders
> in software on orbital (`docs/architecture/desktop-environment.md`). It is deferred for
> an unrelated build-host reason: it pulls `fontconfig` → `host:gperf`, whose redoxer
> host toolchain is published only for `x86_64-linux`, so the aarch64 (Apple Silicon)
> build host gets a 404 (`config/x86_64/eos.toml`, `ROADMAP.md` R-D preamble). It
> builds fine on an x86_64-linux host. Conflating the two is exactly the app-vs-
> compositor error this entry exists to prevent.

---

## 🟡 No audio on the aarch64/QEMU loop — `ihdad` times out on the HDA RIRB (OPEN, 2026-07-23, U-110)

Does **not** block boot — audio is a peripheral — but it means the E-OS Control
**Sound** tab (`R-D07`) cannot have its volume control proven on the dev loop,
and any audio app is silent there.

With a QEMU HDA device present (`-device intel-hda -device hda-duplex`) the audio
stack gets **most** of the way up and then stalls at the codec handshake:

```
PCI 0000:00:04.0 8086:2668 04.03.00.01 4        ← QEMU presents an Intel HDA (ICH6)
pcid-spawner: spawn "/usr/lib/drivers/ihdad"     ← ihdad IS in the aarch64 image; pcid maps it
IHDA pci-0000-00-04.0 on: 0=10040000 IRQ: …      ← controller BAR mapped, IRQ allocated
ihdad::hda::cmdbuff: timeout on RIRB response     ← ⚠ the codec never answers (CORB/RIRB DMA)
ihdad: HDA initialization failed (I/O error); audio unavailable
audiod: No such device → exited without notifying readiness
```

The device **and** the driver are both present — the failure is `ihdad` timing
out on the codec's **RIRB** (Response Input Ring Buffer) after it posts a CORB
command. audiod then can't open `audiohw:` and exits (its `main.rs` opens
`/scheme/audiohw` *before* creating the `audio:` scheme), so `audio:` — and its
`audio:volume` control — never appears.

**Likely cause:** an aarch64-specific **DMA / cache-coherency** issue in the
CORB/RIRB ring setup. `ihdad`'s device comments list QEMU ICH9 (`8086:293E`) as a
tested target and it works on x86 QEMU, so the driver logic is sound; the ring
buffers it hands the controller aren't observed coherently on aarch64 (device-DMA
memory attributes / cache maintenance), so the RIRB write never becomes visible
and the read times out.

**Fix path (dedicated session, a `drivers` fork change):** audit `ihdad`'s
CORB/RIRB allocation for aarch64 — map the ring memory uncached/device (or
maintain caches around the controller's writes) and re-check the RIRB
write-pointer / interrupt path. Until then the Sound tab detects the absent
`audio:` scheme and says so plainly instead of showing a dead slider.

---

## ✅ netsurf-fb crashed at startup on aarch64 — rebuilt as PIE (RESOLVED 2026-07-19, U-103/U-104, R-D06)

`netsurf-fb` was the **only ET_EXEC (non-PIE) dynamic binary** in the image, and
relibc's `ld.so` ET_EXEC support is immature: after the `R-402b` loader fixes
(weak-PLT-to-0 + wrapping `d_val` arithmetic, which un-broke every COSMIC app)
netsurf got **through the loader** but died in a data abort (`ESR 0x92000047` =
write, translation fault L3) at an address **outside its own segments** — a
COPY-relocation interaction unique to an ET_EXEC main against shared libs.

**Fix (`R-D06`):** stop shipping the upstream non-PIE prebuilt and **build netsurf
from source as a PIE** — exactly the "patch the link rule to force `-pie`" path
this issue predicted. Three layers (`U-103` + `U-104`): (1)
`scripts/redoxer-host-stub.sh` unblocks the from-source build (the `host:gperf`
toolchain 404 — `cookbook_redoxer`'s misfired host→host download); (2) a recipe
**CC-wrapper** forces `-fPIC` on every compile and `-pie` on the final link →
`netsurf-fb` is a verified `DYN`/`pie executable`, and since the recipe now
differs from upstream, `--repo-binary` no longer re-downloads the ET_EXEC
prebuilt; (3) the PIE then crashed on first render — a **use-after-munmap of the
800×600×4 window buffer** because a `SDL_RESIZABLE` window makes orbclient
`munmap`+remap it on the first-map resize event → dropping `SDL_RESIZABLE` in
libnsfb keeps the buffer put. **Result (boot + screendump):** netsurf launches,
renders `welcome.html` in full, and (`R-D10`) browses the **live web** — no more
`UNHANDLED EXCEPTION`, no orphaned SDL window. Full write-up:
`docs/architecture/netsurf-pie.md`. Follow-up `R-D09` (resizable window, P3) tracks the
remaining fixed-size limitation.

---

---

## ✅ Upstream-drift: unpinned `redoxfs` aborted every aarch64 boot (RESOLVED 2026-07-10, U-030)

A fresh build shipped **upstream redoxfs 0.9.1 (July HEAD)** — the recipe was
unpinned — while kernel/relibc are the June-pinned E-OS forks. The initfs
`redoxfs` (PID 17) then died **deterministically** at relibc start with `brk #1`
(`ESR_EL1=0xF2000001`, EC=0x3C) before mounting root; boot never reached login.
Reproduced identically under QEMU TCG `cortex-a72` and HVF on Apple M4, `-smp 1`
and `-smp 4`.

**Diagnosis** (disasm of the initfs binary at the fault ELR): the abort is a
shared `brk #1` landing pad in relibc's start path. `verify()` **passed**
(`X0=0` at the fault — the R-401e kernel fix works); the abort came from a later
early-startup check (`cbz x9` with `X9=0` — a NULL out of TCB/TLS setup;
`X8=0x0000800000000000` looks like a pathological computed TLS address). The
July redoxfs binary's TLS/segment layout appears to hit an edge the June
fork relibc/kernel pair mishandles.

**Fix (shipping):** `recipes/core/redoxfs` is **pinned** to `af493b9f` — the rev
the 0.1.0 SBOM records for the boot-validated image. With only that change the
same build boots to `eos login:`.

**Root cause — CONFIRMED 2026-07-10 by the fork rebase (below): relibc ABI
drift, not a TLS-math edge.** Building the July `redoxfs`/`orbital` from source
against the June sysroot relibc fails to link — `undefined reference to
redox_fcntl_v0` — a versioned relibc symbol the July `redox_scheme` needs but the
June relibc does not export. Under `REPO_BINARY` there was no link step, so the
mismatch surfaced only at runtime as the `brk #1` abort. Rebasing the forks onto
July upstream (which provides the symbol) makes the July `redoxfs`/`orbital`
build **and** boot — see the rebase note below.

## 🔬 Fork rebase onto July upstream — validated, staged, blocked on a virtio-INTx deadlock (2026-07-10)

All **four** code forks were rebased onto current `redox-os` mainline and pushed
to `eos-{kernel,base,relibc,userutils}` branch **`eos-july`**. Crucially this was
done as a **full `git rebase --onto`** carrying the *complete* E-OS fork delta —
not just the upstream-ready patch subset in `upstream/`:

| fork | eos-july rev | E-OS commits over July upstream |
|---|---|---|
| kernel | `cb14af3b` | 8 (incl. the virtual-timer fix + R-401b/d/e; the timer fix is **not** in `upstream/`) |
| base | `3e10b86f` | 13 (incl. R-402 virtio-core INTx + virtio-rng + nvmed INTx + a regenerated `Cargo.lock`) |
| relibc | `963b8f91` | 1 (the TLS patch, a one-hunk 3-way merge) |
| userutils | `260d772` | 4 (incl. the `eos login:` prompt) |

### What the rebase proved (three lessons the "quick" patch-only rebase hid)

1. **A fork carries more than its `upstream/` patches.** The first attempt applied
   only the 2 upstreamable base patches and dropped R-402 virtio-core INTx →
   `virtio-core::arch::aarch64::enable_msix` is `unimplemented!()` upstream, so
   `virtio-netd` panicked. Fixed by rebasing the *full* delta.
2. **All code forks must move together.** userutils was left on June →
   `sudo` panicked `Function not implemented` (June userutils vs July relibc ABI).
   Fixed by rebasing userutils too.
3. **The toolchain sysroot relibc must be rebuilt, and `Cargo.lock` regenerated.**
   Otherwise the July userland fails to link (`undefined reference to
   redox_fcntl_v0` — **this is U-030's confirmed root cause: relibc ABI drift**)
   and `driver-graphics` fails to compile (two `redox_syscall` versions, 0.8 vs
   0.9). Both fixed (sysroot rebuild + `cargo generate-lockfile`).

### Two layered deadlocks found and one fixed — the rebase now boots to login

The fully-rebased image builds, links, and boots with **0 unhandled exceptions**;
all drivers initialise. Boot then hit a **kernel-level deadlock** (all CPUs WFI,
QEMU 0% CPU) right after `virtio-rng` seeds. Root-caused to the aarch64 IRQ path:

- **Kernel INTx deadlock — FIXED** (`eos-kernel@bf4b264e`). On aarch64 the kernel
  deferred the GIC **EOI** of a userspace-handled level-triggered INTx to the
  driver's scheme ack. That leaves the interrupt **active** (GIC running priority
  raised) from the moment it fires until the driver acks — blocking every
  equal/lower-priority interrupt, **including the generic-timer PPI**. But the
  driver can't be scheduled to ack without the timer: a circular deadlock. Fix
  (aarch64-only; riscv64 PLIC already EOIs in-handler, x86 unchanged):
  `dtb::irqchip::trigger_virq` now **masks the line + EOIs in-kernel** before
  notifying userspace (priority drops at once, the timer keeps firing, the masked
  line won't re-fire), and the driver's ack **re-enables** the line instead of
  EOIing again. **This is an upstream-worthy fix** — a real mainline aarch64 INTx
  bug. With it, QEMU goes from 0% → ~5% CPU (the timer fires again).

- **Result: the rebased July stack boots to `eos login:`** with **0 exceptions**
  (kernel `bf4b264e`, base `3e10b86f`, relibc `963b8f91`, userutils `260d772`,
  all `eos-july`; redoxfs/orbital/orbutils on July upstream HEAD, **no pins**).
  Verified on the macOS/M4 rig (headless QEMU, serial login prompt).

- **Remaining: a `virtio-rngd`-specific userspace deadlock** (our optional R-402
  entropy driver). With a `virtio-rng` device attached, boot still freezes right
  after `virtio-rngd` seeds `/scheme/rand` — but now at **~5% CPU (timer alive),
  all userspace threads blocked** (a userspace lock/wait deadlock, not the kernel
  one). **Proof it is isolated to `virtio-rngd`:** booting the *same image* with
  **no `virtio-rng` device** reaches `eos login:` cleanly. The seed itself
  succeeds (the first `pull()` gets 32 bytes), so it is a post-seed interaction of
  `virtio-rngd` with the July relibc/redox-rt runtime, not the INTx path.

- **Resolution: `virtio-rngd` dropped from the July line — the rebase now boots
  to the greeter cleanly.** The optional R-402 `virtio-rng` entropy driver was
  reverted on `eos-base@969c64b9` (the kernel's R-401b jitter entropy still seeds
  randd, so there is no zero-seed regression). With it gone the fully-rebased July
  aarch64 image — kernel `bf4b264e`, base `969c64b9`, relibc `963b8f91`, userutils
  `260d772` (all `eos-july`); redoxfs/orbital/orbutils on July upstream HEAD, **no
  pins** — boots to the **graphical E-OS greeter with 0 exceptions and a
  `virtio-rng` device attached** (the exact config that used to deadlock), CPU
  100%+ throughout (no WFI stall). Verified on the macOS/M4 rig.

**Status: PROMOTED.** The July rebase is validated on **both arches** — aarch64
(graphical greeter, 0 exceptions, virtio-rng device attached) and x86_64 (`eos
login:`, 0 exceptions, ahci/nvme up) — and is now what `main` builds: `core/kernel`,
`core/base`, `core/relibc`, `core/userutils` pin the `eos-july` fork branches, and
`redoxfs`/`orbital`/`orbutils` are **unpinned** (back to upstream — all three U-030
workaround pins removed). Follow-ups: root-cause the `virtio-rngd` userspace
deadlock and restore R-402, and submit the upstream MRs (now including the INTx
mask/EOI fix, `kernel/0005`).

**Confirmed follow-up (2026-07-10):** `orbital` (also unpinned upstream, July
HEAD) crashes the same way **with a display attached** (ramfb GUI boot test:
`UNHANDLED EXCEPTION`, desktop never starts, boot falls back to the branded
framebuffer console — which itself renders correctly, `/etc/issue` + `eos
login:`). Fixed the same way: `recipes/gui/orbital` pinned to `3b60d28a` and
`recipes/gui/orbutils` (greeter/launcher, same risk class) to `46b6d063` — the
0.1.0-SBOM revs.

**Systemic note:** any recipe cooked from an *unpinned* upstream source can
drift against the frozen June forks. The core boot-critical set is now pinned
(kernel, base, relibc, bootloader, userutils, orbdata, redoxfs); the long-term
answer is periodic fork rebases onto upstream, not more pins.

---

## ✅ `R-401b / R-401c / R-401d` — aarch64 boot-to-login (RESOLVED 2026-06-08)

E-OS **aarch64** now boots under QEMU `virt` all the way to the graphical E-OS
Crimson desktop (login greeter, wallpaper, taskbar, working USB keyboard).

![E-OS aarch64 desktop](../img/eos-aarch64-desktop.png)

The original report — a `redoxfs` root-mount Data Abort — turned out to be the
**last** symptom of a chain of **four** aarch64 bugs. The earlier diagnosis (an
upstream `redoxfs`/`relibc`/`PAGE_SIZE` memory bug) was **wrong**: `redoxfs` was the
last domino, not the cause. The tell is the serial cascade order — **`randd` crashes
first**, then a flood of `failed to generate random data: ENODEV`, then `nvmed`, then
`redoxfs`.

| # | Bug | Fix |
|---|---|---|
| `R-401b` | `randd` runs `mrs xN, RNDRRS` (FEAT_RNG, ARMv8.5) unconditionally → **UNDEF** on non-FEAT_RNG aarch64 (Cortex-A72/A53, Raspberry Pi, `-cpu cortex-a72`) → kills the `rand:` scheme → every daemon that seeds a HashMap panics `ENODEV` → cascade kills `nvmed` & `redoxfs` (the "Data Abort" in the original report). | **kernel:** trap-and-emulate `RNDR`/`RNDRRS` in the aarch64 synchronous-exception handler. |
| `R-401c` | aarch64 has **no MSI**; `nvmed` falls back to INTx but hard-codes `intx:false`, and the INTx IRQ is only *routed* when Redox boots from a **device tree**, not ACPI. | **base:** `nvmed` runs in INTx mode on non-x86. **Boot:** `-machine virt,acpi=off` forces device-tree boot, so the PCIe interrupt-map exists. |
| `R-401d` | the kernel reserved shared PCIe **INTx** GIC SPIs *exclusively* → `nvmed` failed with `open IRQ: EEXIST`. | **kernel:** allow shared phandle-IRQ opens (`irq_trigger` already fans out to every handle). |

The kernel & base fixes live in the **`E-ForgeDev/eos-kernel`** and
**`E-ForgeDev/eos-base`** forks (the `core/kernel` / `core/base` recipes are pinned
to them, so a fresh clone reproduces). Clean upstream patches + a submission guide
are in [`upstream/`](../../upstream/README.md).

### Running the aarch64 image

```sh
qemu-system-aarch64 -machine virt,acpi=off -cpu cortex-a72 -m 2048 -smp 4 \
  -drive if=pflash,unit=0,file=/usr/share/AAVMF/AAVMF_CODE.fd,readonly=on,format=raw \
  -drive if=pflash,unit=1,file=AAVMF_VARS.fd,format=raw \
  -device ramfb -device qemu-xhci -device usb-kbd -device virtio-rng-pci -display none \
  -drive file=build/aarch64/eos/harddrive.img,if=none,id=disk0,format=raw \
  -device nvme,drive=disk0,serial=eos
```

> ℹ️ **`-machine virt,acpi=off` is no longer required** (as of `R-401f` — pcid now routes PCIe
> INTx from the ACPI `_PRT`). aarch64 boots under **both** ACPI (`-machine virt`) and device tree
> (`-machine virt,acpi=off`); the device-tree path stays the cleaner default. (The wallpaper
> crash once seen under ACPI was the relibc TLS bug below — fixed.) There is
> no KVM for aarch64 on an x86 host, so QEMU runs under TCG and the boot is slow (minutes).

### Remaining minor items (non-blocking)

- `netstack` / `audiod` exit on QEMU `virt` (no virtual net/audio device) — harmless.
- The emulated `RNDR`/`RNDRRS` entropy (R-401b) now folds in real **CPU-execution-timing
  jitter** (CNTVCT deltas across data-dependent work — the jitterentropy technique) on every
  read, a genuine entropy source on real non-FEAT_RNG hardware. It is still not a certified
  TRNG — a hardware RNG remains the ideal long-term source.

---

## ✅ `relibc verify()` — every aarch64 shell/desktop program aborted (RESOLVED 2026-06-08)

An earlier note here called this a "cosmetic, intermittent `/usr/bin/background`
null-deref inside relibc". That was wrong on every count:

- It is a **`brk #1`** — an explicit **abort/trap**, *not* a memory fault. The serial dump
  has `ESR_EL1` `EC=0x3C` ("BRK instruction execution"); the printed `FAR_EL1` is stale
  and irrelevant.
- It is **deterministic**, not intermittent: **every** `fork`+`exec`-spawned program
  aborted — `whoami`, `id`, `ls`, `env`, `background` (16/16). The aarch64 shell could not
  run a single external command. Only long-lived, init/`pcid`-spawned processes (drivers,
  the `ion` shell itself) survive — which is why the desktop still "rendered".
- It happens in **`relibc_start_v1`** (the program entry), *before* `main`.

**Root cause.** `relibc_start_v1` → `relibc_verify_host()` → `Sys::verify()`:

```rust
fn verify() -> bool {
    // SYS_YIELD is a no-op on Redox; the same number is a different, failing syscall
    // on Linux — a heuristic to refuse running a Redox binary on Linux.
    syscall::syscall5(syscall::number::SYS_YIELD, !0, !0, !0, !0, !0).is_ok()
}
```

On aarch64, `verify()`'s `YIELD` returns a stale `-1` (the input `x0`) instead of `0`, so it
concludes "not Redox" and aborts. (The kernel actually computes `0` correctly; the true root
cause — a signal-vs-syscall-return race — is the kernel bug fixed in `R-401e` below.)
Confirmed two ways: NOP-ing the abort
branch in `libc.so` made `whoami`/`ls`/`env` work with zero crashes, and the fault
symbolizes to the exact `brk #1` at `relibc_start_v1+0xf48` (a `handle_alloc_error`/abort
landing pad reached from the `cmn w0,#0x84; b.cs` error check right after the yield `svc`).

**Fix (relibc).** The [`E-ForgeDev/eos-relibc`](https://github.com/E-ForgeDev/eos-relibc)
fork (`eos` @ `beb93474`, recipe pinned) issues the yield for its side effect but does not
treat its unreliable result as fatal on aarch64; **x86_64 keeps the strict check**.
Verified by binary disasm + boot: `whoami`/`uname`/`ls`/`env` all run, zero aborts.
Upstream-ready patch: [`upstream/relibc/`](../../upstream/relibc).

**The real root fix (kernel) — `R-401e`, RESOLVED 2026-06-08.** The relibc change above is a
workaround; the kernel root cause is now fixed. It is *not* a "stale `x0` after `exec`": on
aarch64, `sched_yield` calls `signal_handler` **inside** the `YIELD` syscall, *before* the
SVC handler commits the return to `scratch.x0`, and aarch64 alone uses `scratch.x0` (the
return register) as `sig_archdep_reg()` (x86/x86_64 use the flags register, riscv64 a
temporary). So a signal delivered to a context during its yield saved the stale *input* `x0`
and `sigreturn` restored it over the real return (`0`) — breaking the first
signal-receiving `fork`+`exec` program (`whoami` was hit; init-spawned daemons were not).
The kernel now commits the yield return **before** the signal check (`cfg`-scoped to
aarch64), fixed in [`eos-kernel`](https://github.com/E-ForgeDev/eos-kernel) `@ 97ca1607` and
validated on the **unpatched-relibc** image (`whoami`/`uname`/`ls` run, 0 aborts). With the
kernel fixed, relibc has been **reverted to strict upstream** (`core/relibc` re-pinned to
`@ bcc1a0d4`); the production image was rebuilt with strict upstream relibc on the R-401e
kernel and boots with 0 aborts (disasm confirms the strict `verify()` abort branch is present
in the shipped `libc.so`, so it would abort 16/16 without the kernel fix). R-401e is the
upstream contribution (`upstream/kernel/0003-*`); the relibc workaround patch is retired.

---

## ✅ relibc TLS layout — every thread crashed on exit, BOTH arches (RESOLVED 2026-06-10, R-402a)

The long-deferred "intermittent `/usr/bin/background` null-deref" was root-caused with a
kernel-side fault-map dump: it is a **systemic relibc static-TLS bug** — every thread in a
thread-spawning program crashed **on exit** (`relibc::pthread::exit_current_thread` walking
the `CLEANUP_LL_HEAD` thread-local, which read garbage instead of NULL). ion background jobs
reproduce it deterministically: **5/5 on aarch64, 3/3 on x86_64** (the x86_64 case was
verified **pre-existing on unpatched upstream** relibc — it had simply never been exercised).

Two distinct mechanisms, both masked for most workloads by lucky zeroed memory:

- **aarch64/riscv64:** the linker stored x86-style end-relative `Master::offset`
  (`cum+memsz`) which the non-x86 `copy_masters`/DTV paths consume start-relative — every
  module's TLS image copied where nothing reads it (`.tdata` initializers silently zero) —
  plus the static TLSDESC descriptor missing the 16-byte aarch64 TCB bias (all
  dynamic-object TLS reads shifted −16, boundary variables reading the *neighbouring
  module's* memory), the TPOFF reloc using the x86 negative form, and `__tlsdesc_dynamic`
  subtracting the TCB pointer instead of TP (broken dlopen TLS).
- **x86/x86_64:** the backwards placement used the **raw `p_memsz`** for the
  distance-from-end while the static linker computes local-exec offsets from
  **`align_up(p_memsz, p_align)`** — for `ion` (`memsz 0x2c8`, `align 0x10`) the `.tdata`
  image landed 8 bytes above the local-exec plane, overlaying neighbouring thread-locals
  with shifted initializer bytes; Rust std's thread-dtor list head read a shifted nonzero
  constant and the std dtor walked a garbage list at thread exit (near-null fault at
  `0x70`). The x86 static-TLSDESC descriptor also had a wrong sign (corrected, though no
  current binary emits it).

**Fix:** explicit per-arch offset conventions in the
[`eos-relibc`](https://github.com/E-ForgeDev/eos-relibc) fork, branch `eos-tls` `@ 0d30e9ea`
(one clean commit over upstream `bcc1a0d4`; `core/relibc` re-pinned): x86/x86_64 keep the
backwards layout but with alignment-correct placement and a correctly signed TLSDESC;
aarch64/riscv64 use forward, `p_align`-aligned start-based offsets with the aarch64 TCB bias
in TLSDESC/TPOFF. **Verified:** the ion job repro goes **5/5 → 0 (aarch64)** and
**3/3 → 0 (x86_64)**; full production boots clean on both arches. Upstream has no fix on
`master`; the upstream-ready patch is `upstream/relibc/0001-*` and includes a regression test
(`tests/pthread/tls_initexit.c`) covering both failure modes.

## `R-F08` — Greeter/desktop VT not auto-activated on boot

**Status:** ✅ **RESOLVED `U-078` (2026-07-13)** — booting the aarch64 image now lands directly on the crimson greeter, no `Super+F3` (`assets/screenshots/eos-greeter.png`).

**Actual root cause** (found via a fresh `inputd` serial trace — it corrects the display-handoff hypothesis below): the VT2 activation is the init service `/usr/lib/init.d/30_console` running **`inputd -A 2`** (a CLI that writes a `VtActivate` control event). The installer **concatenates** all `[[files]]` entries with no dedup (`redox_installer::Config::merge` → `self.files.extend(other_files)`), self merged last. `minimal.toml` defines `30_console` **with** `inputd -A 2`; `desktop-minimal.toml` overrides it **without**. But `desktop.toml` includes BOTH `desktop-minimal.toml` AND `server.toml`, and `server.toml` also pulls `minimal.toml` — so in `desktop.toml`'s merge the order is `resolve(desktop-minimal).files ++ resolve(server).files ++ …`, and `server→minimal`'s `inputd -A 2` copy lands **after** desktop-minimal's clean one, winning on disk. At boot: bootlog activates VT1, `20_orbital` activates the greeter's VT3, then the late `30_console` (`requires_weak 10_net.target`) runs `inputd -A 2` → steals to the text console VT2.

**Fix (`U-078`):** `config/{aarch64,x86_64}/eos.toml` — the root config, merged dead-last, so its `[[files]]` win — pin `/usr/lib/init.d/30_console` **without** `inputd -A 2` (keep `nowait getty 2` so VT2 stays reachable via `Super+F2`, and `requires_weak 20_orbital` to order after the greeter). No `inputd`/recipe code change; `inputd` instrumentation reverted. Verified end-to-end: clean image boots straight to the greeter with no key press.

---

**Original diagnosis (superseded — kept for the record):** open, **P1** (first-boot UX; the desktop itself works via `Super+F3`). Root cause was believed to be an inputd/display-handoff activation.

The graphical session starts and renders correctly (`R-F07`); `Super+F3` reaches the crimson greeter, the desktop, and `eos-settings` (`assets/screenshots/`). The defect is only that the framebuffer keeps showing the text console at boot until `Super+F3`.

**Exact VT lifecycle** (from instrumented `inputd`, serial trace):
```
consumer_bootlog VT=1 -> switch_vt->1        (fbbootlogd / boot log)
consumer VT=2 (fbcond), consumer VT=3 (orbital)   [is_none guard: no auto-switch]
CONTROL activate_vt(3) pid=37 -> switch_vt->3     (orbital shows the greeter)
CONTROL activate_vt(2) pid=38 -> switch_vt->2     (VT2 STEALS the display)
```
`inputd` (`drivers/inputd/src/main.rs`) auto-activates only the FIRST VT created (`if active_vt.is_none()`, ~L178); VT1 (bootlog) grabs it. Then two clients call `activate_vt` via the control scheme: orbital (pid 37) activates its VT3 (greeter visible), and **pid 38 activates VT2 and steals focus**. Pid 38 is **`fbcond`** — the framebuffer text console (`00_fbcond.service`, `cmd="fbcond"`, `args=["2"]`, `type={scheme="fbcon"}`). Because it is a lazy `scheme`-type service it spawns *after* orbital, and opening its VT2 display activates VT2 via the same display library orbital uses. **Ruled out:** `getty 2` (removing it did not change the trace), `on_close` (never fired), keyboard. VT switching itself works via `Super+F<n>` (inputd L405: `K_SUPER`+`K_F1..F12`).

**Fix candidates** (need one build+boot cycle to verify): (a) make `fbcond` spawn **eagerly before** `20_orbital` so orbital's activation is the last one to win; (b) make `fbcond` (or the shared display-open path) **not activate** its VT when a higher graphical VT is already active; (c) drop the framebuffer text console for the graphical image variant (VT2 console then only via the serial getty + desktop terminal). **Candidate (a) TESTED 2026-07-13 → FAILED:** making `20_orbital` `requires_weak 00_fbcond.service` did not help — the RF08 trace is unchanged (orbital activates VT3, then the VT2 activator fires *after*). So the VT2 activation is **not** at consumer-open and can't be reordered by spawn order; it happens later (on the earlyfb→real-display **handoff** or on console content). The fix therefore needs a `fbcond` / display-open change to suppress activation when a higher graphical VT is already active (candidate b), or dropping the framebuffer console for the graphical variant (candidate c). **Candidate (c) TESTED 2026-07-13 → FAILED:** disabling `00_fbcond` (no-op oneshot) did not cleanly work — the greeter did not confirm-appear (the crimson poll false-matched the red bootloader menu) and it exposed a `vesad` crash. So (a) [require-fbcond-first] and (c) [drop fbcond] are both out; only **(b)** remains: change `fbcond`/the shared display-open so it does not `activate_vt` when a higher graphical VT is already active. **Separate bug found:** `vesad` (`drivers/graphics/vesad/src/main.rs:64`) parses `/scheme/sys/env` with `line.split_once('=').unwrap()` and panics on any line without `=` — worth a defensive fix regardless of R-F08. **Repro/diagnosis method:** instrument `inputd` `switch_vt`/`consumer`/control-write to append to `/scheme/debug` (serial), since inputd's own `log::debug!` goes only to logd. Capture the window without a mouse: log in on a getty, run `eos-settings &`, then `Super+F3`.
