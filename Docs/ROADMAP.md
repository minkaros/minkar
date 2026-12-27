# Roadmap

What Minkar aims at, how it is measured, what is done and what is open. Last reviewed:
2026-12-12. Spanish copy: [ROADMAP.es.md](ROADMAP.es.md).

The state at a glance is [Progress.md](Progress.md), generated from
`progress/status.toml`; how far each designated app gets is
[Compatibility.md](Compatibility.md); why things are the way they are is
[Decisions.md](Decisions.md).

## Goal

Minkar runs the published binaries of apps made for the reference platform, unmodified
and without recompiling, one API level behind the platform's current one: today the
current level is API 26 (arm64 only), so the target is API 25. Progress is measured by
the designated apps, not by "API N complete": a release closes when its set of designated
apps starts and works from the published binaries (gate BC).

"API N" names the public Cocoa API of Darwin N; it is not the kernel. Code, plists and
availability macros use the version number.

| API | Version in code | Year |
| --- | --- | --- |
| API 19 | 10.15 | 2019 |
| API 20 | 11.0 | 2020 |
| API 21 | 12.0 | 2021 |
| API 22–24 | 13.0 to 15.0 | 2022–2024 |
| API 25 | 26.0 | 2025, the target |
| API 26 | 27.0 | 2026, the reference platform's current level (arm64 only) |

## Versions

