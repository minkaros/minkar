# Decisions

Every decision the project has taken, one line each, newest first, with a link to where
its detail lives: an ADR, a design document or the commit that made it. For anyone who
wants to know why something is the way it is. Last reviewed: 2026-12-09.

A decision of architecture gets an ADR in [ADR/](ADR/) (0001–0009); the others are
recorded here when they are taken. A line that a later one replaces says so.

| Date | Decision | Detail |
| --- | --- | --- |
| 2026-12-09 | kdebug's triage codes and messages are Minkar's own: nothing outside the kernel reads them (no designated app, nothing outside xnu in the tree; `kdebug_triage.h` is installed only as a private header); the rest of kdebug's interface values are measured as numbers only on Minkar's reference build; kdebug's internal names without a source are renamed by a session that has not seen the original, and `KDS_MAX_CPUS` is an internal limit of Minkar's own, not below the test machines' processors (PC 2 has 24 threads), or the measured value if it can be measured from outside | [Licensing.md](Licensing.md) |
| 2026-12-09 | A file without a license header takes its repository's license to be distributed (2026-12-03), but is not a source of values for a rewrite: only its own header counts. Unused files of that kind (dyld's Xcode build scripts, for example) are noted to be removed later | [Licensing.md](Licensing.md) |
| 2026-12-09 | The libsystem_info values whose only origin is the 2026-12-01 incident (`membership.h`, `membershipPriv.h`, `ntsid.h`) are taken again from allowed inputs in a clean-room group, after PS/2, APIC and ACPI: third-party open source (only the project's own files, pinned by commit, license checked file by file), the public documentation of the SID format, or a measurement on Minkar's reference build made with the originals (never the vendor's system), by a program that passes numeric values and does not include the original header. Libinfo-600 is not a source (its four headers are still under the APSL 1.1). A value that matches again keeps its code and gets its source recorded; one with no input stays marked and goes back to the maintainer. The layout of `prdb_property` and `prdb_ent` (`printerdb.h`) is Minkar's own: `prdb_get` and `prdb_getbyname` return NULL, so no binary receives them; if `prdb_*` ever returns data again, the layout becomes interface and needs a source | [Licensing.md](Licensing.md) |
| 2026-12-09 | Interface values are corrected in clean-room groups in this order: IOGraphics (5c), then `kdebug_triage.h` and the triage messages, then xnu's small files (`err_*.sub`, `byte_order.h`, dtrace, stackshot), then devel's kdebug names that came from the 2026-12-01 incident, then PS/2, APIC and ACPI; kdebug stays on `darwin25` until its correction | [Licensing.md](Licensing.md) |
| 2026-12-09 | WebKit's sandbox profiles are not a third-party source for interface values (the vendor's files, even under BSD); the host's Linux headers (GPL-2.0) may be cited for hardware numbers only (ports, commands, registers of PS/2, the 8259 and the I/O APIC), never for code; public datasheets too | [Licensing.md](Licensing.md) |
| 2026-12-09 | Third-party sources without a license (or whose file says it comes from an unlicensed one) and published ioreg dumps are not sources; projects that work on the vendor's binaries count when the cited file is their own and shows no disassembly or copied header; when sources disagree, the clean room chooses from the files and records why | [Licensing.md](Licensing.md) |
| 2026-12-08 | The driver ABI of IOGraphics and IOPCIFamily is Minkar's own: the tree's drivers are built against it, binary drivers made for the reference platform are not promised to load in these families, and it is never restored from the original or a binary of it; each class reserves slots of its own (the writer chooses how many); a driver method comes back only if a kext of the tree or a citable open source driver asks for it | [Licensing.md](Licensing.md#what-the-rewrites-of-iographics-and-iopcifamily-left-out) |
| 2026-12-08 | What the IOGraphics and IOPCIFamily rewrites left out: the display keys valued after their macros are corrected now from cited allowed inputs; PCI state across sleep goes with ACPI S3, hardware gamma with color management; the rest waits for a designated binary, the stub log or the test hardware (Thunderbolt on PC 2's list); low-risk parts stay out; what apps use (six connection selectors, the cursor's shared memory) comes back as noisy stubs | [Licensing.md](Licensing.md#what-the-rewrites-of-iographics-and-iopcifamily-left-out) |
| 2026-12-08 | A value visible from outside its file (an IOKit registry key, a sysctl or notification name, a selector or message number, a trace code, a protocol's string) is interface: it is taken from a cited allowed input (a free release of the same component, third-party open source that uses it, public documentation); when there is none, the writer stops and asks, and never writes a provisional value | [Licensing.md](Licensing.md#how-a-file-goes) |
| 2026-12-08 | The clean-room rewrites of IOGraphics and IOPCIFamily on `darwin25` (5–6 Dec) stay, subject to gate M4, brought forward for these two families (QEMU and PC 1); if M4 fails because of a rewrite, that family's original comes back, listed in `tools/check/apsl1x-allowed.txt`, and the rewrite is set aside. Replaces the decision of 2026-12-02, not recorded here until now, to leave both families untouched for now | [Licensing.md](Licensing.md) |
| 2026-12-08 | `Kernel/xnu/bsd/conf/Makefile.template` stays BSD-2-Clause (accepted on 2026-12-07): of the 465 significant lines it shares with the original, 430 are per-object warning flags generated from a measurement of the compiler's output, so the build fixes them; only the form of those lines was taken from the sibling templates | [Licensing.md](Licensing.md) |
| 2026-12-08 | The build changes of 2026-12-07 are accepted on `darwin25` only, including those that change what the build produces (WPE WebKit without the Web Inspector, no JSCOnly JavaScriptCore, no `libharfbuzz-subset`, BSD's libraries at `-O2`); none goes to `devel` | [ADR 0003](ADR/0003-Kernel-Upgrade.md) |
| 2026-12-08 | One version is maintained: there is no 19.6.x after 19.6.0, and what was planned for 19.6.x moves to 25.x; stage 4 (KX3) makes no Darwin 19 maintenance branch, and the tag `v19.6.0` stays as the reference | [ROADMAP.md](ROADMAP.md#versions) |
| 2026-12-02 | Darwin 25's boot collection is a fileset (option B2): `plktool --fileset` wraps the prelinked kernel in an `MH_FILESET` header with one `LC_FILESET_ENTRY` per kext, linked in place and unslid, and the EFI loader passes it in `boot_args` revision 1; confirmed by the maintainer on 2026-12-03 | [ADR 0003](ADR/0003-Kernel-Upgrade.md#12-kx1-stage-2-checkpoints-4-to-7-2-dec-2026) |
| 2026-12-01 | Until stage 3 moves the userland, Darwin 19's userland runs on the Darwin 25 kernel: it builds with Darwin 19's kernel headers and libsyscall, fetched pinned by `Kernel/xnu-userland/MANIFEST`, with DARWIN_VERSION 19.6.0; block 1 of stage 3 removes it; confirmed by the maintainer on 2026-12-03 | [ADR 0003](ADR/0003-Kernel-Upgrade.md#11-kx1-stage-2-checkpoints-1-to-3-30-nov--1-dec-2026) |
| 2026-12-01 | The vendor compiler's type builtins are replaced by stand-ins in `alloc_util.h` (`0f23994826`), which give up typed allocation's isolation; stage 3's block 4 brings the isolation back or writes down what prevents it and what is lost; confirmed by the maintainer on 2026-12-03 | [ADR 0003](ADR/0003-Kernel-Upgrade.md#11-kx1-stage-2-checkpoints-1-to-3-30-nov--1-dec-2026) |
| 2026-12-02 | A rewrite starts only from public and installed headers, the original's callers, public documentation and its behavior measured from outside; never from dumps of its declarations, its IR or assembly, `strings` on debug binaries or the preprocessed header it replaces. Internal names are the rewriter's own. A file rewritten otherwise is marked as having an incident and rewritten by another session before it enters a published branch | [Licensing.md](Licensing.md#how-a-file-goes) |
| 2026-12-02 | The licensing lane touches on `devel` only what both kernels share (the tree's kexts, the userland, the frameworks); xnu's files are done once, on `darwin25`, after its gate M2; the lane waits while a checkpoint of the kernel move's stage 2 is open | [Licensing.md](Licensing.md#which-branch) |
| 2026-12-02 | `Docs/Licensing.md` has no Spanish copy: only the five entry documents are translated | [CONTRIBUTING.md](CONTRIBUTING.md) |
| 2026-12-01 | AppleI386PCI's AGP driver (AppleI386AGP, two Intel AGP chipsets) leaves the tree | [Licensing.md](Licensing.md) |
| 2026-12-01 | IOATAFamily and AppleIntelPIIXATA leave the tree (IDE/PATA disks; the VMs and PCs use AHCI or NVMe); this replaces the 2026-11-21 decision to keep AppleIntelPIIXATA until KX. The arm64 dtrace script ptrauth_arm64.d leaves too, until arm64 boots | [Licensing.md](Licensing.md) |
| 2026-12-01 | Every file under the APSL 1.0, 1.1 or 1.2 (not free licenses in the FSF's view) is replaced: removed, replaced by free code already published, or rewritten in a clean room as BSD-2-Clause; no new one may enter (the CI checks `tools/check/apsl1x-allowed.txt`, which may only shrink); milestones L0–L6 | [Licensing.md](Licensing.md) |
| 2026-11-30 | R1: the toolchain is minkaros/minkar-toolchain, public; each release is built on the build host (checked with its manifest before it is published) and publishes two archives, the toolchain built (with the part of its host LLVM build that Swift's standard library needs) and its sources at the tag, which the tree builds its own runtimes from; plktool and codesign stay, in `Developer/` | [Structure.md](Structure.md#how-it-was-done) |
| 2026-11-30 | The new kernel's branch is `darwin25`, made from `devel` after R1; `devel` is merged into it, never the other way and never rebased, until KX3 | [CONTRIBUTING.md](CONTRIBUTING.md#the-new-kernels-branch-darwin25) |
| 2026-11-30 | `CpuArch` is the Darwin name of the architecture (`x86_64`, `arm64`), as in a triple; `BuildArch` LLVM's | [Structure.md](Structure.md) |
| 2026-11-30 | Minkar 19.6.0 is tagged `v19.6.0` (the first tag of the repository, and its convention: `v` and the Minkar version) and published as a prerelease with its image | [Releases/19.6.0.md](Releases/19.6.0.md) |
| 2026-11-30 | After the tag `PROD_VERSION` is 19.6.1 on `devel`; `PROD_COMPAT_VERSION` stays 10.15 and `PROD_FAMILY` "Pre Alpha". No 25.x version on `devel` before KX3, only on the new kernel's branch | [ROADMAP.md](ROADMAP.md#versions) |
| 2026-11-29 | Scope frozen for 19.6.0 until it is tagged: only the release's closing steps and fixes for a failing gate or a failing app of set 19 enter `devel`; everything else goes to 19.6.x | [ROADMAP.md](ROADMAP.md#next-steps) |
| 2026-11-29 | Gate BC gets a result above `window`, `works` (the app's menus, one action of its own checked by its effect, a clean quit and a second launch); BC4 requires `works` for the six apps of set 19 | [Compatibility.md](Compatibility.md) |
| 2026-11-29 | Thunderbird leaves the designated apps (and set 19): its own action and its quit did not pass gate BC reliably (Settings' tab not closed by Command-W, still running 30 s after Command-Q); BC4 requires `works` for the five other apps of set 19 (KeepingYouAwake is in 19.6.x) | [Compatibility.md](Compatibility.md) |
| 2026-11-27 | Files' sidebar selection is the controls' blue (#31679e) with white text, in the light and dark appearances | [Atlas.md](Atlas.md) |
| 2026-11-27 | 19.6.0 ships with `ProductFamily` "Pre Alpha" | [ROADMAP.md](ROADMAP.md#next-steps) |
| 2026-11-27 | The boot screen: the loader draws it, the kernel's own bar goes on (`kern.boot_progress`; the window server sets 100); Option held or pressed again for the picker (firmware need not report a key held since power-on); development and test images stay verbose | [ROADMAP.md](ROADMAP.md#phase-6--applications-and-distribution) |
| 2026-11-27 | The graphical boot is part of 19.6.0, in the installed system and the installer; verbose stays optional | [ROADMAP.md](ROADMAP.md#phase-6--applications-and-distribution) |
| 2026-11-27 | Printing over USB (the USB user client, IOUSBLib, CUPS's USB backend) is part of 19.6.0 | [ROADMAP.md](ROADMAP.md#phase-6--applications-and-distribution) |
| 2026-11-26 | Firefox's own sources (MPL) and Mozilla's public symbols may be read to find what it expects of the system; the fixes go into Minkar, Firefox is not patched | [Compatibility.md](Compatibility.md) |
| 2026-11-26 | A graphical boot: a logo and a progress bar, the boot picker only with Option, Command-V for verbose (release: the 2026-11-27 line) | [ROADMAP.md](ROADMAP.md#next-steps) |
| 2026-11-25 | Atlas's look approved: light #ececec and dark #555555 windows, the menu bar #444444, a blue accent, sand folders | [Atlas.md](Atlas.md) |
| 2026-11-25 | The tests on PC 2 and its GPU's clocks move to 19.6.x: PC 2 is the development host | [GPU.md](GPU.md) |
| 2026-11-25 | AU7 (USB Audio Class 2.0) moves to 19.6.x: no USB audio interface to try it on | [ROADMAP.md](ROADMAP.md#audio-and-media) |
| 2026-11-24 | KeepingYouAwake moves to 19.6.x: its updater needs code signatures read (BC2) | [ROADMAP.md](ROADMAP.md#lane-bc--binary-compatibility) |
| 2026-11-24 | gitk and git gui on Tcl/Tk 8.6 (Aqua) with Minkar's own minimal HIToolbox | [ROADMAP.md](ROADMAP.md#phase-6--applications-and-distribution) |
| 2026-11-23 | The system installer: a USB medium straight into the Installer, the whole disk, the running system copied compressed, Setup at the first start | [ROADMAP.md](ROADMAP.md#phase-6--applications-and-distribution) |
| 2026-11-23 | Printing in 19.6.0: cupsd started by launchd, its commands and a Printers pane | [Compatibility.md](Compatibility.md#system-services-minkar-lacks) |
| 2026-11-23 | Commands: `say` on eSpeak NG, `osascript` on Minkar's own AppleScript, `mdfind` without an index, emoji in one color (Noto Emoji); `tmutil` with backups in 19.6.x | [Userland.md](Userland.md) |
| 2026-11-23 | Security's authorization in full: the APSL authd and client, an Authorization Agent, the panes' lock | [ROADMAP.md](ROADMAP.md#phase-6--applications-and-distribution) |
| 2026-11-22 | The menu bar's icons are Lucide's (stroke 2; ISC), pinned by commit and SHA-256, in place of Material Symbols, chosen the same day | [Atlas.md](Atlas.md#1-scope-and-rules) |
| 2026-11-28 | The menu bar's icons are Bootstrap Icons (outline style; MIT), pinned by commit and SHA-256, in place of Lucide's; compared with Ionicons, Phosphor and Lucide; no brand icons | [Atlas.md](Atlas.md#1-scope-and-rules) |
| 2026-11-22 | The menu bar's icons are Google's Material Symbols (Outlined, weight 400, 20 px; Apache-2.0), a second exception to no third-party artwork, pinned by commit and SHA-256; Faience's menu bar group goes | [Atlas.md](Atlas.md#1-scope-and-rules) |
| 2026-11-21 | Platypus and Sloth are pinned to 5.4.1 and 3.4, their last releases with a minimum of 10.15 or lower, so they stay in app set 19 | [tools/symbols/reference-apps.tsv](../tools/symbols/reference-apps.tsv) |
| 2026-11-21 | Only the five entry documents (README, ROADMAP, BUILDING, CONTRIBUTING, Compatibility) have Spanish copies | [CONTRIBUTING.md](CONTRIBUTING.md#language) |
| 2026-11-21 | The browser is Firefox; Shiira was analysed and is not in the plan | `65dab354d6` |
| 2026-11-21 | Gate BC starts each app as the session's user, not as root | [Compatibility.md](Compatibility.md#the-matrix) |
| 2026-11-21 | corecrypto: a clean-room `ccrsa.h`, the GPL-3 headers removed, the unlicensed files replaced, the vendor headers identical to xnu's | [ADR 0003](ADR/0003-Kernel-Upgrade.md#10-new-questions) |
| 2026-11-21 | The APSL 1.1 files stay, listed in `NOTICE`, and are replaced in lane KX; AppleIntelPIIXATA stays until KX | [ADR 0003](ADR/0003-Kernel-Upgrade.md#10-new-questions) |
| 2026-11-21 | `hfs_util` is replaced in KX by the hfs release KX adopts | [ADR 0003](ADR/0003-Kernel-Upgrade.md#10-new-questions) |
| 2026-11-21 | The vendor compiler's type builtins: a header fallback for KX1, then the builtins in the tree's clang, clean room | [ADR 0003](ADR/0003-Kernel-Upgrade.md#10-new-questions) |
| 2026-11-21 | MIG from Darwin 25's published release; for IIG, find where the pre-generated sources came from first | [ADR 0003](ADR/0003-Kernel-Upgrade.md#10-new-questions) |
| 2026-11-21 | The firehose headers move with libdispatch in KX | [ADR 0003](ADR/0003-Kernel-Upgrade.md#10-new-questions) |
| 2026-11-21 | SwiftCrossUI's provenance is enough: its engine is imported in part, without `APITool/` and `Enums.swift` | [SwiftUI.md](SwiftUI.md#4-how-swiftcrossui-comes-in) |
| 2026-11-21 | AppKit's Swift names go into the SDK (apinotes or `NS_SWIFT_NAME`, from the public documentation) | [SwiftUI.md](SwiftUI.md#4-how-swiftcrossui-comes-in) |
| 2026-11-21 | The toolchain's repository is `minkaros/minkar-toolchain`, its artifact on GitHub Releases, for Ubuntu 24.04 x86-64 only | [Structure.md](Structure.md#8-decided-on-2026-11-21) |
| 2026-11-21 | `plktool`, `codesign` and the other system build tools stay in the main repository | [Structure.md](Structure.md#8-decided-on-2026-11-21) |
| 2026-11-21 | The FreeBSD commands built with bmake stay in the tree; R2 converts only projects with their own build system | [Structure.md](Structure.md#8-decided-on-2026-11-21) |
| 2026-11-21 | The committed ncurses build output and the 21 components no Makefile built are removed | [Structure.md](Structure.md#8-decided-on-2026-11-21) |
| 2026-11-21 | System Preferences stays in the core; `Developer/Minkar.sdk`'s copies are generated by the build from R1 | [Structure.md](Structure.md#8-decided-on-2026-11-21) |
| 2026-11-20 | D1: a release is closed by a set of designated apps whose published binaries work, not by "API N complete" | [ROADMAP.md](ROADMAP.md#goal) |
| 2026-11-20 | D2: `ProductVersion` rises when the app set that needs it passes gate BC; noisy stubs cover the `@available` risk | [ADR 0007](ADR/0007-Product-Version.md) |
| 2026-11-20 | D3: 19.6.0 delivers Atlas for daily use, the installer, gate BC, WebKit W0–W5, audio AU1–AU10 and the GPU as planned; A5–A10 move to 19.6.x | [ROADMAP.md](ROADMAP.md#versions) |
| 2026-11-20 | D4: arm64 builds in the CI now; it boots after 19.6.0, on the new kernel, in a virtual machine only | [ROADMAP.md](ROADMAP.md#lane-arm--arm64) |
| 2026-11-20 | D5: Minkar moves to Darwin 25 after 19.6.0 ships; `xnu-12377.121.6`, x86-64 first, never the Kernel Debug Kit | [ADR 0003](ADR/0003-Kernel-Upgrade.md) |
| 2026-11-20 | If Darwin 26 drops x86-64, x86-64 Minkar stays on a Darwin 25 branch | [ADR 0003](ADR/0003-Kernel-Upgrade.md) |
| 2026-11-20 | D7: SwiftUI is Minkar's own public layer on an engine adapted from SwiftCrossUI; OpenSwiftUI, OpenAttributeGraph and Tokamak are not used. Replaces D6 (OpenSwiftUI), taken the same day | [SwiftUI.md](SwiftUI.md) |
| 2026-11-20 | D8: the system's core stays in one repository; R1–R4 move the rest out, none before 19.6.0 | [Structure.md](Structure.md) |
| 2026-11-20 | Phase 7 becomes the lanes BC, ARM, KX and SU; versions 20.0 and 21.0 and milestone M7 no longer exist | [ROADMAP.md](ROADMAP.md#versions) |
| 2026-11-20 | The performance requirement is the gate of a release after 25.x, measured on the new kernel | [GPU.md](GPU.md) |
| 2026-11-20 | At most two active lanes, plus audio and the GPU; a framework or app enters a release only if a designated binary or the stub log asks for it | [ROADMAP.md](ROADMAP.md#principles) |
| 2026-11-20 | The designated apps: app set 19 and the next eleven, downloaded by URL and SHA-256, never committed | [tools/symbols/reference-apps.tsv](../tools/symbols/reference-apps.tsv) |
| 2026-11-17 | The window and text services the system adds to menus (tabs, tiling, restoration, Emoji & Symbols; W0–W3) are part of 19.6.0 | [Atlas.md](Atlas.md) |
| 2026-11-16 | Minkar 19.6.0 installs from its own USB medium with a system installer and a first-start setup | [ROADMAP.md](ROADMAP.md#phase-6--applications-and-distribution) |
| 2026-11-15 | RDNA2's HDMI work goes first, without the PSP; the PSP follows for 60 Hz | [GPU.md](GPU.md#rdna2-pc-1) |
| 2026-11-14 | IOAudioFamily is Minkar's own (BSD-2) with the public API, not a port of the APSL 1.1 family | [ADR 0005](ADR/0005-Audio-And-Media.md) |
| 2026-11-14 | Audio over HDMI and DisplayPort belongs to the display drivers | [GPU.md](GPU.md#rdna2-pc-1) |
| 2026-11-14 | The notification center (N0–N2) comes right after AU3 | [Atlas.md](Atlas.md) |
| 2026-11-13 | The app sandbox is Minkar's own, in phases: SBPL compiled by `libsystem_sandbox`, enforced by the `MinkarSandbox` kext | [ADR 0004](ADR/0004-App-Sandbox.md) |
| 2026-11-13 | Third-party identity and provisioning-profile entitlements let an app start but grant no privilege | `3da59e4afc` |
| 2026-11-11 | The browser is Firefox; Ladybird is dropped | [Atlas.md](Atlas.md) |
| 2026-11-11 | Ruby, Python and Perl ship in the image, fetched pinned and cross-built | [Userland.md](Userland.md) |
| 2026-11-09 | The toolchain moves to `swift-6.4.2-RELEASE` (LLVM 21.1.6): WPE WebKit needs clang 18 or later | [BUILDING.md](BUILDING.md) |
| 2026-11-09 | Audio and media: Minkar's own frameworks, FFmpeg (LGPL) and dav1d; no GTK, Qt or GStreamer | [ADR 0005](ADR/0005-Audio-And-Media.md) |
| 2026-11-09 | Security: Minkar's own subset now; the APSL Security sources later | [ADR 0009](ADR/0009-Security-Framework.md) |
| 2026-11-09 | CF bridge classes: dyld finds in Foundation what binaries import from CoreFoundation (option A) | [ADR 0008](ADR/0008-CF-Bridge-Symbols.md) |
| 2026-11-07 | The RX 6600 comes after GCN 1.0's first steps; its first goal is the native display | [GPU.md](GPU.md#rdna2-pc-1) |
| 2026-11-05 | WebKit is WPE WebKit 2.54 under Minkar's own `WebKit.framework`, required for 19.6.0 | [ADR 0006](ADR/0006-WebKit.md) |
| 2026-11-05 | Atlas: the only proper names are Minkar and Atlas; apps get generic names; the app list | [Atlas.md](Atlas.md#1-scope-and-rules) |
| 2026-11-05 | Atlas's icons are the Faience and Faenza themes (GPL-3), separate data files; no other third-party artwork | [Atlas.md](Atlas.md#1-scope-and-rules) |
| 2026-11-05 | Gate M3's tool set is fixed: seven open source command-line tools | `22a0e67f0d` |
| 2026-11-05 | Menus move into each app; SystemUIServer hosts only the Menu Extras | [Atlas.md](Atlas.md#3-menus) |
| 2026-11-05 | Files is written new; the Dock gets a new core with three parts of the old one ported | [Atlas.md](Atlas.md#4-dock-and-files) |
| 2026-11-04 | The Swift overlays come from the Darwin overlay (Swift 5.4), not `libdispatch/src/swift` | `30f8226a8d` |
| 2026-11-01 | GPU families: GCN 1.0, then RDNA2, then Intel Gen9 | [ADR 0002](ADR/0002-GPU-First-Family.md) |
| 2026-11-01 | Kernel entitlements: a static trust cache and Minkar's own MAC policy kext | [ADR 0001](ADR/0001-Kernel-Entitlements.md) |
| 2026-10-31 | The WindowServer is rewritten (WS0–WS6), following the reference platform's design; every shortcut is listed with the milestone that removes it | [WindowServer.md](WindowServer.md) |
| 2026-10-31 | Each dylib's versions follow the API level `ProductVersion` reports, not the Minkar release | [ADR 0007](ADR/0007-Product-Version.md) |
| 2026-10-30 | "API N" names the public Cocoa API of Darwin N; code uses the version number (10.15, 11.0…) | [ROADMAP.md](ROADMAP.md#goal) |
| 2026-10-30 | The Minkar version follows the Darwin number of its kernel; `ProductVersion` holds the compatibility value | [ADR 0007](ADR/0007-Product-Version.md) |
| 2026-10-30 | APFS, SMB and `fdesctl` are out until after 19.6.0 | [Userland.md](Userland.md) |
| 2026-10-29 | Performance equal to or better than the reference system on the same physical machine | [GPU.md](GPU.md) |
| 2026-10-29 | The GPU is a parallel track; the compositor is designed for the GPU (Vulkan), pixman only for bring-up and VMs | [GPU.md](GPU.md) |
| 2026-10-29 | The CI runs on `main` and by hand | [BUILDING.md](BUILDING.md) |
| 2026-10-26 | Generic Unix commands come from FreeBSD `main`; Darwin's own components stay | [Userland.md](Userland.md#policy) |
| 2026-10-25 | Objective-C runtime objc4; CoreFoundation CF-Lite; Foundation in Objective-C with the `libswiftFoundation` overlay | [ROADMAP.md](ROADMAP.md#architecture) |
| 2026-10-25 | Swift runtime in `/usr/lib/swift`; Combine from OpenCombine | [ROADMAP.md](ROADMAP.md#architecture) |
| 2026-10-25 | `ProductVersion` reports a compatibility value, never the Minkar release; `SYSTEM_VERSION_COMPAT` for old binaries | [ADR 0007](ADR/0007-Product-Version.md) |
| 2026-10-25 | Install names identical to the originals; no changes to public ivar layouts or struct sizes | [ROADMAP.md](ROADMAP.md#lane-bc--binary-compatibility) |
| 2026-10-25 | The window server's first output is the GOP framebuffer; virtio-gpu 2D for VMs; input through IOHIDFamily | [WindowServer.md](WindowServer.md) |