The Minkar version follows the Darwin number of its kernel. `ProductVersion` is separate:
it reports the compatibility level, never the Minkar version. Since 14 Dec 2026 it is 26.0
(API 25, one behind the reference platform's current API), by the maintainer's decision; it
was 10.15, and 11.0 earlier that day. It no longer rises by app sets: the designated apps that set
back at 26.0 against 10.15 are recovered one at a time, and `main` does not advance (nor is
25.5.0 published) until gate BC at 26.0 equals or passes the matrix of `a49867a365` (6 apps
working, Cyberduck with a window). Met on 15 Dec 2026: gate BC at 26.0 gives 6 apps working and
Cyberduck with a window, with Firefox and Cyberduck recovered through two API 21 methods of
`NSWorkspace`; `main` advances when the maintainer confirms.

| Minkar | Kernel | What closes it |
| --- | --- | --- |
| 19.6.0 | Darwin 19.6.0 | Gates M5 and M6 (with audio AU1–AU6 and AU8–AU10) and app set 19 green (BC4) |
| 25.x | Darwin 25 | KX2 and KX3: every gate passes on the new kernel; then fixes, MB4, D4, K4, apps A5–A10, audio AU7, the tests on PC 2; `ProductVersion` may rise by app sets |
| Later | Its Darwin | Designated apps, arm64, SwiftUI, performance |

- One version is maintained (decided 8 Dec 2026): there is no 19.6.x after 19.6.0, and what
  was planned for 19.6.x is in 25.x. Darwin 19 is not maintained: its line is the branch
  `darwin19`, frozen, and the tag `v19.6.0` stays as the reference.
- `ProductUserVisibleVersion` shows the release (19.6.0); `sw_vers` prints
  `Minkar 19.6.0 (kernel Darwin 19.6.0)`; `uname -r` stays 19.6.0 on `darwin19`.
- The first two digits of the release are the kernel's Darwin number and the third is
  Minkar's (decided 11 Dec 2026). `devel` is 25.5.0, on Darwin 25.5.0, "Pre Alpha"
  while it is being made; `darwin19` keeps 19.6.1.
- `@available`, `NSProcessInfo` and `LSMinimumSystemVersion` read `ProductVersion`; every
  missing symbol is a noisy stub, so `@available` hides no silent gap.
  `SYSTEM_VERSION_COMPAT` for binaries linked against an older SDK is still to do.
- A gate decides a release, not a date. The performance requirement (equal to or better
  than the reference system on the same physical machine) is the gate of a release after
  25.x, measured on the new kernel.

## Principles

1. **Verifiable gates, bottom-up.** No green boot test, no closed phase.
2. **Published binaries run.** [Compatibility.md](Compatibility.md) and the stub log order the framework work, whatever API level a symbol belongs to.
3. **Noisy stubs.** Every stub logs its first call.
4. **Reuse before writing.** APSL code first, then swift-corelibs, then FreeBSD.
5. **Clean licenses and clean room.** Minkar's own code is BSD-2-Clause or MIT; nobody who has seen the reference platform's closed source contributes code.
6. **Scope frozen per release.** A framework or app enters only if a designated binary or the stub log asks for it; audio and the GPU are exempt.
7. **Limited work in progress.** At most two active lanes, plus audio and the GPU.

## Architecture

- Darwin 25 on `devel` (Darwin 19.6.0 on `darwin19`, frozen); objc4, CF-Lite, Foundation with the `libswiftFoundation` overlay, Swift 6.4.2, Combine from OpenCombine.
- A Cocotron-based AppKit, Minkar's own [window server](WindowServer.md) and desktop, [Atlas](Atlas.md); WPE WebKit under Minkar's own `WebKit.framework`.
- A GPU-first compositor (Vulkan), Mesa, Metal on darling-metal and Indium ([GPU.md](GPU.md)); [SwiftUI](SwiftUI.md) on an engine adapted from SwiftCrossUI.

## Closed phases

| Phase | Gate | Closed by |
| --- | --- | --- |
| 0 — Build, toolchain and CI | M0: CI builds the system and boots it | `05fa75cb65` |
| 1 — Darwin boot | M1: QEMU, PC 1 (SATA, NVMe, SMP) and PC 2 (NVMe, 24 threads) | `9c3dbe9873` |
| 2 — Base userland | M2: launchd as PID 1, DHCP, console and SSH login, name resolution | `71d99e9cdb` |
| 3 — Base frameworks and Swift | M3: seven open source command-line tools pass their tests | `22a0e67f0d` |
| 4 — Graphics and WindowServer | M4: AppKit windows drawn, dragged and typed into, in QEMU and on PC 2 | `9d510ec6c2` |

Left from these phases:

- AMD processors, x2APIC, boot without `pci_keep_console=1`; on PC 1, IPv6 DNS, ACPI S3 and Wi-Fi. System sleep (ACPI S3) is in 25.x: in 19.6.0, Sleep turns the display off and a key turns it on again.
- Noisy stubs everywhere, dyld's shared cache (also the remedy for a regression accepted on 2026-12-18: Foundation re-exports libswiftFoundation, so every process that uses Foundation loads the Swift runtime; [Decisions.md](Decisions.md)), an optimized libSystem; Rainbow's speed test in gate M3.
  - Shared cache, feasibility trial of 2026-12-20 (PureDarwin's `tools/dyld-cache-builder`, commit 6faec70b, nothing integrated; the cache stays off): against Minkar's dyld-1378 it does not build as is (it is written for dyld-1335): the builder's sources were not imported (`cache_builder/`, `mach_o_writer/`, `other-tools/`; 105 files under the APSL 2.0, 4 under the APSL 1.0 that cannot be imported, two of them used by `dyld_shared_cache_util`), Minkar's own `common/Defines.h` configures only dyld and libdyld (the builder's switches, such as `POINTERS_ARE_UNSLID`, are clean-room work), and its host shims lack what dyld-1378 asks for (`dispatch_data_t`, `qsort_b`, volume attributes); 19 of its sources fail. Built as designed, on PureDarwin's dyld-1335, with Minkar's clang 21 (libc++ and lld on the host), it runs and rejects all 264 dylibs of the root (356 MiB; 184 MiB without WebKit's, Perl's and BIND's): libsystem_platform and libobjc have writable segments other than `__DATA` without split-seg v2, libcompiler_rt and BIND's are flat-namespace, 43 (Swift's runtime, Mesa, WebKit's) carry no split-seg info, and the other 725 refusals follow from those through libSystem. Before a cache: link the system's dylibs with split-seg v2 and two-level namespaces; then dyld's cache support (its `Defines.h` says Minkar has none), the kernel's shared region mapping, and the cache's cdhash in the static trust cache, still to check.
- The sandbox's phase 3 (IOKit, mappings, process information, preferences).
- NVMe reads at 1 MB/s in QEMU.

## Open work

### Phase 5 — Atlas desktop

Gate M5: from boot, a graphical session starts, an app opens from the Dock, Files browses
and the resolution changes from System Preferences, in the Atlas visual language. Detail:
[Atlas.md](Atlas.md). Passed on PC 1 on 26 Nov 2026 (the tests' `tools/m5-gate.sh`), and
again on 28 Nov 2026 by the maintainer, with a session, on a system installed from the
release medium (`Minkar-19.6.0.img`, `b57f1c58dc`).

- [x] LoginWindow: Directory Services, the user's Aqua session and its `LaunchAgents`, Lock Screen. `637ca4f310`
- [x] Menus: MB0–MB3 (MB4 in 25.x).
- [x] Dock: D0–D3 (D4 in 25.x).
- [x] Files: K0–K3 (K4 in 25.x).
- [x] System Preferences: the app and its panes, reviewed against the reference (tests `general-pane`, `users-pane`, `network-pane`).
- [x] The Atlas visual language: light and dark appearances, accent and highlight colors; approved 25 Nov 2026. `97657a1692`
- [x] Commands: `lsappinfo`, `mdls`, `mdfind`, `mdutil` (no index), `say` (tests `lsappinfo`, `md-commands`, `say`).

### Phase 6 — Applications and distribution

Gate M6, Minkar 19.6.0: installed on a physical machine from its own USB medium; a DMG
downloaded, mounted and its app run; Atlas complete for daily use (MB2–MB3, D2–D3, K2–K3,
A0–A4, N0–N1, W0–W3); WebKit through W5; audio AU1–AU6 and AU8–AU10; app set 19 green (BC4).
Passed on 29 Nov 2026 with the image of `8de197835c`: on PC 1, Minkar installed from the
release's USB medium (`Minkar-19.6.0.img`) on a disk of its own, Setup made the
administrator, and the installed system has no test account, no root login and no
`/usr/local`; gate M5 and a DMG (the tests' `tools/m5-gate.sh`, `tools/m6-dmg.sh`); in
QEMU, gates M2–M4 and BC, `install-gate.sh`, `check-release.sh` and the full suite.

- [x] DMG: UDIF with ADC, zlib, bzip2, LZFSE and LZMA chunks; `hdiutil convert` and `create`.
- [x] HFS+ compression: read (zlib, LZVN, LZFSE) and written by `ditto --hfsCompression` (test `hfs-compression`).
- [x] hfs's adaptation finished: the sysctl list built once, assertions as the kernel's configuration says. `e0ef2f1168`
- [x] System installer: USB medium, Installer and Setup; installs on PC 1 (24 Nov 2026; test `install-gate.sh`). `4bee1bce14`
- [x] Apps: A0–A4 ([Atlas.md](Atlas.md#5-applications)); A5–A10 in 25.x.
- [x] Commands: gitk and git gui on Tcl/Tk Aqua, `osascript`, `opendiff` (tests `tcltk-git`, `osascript`, `opendiff`); `tmutil` in 25.x.
- [x] Security's authorization: authd, the Authorization Agent, the panes' lock (tests `authorization`, `pane-lock`). `725fc8177d`
- [x] Printing over the network: cupsd, its commands, the Printers pane and the print panel; a network printer prints from PC 1.
- [x] Printing over USB: `IOUSBInterfaceUserClient`, IOUSBLib's plug-in, CUPS's USB backend, a ring per bulk endpoint in the xHCI driver, and the Printers pane's generic PDF models; a laser printer added from the pane prints on PC 1 (28 Nov 2026; tests `usb-apps`, `printers-pane`). `e75ceafe13` `ed2cb97416`
- [x] Graphical boot, installed system and installer: the boot picker with a countdown, a logo and a bar that never stands still, no text over them; verbose with Command-V or from the picker; seen on PC 1 (28 Nov 2026; tests `graphical-boot`, `loader-log`). `7e29e17901` `ee3d0b8e0b` `5e7c18a7b2`

#### WebKit

- [x] W0 — Its 23 dependencies in `/usr/lib` pass their tests on PC 1 (`bmake w0-check`). `8db248db40`
- [x] W1 — JavaScriptCore with its JIT: the twelve JSTests suites pass on PC 1 (`bmake w1-check`; skips in `Tests/W1/skip.txt`). `27a2277e77`
- [x] W2 — WebCore and the processes on a Minkar WPE platform. `5abd93f984`
- [x] W3 — `WKWebView`. `a5d929ebdd`
- [x] W4 — The older `WebView`. `86ed0b5d33`
- [x] W5 — The designated apps' web views, from their published binaries (tests `foundation-w5-apps`, `appkit-w5-apps`). `ac148eb478`

#### Audio and media

Minkar's own frameworks on FFmpeg (LGPL) and dav1d; no GTK, Qt or GStreamer.

- [x] AU1–AU6 — IOAudioFamily and HDA, the audio service and CoreAudio, AudioToolbox, FFmpeg and dav1d, CoreMedia and AVFoundation, WebKit's media. `f39b73ee62`
- [ ] AU7 — USB Audio Class 2.0; in 25.x.
- [x] AU8 — CoreMIDI: midiserver, virtual endpoints between processes, the IAC Driver (test `coremidi`). `22ade151db`
- [x] AU9 — Hosting Audio Units; Accelerate's vDSP, vForce and vImage conversions (test `au-hosting`). `2f42b66c97`
- [x] AU10 — Server plug-ins, aggregate devices, process taps; latency and drift measured on PC 1. `33ad929fb2`

### Lane BC — Binary compatibility

The designated apps' published x86-64 binaries start and work without recompiling; the
apps and how far each gets are in [Compatibility.md](Compatibility.md). Install names,
public ivar layouts and struct sizes stay as on the reference platform.

- [x] BC0 — Gate BC (`bmake bc-check`) in the CI with every designated app. `17505a91f2`
- [x] BC1 — The generated matrix, [Compatibility.md](Compatibility.md).
- [ ] BC2 — Loader cases: chained fixups, `LC_BUILD_VERSION`, universal binaries, embedded frameworks, signatures and hardened runtime, `SYSTEM_VERSION_COMPAT`; partial.
- [ ] BC3 — ABI audit from the type encodings in the apps' binaries, without the vendor's headers.
- [x] BC4 — App set 19 working (`works` in gate BC): TextMate, Platypus, Sloth, Firefox, Hex Fiend (KeepingYouAwake in 25.x; Thunderbird removed from the designated apps on 2026-11-29); `28cdede29a`, again on `8de197835c`.
- [ ] BC5… — One group of designated apps per `ProductVersion` rise.

### Lane ARM — arm64

On the new kernel, in a virtual machine only for now.

- [x] ARM0 — The userland and frameworks compile for arm64 in the CI (about 96 % of the objects); nothing is linked or booted.
- [ ] ARM1 — Darwin 25 boots on arm64 in a VM to gate M2; the boot target is not decided.
- [ ] ARM2 — The desktop on arm64 in QEMU.
- [ ] ARM3 — The designated apps' arm64 binaries start.

### Lane KX — New kernel: Darwin 25

`xnu-12377.121.6`, x86-64 first; detail in [ADR 0003](ADR/0003-Kernel-Upgrade.md). Since
12 Dec 2026 `devel` is on Darwin 25 and Darwin 19's line is `darwin19`, frozen; before that,
Darwin 25 was brought up on a branch named `darwin25` (the entries below use the names of
their day).

- [x] KX0 — ADR 0003 accepted for x86-64, with conditions; a compile-only check of Darwin 25.
- [x] KX1 — Darwin 25 boots in QEMU to gate M2 on a branch; after 19.6.0 ships and after R1.
  Done 2 Dec 2026: the image built from `darwin25` at `8dce76435d` passes gate M2 under TCG
  and KVM, and the system boots on PC 1 with Darwin 19's userland
  ([ADR 0003, sections 11 and 12](ADR/0003-Kernel-Upgrade.md)). Of the three shortcuts
  marked `SHORTCUT(KX1 2.6)`, the legacy `mach_msg` trap is gone (`0a8b9f69d6`: the
  userland's libsyscall is Darwin 25's), and since stage 3, step 9, every task gets Mach
  hardening (`b2f203d2f7`: no exclusion list), `vfork(2)` is gone (`7f03d30fc9`) and every
  platform binary gets platform restrictions (`4bc556614c`): none of the three is left, and sshd
  raises no Mach port guards.
- [x] KX2 — Every gate in QEMU, on PC 1 and on PC 2. Stage 3 moves the userland to
  Darwin 25 first. Blocks 0 and 1 done 10 Dec 2026
  ([ADR 0003, section 13](ADR/0003-Kernel-Upgrade.md)): libsyscall, libplatform,
  libpthread, libmalloc, libdispatch, Libc, the leaves, dyld-1378 without a shared cache,
  objc4-951 and Libsystem-1356 are Darwin 25's; the IPC sweep fixed launchd, liblaunch,
  libxpc, libnotify, syslogd, CoreFoundation's ports, IOKitUser and SystemConfiguration, so
  every task gets Mach hardening and every platform binary platform restrictions. Gate M2
  passes under KVM and TCG, gate M3 too, gate BC as before, and gate M4 in QEMU and on PC 1
  (`86ce7c2867`, `7a84d43a3e`). The code-signing files were rewritten in the clean room
  (10 Dec 2026). Block 4 done 13 Dec 2026: the ADR's shortcuts retired or recorded as
  staying (`d585f5cfa0`, `5e4f2bcb27`, `6d362369ed`, `435504ba73`), System Integrity
  Protection enforced (`0cf145a744`), platform binaries with `CS_KILL` and `CS_HARD`
  (`68f9c60211`), and the kexts, the desktop, the installer and gates M5 and M6 passing in
  QEMU. Block 5 done 14 Dec 2026: gate BC on Darwin 25 reaches as far as 19.6.0's matrix for
  every app, and further for Cyberduck and UTM ([ADR 0003, section 14](ADR/0003-Kernel-Upgrade.md)).
  Block 6: on `a49867a365` gates M2, M3, M4, BC, M5, M6 and the installation pass in QEMU;
  PC 1, installed from the medium of `8562e34206` and updated to `a49867a365`, passes M2, M3,
  M4, M5 and M6's DMG (14 Dec 2026). Closed on 14 Dec 2026 by the maintainer's decision,
  with PC 2's own hardware (GCN 1.0, the BCM57762) untested: the tests meant for PC 2 ran on
  PC 1, and that hardware goes with the tests on PC 2 in 25.x.
- [x] KX3 — `devel` moves to Darwin 25. Done for the branch on 12 Dec 2026: `darwin25` was
  renamed `devel`, and the old `devel` `darwin19`, frozen and not maintained; the tag
  `v19.6.0` stays as the reference. KX2 closed on 14 Dec 2026.
- [ ] The NFS client, which Darwin 25's kernel no longer carries: xnu-12377.121.6 has
  the server only, so `mount_nfs` fails with ENODEV (since the move to Darwin 25; a known
  issue of 25.5.0). Planned for 25.5.x, after checking whether the client is published as a
  project of its own and under which license.
- [ ] The Installer shows each disk's serial number, in its list and in its confirmation,
  so two disks of the same model and size are told apart (two on PC 1); the SATA driver
  publishes the serial number first. Planned for 25.5.x (a known issue of 25.5.0).

### Lane SU — SwiftUI

Detail in [SwiftUI.md](SwiftUI.md).

- [ ] SU0 — The symbol inventory reports what the designated apps import from SwiftUI; in the CI.
- [x] SU0b — SwiftCrossUI's clean-room and license review, approved 2026-11-21.
- [x] SU1 — The design, [SwiftUI.md](SwiftUI.md); approved 2026-12-18.
- [x] SU2 — SwiftCrossUI imported; Minkar's SwiftUI test apps show their windows. Imported in `23bb300b26` (18 Dec 2026, SwiftCrossUI v0.11.0); the test apps' image tests (`swiftui-stacks`, `swiftui-controls`, `swiftui-charts`, `swiftui-engine`, `swiftui-update-cost`) pass on `179a276f72`, in the full image tests on PC 1.
- [ ] SU3 — Every SwiftUI symbol the designated binaries import exists with the same name and layout.
- [x] SU4 — A published binary that links SwiftUI starts (candidate: iTerm2). iTerm2 3.7.8 is `works` in gate BC since `e00e3892ff` (21 Dec 2026) and on `179a276f72` ([Compatibility.md](Compatibility.md)). SU3 is not done: UTM still needs SwiftUI symbols Minkar does not provide.

### Lane R — Structure

The core stays in one repository; the rest leaves it in steps. Detail in
[Structure.md](Structure.md).

- [x] R0 — The inventory and Structure.md (accepted); nothing moves. `697a4f2656` `a3f373ba29`
- [x] R1 — The toolchain to its own repository ([minkaros/minkar-toolchain](https://github.com/minkaros/minkar-toolchain), release 21.1.6-swift6.4.2-1), as a pinned artifact, with AArch64 (30 Nov 2026; [Structure.md](Structure.md#how-it-was-done)). `a4724777a2` `70bcc08709` `02c4588bce` `5cfe359f5b`
- [ ] R2 — BSD's third-party sources as pinned downloads plus patches; 25.x.
- [ ] R3 — The CI publishes each built layer; 25.x, after R1.
- [ ] R4 — Atlas's apps to their own repository, built against the published SDK.

### GPU track

In parallel with everything, feeding the performance requirement. GCN 1.0 (PC 2): G1–G4
done, G5 (Metal) left; its clocks and the tests on PC 2 in 25.x. RDNA2 (PC 1): R0–R2
done, R2b next; R3–R4 give WebRender and the compositor the GPU there. Then Intel Gen9.
Detail in [GPU.md](GPU.md).

## Next steps

19.6.0 shipped, and R1 and KX1 are done. Now, on `devel`, on Darwin 25
([CONTRIBUTING.md](CONTRIBUTING.md#darwin-19s-line-darwin19)):

Stage 3 and KX2 are done (14 Dec 2026); KX3, `devel` on Darwin 25, is done for the branch.

In 25.x, after KX3: the loader's cases (BC2); the apps that set back at `ProductVersion` 26.0
recovered, then VLC, KeepingYouAwake, Cyberduck, VSCodium, Transmission, LibreOffice and IINA,
one per step with gate BC; USB audio (AU7), sleep
(S3), the apps A5–A10, MB4, D4, K4, R2, R3 and the tests on PC 2. The GPU (R2b on PC 1) in
parallel.

## Risks

| Risk | Mitigation |
| --- | --- |
| A small team with many layers open | Gates in order; two lanes plus audio and the GPU; scope frozen per release |
| Few people experienced with XNU | The boot documented step by step; QEMU first |
| CF-Lite predates the APIs the apps use | swift-corelibs CF as reference; bridging tests on every change |
| GPU drivers, the longest block | A parallel track, one family at a time |
| `ProductVersion` raised with the API incomplete | Noisy stubs; gate BC before each rise |
| Designated apps that are not representative | The list reviewed at each rise |
| Unpublished pieces of the new kernel | Listed in ADR 0003; a prototype on a branch |
| Licenses and clean room | A license review on every import; interface values without a source are never invented; the marks, counted by `tools/check/unsourced.py` (not by hand): <!-- unsourced:count:begin -->200 marks in 140 files: 25 Minkar's own, 74 waiting and 101 open (96 distinct values)<!-- unsourced:count:end -->, listed in [Licensing.md](Licensing.md#interface-values-without-a-source) |
