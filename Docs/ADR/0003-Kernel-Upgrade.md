# ADR 0003: Moving the kernel to Darwin 25

Status: **accepted for x86-64**, 2026-11-20, with two conditions:

1. The corecrypto license report (7.6) is resolved by the maintainer before KX1 starts.
   *Met on 2026-11-21 (section 10).*
2. Questions 7.3, 7.4 and 7.10 are closed by KX1's experiments, as section 7 says.

It is milestone KX0 of lane KX in `Docs/ROADMAP.md`, and it changes nothing in the
kernel by itself.

**Frame (decided by the maintainer, 2026-11-20):**

- **Version:** xnu-12377.121.6 (Darwin 25, distribution `macos-265`). Approved.
- **Scope:** the kernel move is defined and validated on x86-64 (QEMU, PC 1 and PC 2).
  It does not depend on arm64.
- **Timing:** KX1 starts after Minkar 19.6.0 is published and after step R1 of the
  project's restructuring (the toolchain as its own artifact, with AArch64 in LLVM;
  [Structure.md](../Structure.md)).
- **Kernel Debug Kit:** never used, neither to build nor as a reference.
- **Version strings:** until KX3, `devel` stays on Darwin 19.6.0 and does not change
  `kern.osrelease`, `uname -r`, `DARWIN_VERSION` or `TARGET_TRIPLE`. The new kernel's
  work lives on its branch, where those values become Darwin 25's. The first release on
  the new kernel is Minkar 25.x; `ProductVersion` is independent of the kernel and
  rises by app sets.

## 1. Context

- Minkar runs on Darwin 19.6.0 (xnu-6153.141.1), x86-64 only. Its goal
  since 2026-11-20 is to run the reference platform's published app
  binaries one API level behind the current one, and to reach arm64
  (decisions D1, D4 and D5).
- Darwin 19's xnu has no arm64 platform that could boot outside the
  vendor's machines, and modern libpthread, libdispatch and dyld expect
  kernel interfaces it lacks. D5 replaces the earlier rule of keeping
  Darwin 19.6.0 for API 20 and API 21.
- Minkar 19.6.0 and its 19.6.x fixes stay on Darwin 19.6.0. The move is
  lane KX: a prototype on a branch (KX1), the whole system (KX2), then
  `devel` on Darwin 25 with Darwin 19 kept on a maintenance branch (KX3,
  Minkar 25.x). Until KX3, new framework and desktop work must build on
  both kernels.
- Clean room (principle 5): only the vendor's published open source
  (`github.com/apple-oss-distributions`) and other open source are read.
  No SDK, Kernel Debug Kit, binary or disassembly.

## 2. The exact version

**xnu-12377.121.6**, the latest published Darwin 25 kernel, listed by the
`distribution-macOS` tag `macos-265` (26.5, 2026-06-17).

How it was checked (2026-11-20):

- `git ls-remote --tags https://github.com/apple-oss-distributions/xnu`
  lists the `xnu-12377.*` series. Each `distribution-macOS` tag from
  `macos-260` to `macos-265` was cloned shallow and its `xnu` gitlink
  resolved to a tag: 26.0 → xnu-12377.1.9, 26.1 → .41.6, 26.2 → .61.12,
  26.3 → .81.4, 26.4 → .101.15, 26.5 → .121.6. `macos-265` is the newest.
- The tree at `xnu-12377.121.6` declares both architectures:
  `osfmk/x86_64` and `osfmk/arm64`; `config/MASTER.x86_64`,
  `MASTER.arm64` and `MASTER.arm64.MacOSX` with their export lists;
  `SUPPORTED_ARCH_CONFIGS := X86_64 X86_64H ARM64` in
  `makedefs/MakeInc.def`.

**What this does not settle for arm64.** The published arm64 side builds
only for the vendor's own SoCs (`T6000` to `T8142`) and `VMAPPLE`; there
is no generic arm64 machine and no QEMU `virt`. For any of those machine
configurations the kernel link force-loads a support library that ships
only in the Kernel Debug Kit, which is closed, and SPTM, TXM and Exclaves
need closed libraries and headers (`sptm/*`, `Tightbeam/*`, `xnuproxy/*`).
The x86-64 build needs none of them. So Darwin 25 can be used as decided
for x86-64 (KX1 to KX3), but booting it on arm64 (ARM1) needs a machine
configuration, a platform expert, an interrupt controller and a pmap mode
of Minkar's own, written from the published tree: see section 8.

## 3. What moves with the kernel

The base Minkar takes from Darwin 19 today, against Darwin 25's
distribution (`macos-265`). Minkar's versions were checked by comparing
its files with each upstream tag.

| Component | In Minkar now | Darwin 25 | License |
| --- | --- | --- | --- |
| xnu (and libsyscall) | xnu-6153.141.1 | xnu-12377.121.6 | APSL-2.0 |
| dyld | dyld-750.6 | dyld-1378 | APSL-2.0 |
| Libc | Libc-1353.100.2 | Libc-1752.120.2 | APSL-2.0, BSD files |
| libplatform | libplatform-220.100.1 | libplatform-375.120.2 | APSL-2.0 |
| libpthread (library and kext) | libpthread-416.100.3 | libpthread-539.100.4 | APSL-2.0 |
| libdispatch | libdispatch-1173.100.2 | libdispatch-1542.100.32 | Apache-2.0 |
| objc4 | objc4-787.1 | objc4-951.7 | APSL-2.0 |
| libmalloc | libmalloc-283.100.6 | libmalloc-812.100.31 | APSL-2.0 |
| Libsystem | Libsystem-1281.100.1 | Libsystem-1356 | APSL-2.0 |
| Libinfo | Libinfo-538 | Libinfo-600 | APSL-2.0 |
| Libnotify | Libnotify-241.100.2 | Libnotify-348.120.4 | APSL-2.0 |
| IOKitUser | IOKitUser-1726.140.1 | IOKitUser-100231.120.3 | APSL-2.0 |
| kext_tools | kext_tools-623.120.1 | kext_tools-779 | APSL-2.0 |
| configd | configd-1061.141.1 | configd-1405.120.5 | APSL-2.0 |
| ICU | ICU 78.3 with the platform's extensions | ICU-76142.5.1.200 | Unicode-3.0 |
| hfs | hfs-556.60.1 (Darwin 20's, adapted) | hfs-715.120.4 | APSL |
| IOPCIFamily | IOPCIFamily-370.141.1 | IOPCIFamily-726.100.6 | APSL-1.1, APSL-2.0 |
| IOHIDFamily | IOHIDFamily-1446.140.2 | IOHIDFamily-2238.120.5 | APSL-2.0 |
| IOGraphics | IOGraphics-576.1 | IOGraphics-600 | APSL-1.1 in most files (`IOGraphicsTypes.h` among them), APSL-2.0 in one; checked file by file by the license headers on 2026-12-08 |
| IOStorageFamily | IOStorageFamily-238.120.1 | IOStorageFamily-337.100.1 | APSL-2.0 |
| IOATAFamily | IOATAFamily-256 | IOATAFamily-264 | APSL-2.0 |
| msdosfs | msdosfs-411.100.3 | msdosfs-788.100.31 | APSL-2.0 |
| AppleFileSystemDriver | AppleFileSystemDriver-23 | AppleFileSystemDriver-31 | APSL-2.0 |
| CommonCrypto | in Libsystem | CommonCrypto-600035 | APSL-2.0 |
| AvailabilityVersions | (generated headers) | AvailabilityVersions-157.2, needed to build xnu | APSL-2.0 |

The license column is per component; a component may mix licenses file by file, as
IOGraphics-600 does. Before a file of a release is used as a free source, its own license
header is checked ([Licensing.md](../Licensing.md#how-a-file-goes)).

**No Darwin 25 version published:**

| Component | In Minkar now | Note |
| --- | --- | --- |
| launchd | launchd-842 | The last published release is launchd-842.92.1 |
| CoreFoundation | CF-Lite, CF-1153.18 extended | The last published release is CF-1153.18 |
| libclosure | not used: `libsystem_blocks` is swift-corelibs' BlocksRuntime (Apache-2.0) | libclosure-96 is published, if wanted |
| libunwind, libc++, compiler-rt | from the toolchain (swiftlang LLVM 21.1.6) | Not published by the vendor; the toolchain keeps providing them |
| corecrypto | PureDarwin's corecrypto | Not published; its license is an open question (7.6) |
| IOUSBFamily, AppleAPIC, IOACPIFamily, AppleI386PCI, AppleIntelPIIXATA, ApplePS2Controller | old releases | Their last published releases; Minkar keeps carrying them |
| IOAudioFamily, IONetworkingFamily, exfat | Minkar's own (BSD-2) | Not affected by the vendor's versions |

## 4. What is missing from the published sources

Found by reading the whole `xnu-12377.121.6` tree and the distribution
list. Each item says what Minkar would have to write.

1. **Kernel collections.** Darwin 25 boots from a fileset kernel
   collection made by `kmutil`, which is not published (nor
   KernelManagement or kernelmanagerd). The x86-64 code still recognizes
   the old non-fileset prelinked kernel, the format Minkar's `plktool`
   writes and its EFI loader loads, but whether it still boots end to end
   is not known. Minkar would write either nothing (if the old format
   boots) or a fileset collection builder, and teach the loader to fill
   `KC_hdrs_vaddr`.
2. **Loading kexts at run time.** `config_kxld` is gone from
   `MASTER.x86_64` (the code is still in `libkern/kxld`). Without it, a
   kext outside the boot collection loads only from an auxiliary
   collection. Minkar would re-enable kxld, if it still builds, or write
   an auxiliary collection builder.
3. **Boot arguments.** `boot_args` version 2 gains revision 1:
   `KC_hdrs_vaddr` and root-hash fields. The EFI loader's structure is
   updated.
4. **Private headers.** Included by files an x86-64 build reaches, and not
   published: `CoreEntitlements/V2` (included by `amfi.h` unconditionally),
   `TrustCache/API.h`, `CodeSignature/Entitlements.h` and
   `image4/dlxk/interface.h`. Minkar would write clean-room headers, and
   the implementations that are called, from the call sites in the
   published tree only.
5. **Entitlements and code signing.** Darwin 25 asks an AMFI interface
   (`amfi_interface_register`, CoreEntitlements) that the closed AMFI kext
   normally provides. Minkar would provide that interface from
   MinkarCodeIntegrity (ADR 0001).
6. **MAC policies.** The policy operations table goes from version 62 to
   93: MinkarCodeIntegrity and MinkarSandbox are ported to it.
7. **corecrypto.** The kernel still links `libcc_kext` and registers a
   crypto function table that changed; corecrypto is not published, so
   Minkar's corecrypto kext is updated to the new table.
8. **Closed kexts at every version**, already replaced on Darwin 19 and
   still to be replaced: the ACPI platform, AppleSMC, AppleKeyStore,
   AppleImage4, AMFI, the sandbox kext, AppleFSCompression and APFS.

## 5. Minkar's kexts

All kexts are prelinked into one kernelcache today (`Kernel/Extensions/
Makefile`, `plktool`). Lines are `wc -l` of each kext's sources (C, C++,
headers, assembly; they include imported code). "Missing symbols" are the
kext's imports that no Darwin 25 export list has (names only, checked
against `config/*.exports` of `xnu-12377.121.6`; layouts are not
checked). "KX1" marks the minimum to reach gate M2 in QEMU.

| Kext | Lines | Depends on | Missing symbols | What changes on Darwin 25 | KX1 |
| --- | ---: | --- | --- | --- | --- |
| IOACPIFamily (with the generic platform) | 144,471 | kpi, IOPCIFamily, AppleAPIC, ApplePS2Controller | 3: `IOInterruptController::_RESERVED*` | Reserved slots of IOInterruptController now used | yes |
| AppleAPIC | 1,549 | kpi | the same 3 | As above | yes |
| IOPCIFamily | 23,592 | kpi | the same 3 | Upstream adds PCIDriverKit and VT-d | yes |
| AppleI386PCI | 1,422 | IOPCIFamily | 0 | — | yes |
| ApplePS2Controller | 3,370 | IOHIDFamily | 0 | — | yes (IOACPIFamily links it) |
| corecrypto | 11,733 | kpi | 0 | The crypto function table | yes |
| pthread | 4,466 | kpi, corecrypto | 0 | Replaced by libpthread-539's kext, with the kernel's shims | yes |
| IOStorageFamily | 22,088 | kpi | 0 | Upstream adds a DriverKit side | yes |
| MinkarAHCIPort | 1,993 | IOStorageFamily, IOPCIFamily | 0 | — | yes |
| MinkarNVMe | 1,283 | IOStorageFamily, IOPCIFamily | 0 | — | for `--disk nvme` |
| hfs | 161,988 | kpi | 2: `nspace_snapshot_event`, `resolve_nspace_item` | The namespace resolver is gone; hfs-715 is published | yes |
| IONetworkingFamily (own) | 4,834 | kpi | 0 | Legacy ifnet KPIs still exported | yes |
| MinkarE1000 | 38,517 | IONetworkingFamily, IOPCIFamily | 0 | — | yes |
| IOHIDFamily | 198,039 | kpi | 0 | Upstream adds HIDDriverKit | yes |
| MinkarCodeIntegrity | 529 | kpi | 0 | MAC table v93, the AMFI interface | yes |
| AppleFileSystemDriver | 565 | IOStorageFamily | 0 | — | open (7.10) |
| MinkarFSCompression | 510 | kpi | 0 | The decmpfs KPI reviewed | open (7.10) |
| MinkarSandbox | 574 | kpi | 0 | MAC table v93 | open (7.10) |
| msdosfs | 37,756 | kpi | 0 | Upstream adds an FSKit module | open (7.10) |
| IOGraphics (IOGOPFramebuffer) | 45,630 | IOPCIFamily | 0 | — | no |
| MinkarVirtio | 2,729 | IOStorageFamily, IONetworkingFamily, IOGOPFramebuffer, IOPCIFamily | 0 | — | no |
| MinkarDRM | 33,808 | IOGOPFramebuffer, IOPCIFamily | 0 | — | no |
| IOATAFamily | 9,776 | kpi | 0 | — | no |
| AppleIntelPIIXATA | 4,585 | IOATAFamily, IOPCIFamily | 0 | — | no |
| exfat (own) | 3,625 | kpi | 0 | — | no |
| MinkarDiskImage | 1,278 | IOStorageFamily | 0 | — | no |
| IOUSBFamily | 8,763 | kpi | 0 | — | no |
| MinkarXHCIPort | 3,675 | IOUSBFamily, IOHIDFamily, IOStorageFamily, IOPCIFamily | 0 | — | no |
| MinkarUSB | 1,566 | IOUSBFamily, IOHIDFamily | 0 | — | no |
| MinkarBGE | 4,999 | IONetworkingFamily, IOPCIFamily | 0 | — | no |
| IOAudioFamily (own) | 1,956 | kpi | 0 | — | no |
| MinkarHDA | 1,737 | IOAudioFamily, IOPCIFamily | 0 | — | no |

The symbol drift is small (8 names, 3 causes). The larger changes are in
layouts and in the loading model: the MAC and crypto tables, the pthread
shims, OSMetaClass's reserved slots, and boot and auxiliary collections
instead of kxld.

## 6. Minkar's patches to the current kernel

`git log -- Kernel/xnu` has 101 commits (2025-11-02 to 2026-11-16). Against
upstream xnu-6153.141.1, 164 files changed and 37 were added; most of the
changed lines are a regenerated `AvailabilityInternal.h`, and the kernel
code changes are a few thousand lines. The EFI loader has 10 patches in
`Image/patches`. By group, with the commits that carry them:

| Group | Commits | On Darwin 25 |
| --- | --- | --- |
| Build on Linux with the tree's toolchain | `88bd140dde`, `6f2bbe85e3`, `4200306f93`, `51cd14312f`, `0d987b5f5c`, `9db0205544`, `3f619c9dfe`, `10f5a67837` | Redone against the new makefiles, not carried line by line |
| Entry from UEFI, long mode | `9b383d1974`, `d21f786ecc`, `88ada6d898` | Carried |
| Prelinked kexts and their start | `15f5d2b8a3`, `be65f9afa3`, `f6dc603d3e`, `5e0658b615`, `476276b734`, `5540b4abf7`, `cd28566bfe`, `2d8de3d75d`, `cd96179c26`, `57c6d5734b`, `b80c77c673` | Depends on the collection format (4.1, 4.2) |
| PC platform and processors (AMD, hybrid CPUs, KVM, MADT, IO-APIC, topology) | `97ceca6300`, `e5e8bdd0b7`, `b75d445e8d`, `8298b20fdf`, `bb0db8f21f`, `5345cde8e2`, `c858199650`, `de2b1998d8`, `4a3ac92b47`, `97e03bd7f0` | Carried, after checking which are already upstream |
| Console (video and serial) | `a547964e38`, `60ae142c5a`, `5550839382`, `288c5dad4f`, `917a98c0c1`, `c0de370b52`, `78a269266b` | Carried |
| BSD and POSIX fixes | `febbeed8ad`, `8cb55a33ea`, `1c82773307`, `b717c9c263`, `854fb2e231`, `19bee3dab6`, `10f482285b`, `efa0bdf1e3`, `2b0e88aef7`, `3035b06ad9`, `788965f768`, `39dcee2291` | Each checked against Darwin 25 first |
| File systems and the root volume | `aa6e66549c`, `54e969ab06` | Carried |
| os_log | `529bae7db4`, `f3de82c1c7`, `0709544df7`, `aca373f14f` | Checked against Darwin 25's logging |
| Code signing and corecrypto | `39e9807e2c`, `e716c9e478`, `82b86ab6a4` | Replaced by 4.4 to 4.7 |
| Names and licenses | `fbe3410dae`, `da1633edf3`, `a0874f9817`, `35a7fe13ec` | Carried |

## 7. Decisions on the open questions

The numbering is that of the proposed version's questions.

1. **arm64 target hardware.** arm64 is not dropped, and the kernel version does not
   change for it, but booting it is outside this ADR and not decided: see section 8.
   ARM0 (compiling only) goes on. Writing an arm64 machine configuration, a pexpert
   platform, an interrupt controller or a pmap mode is not in scope for now, and ARM1
   does not start.
2. **x86-64 after Darwin 25.** Accepted as a consequence, not an open risk: if Darwin 26
   stops publishing x86-64, Minkar's x86-64 PCs stay on a Darwin 25 branch, the last one
   for that architecture. Continuity beyond Darwin 25 depends on arm64.
3. **The old prelinked format.** Not decided on paper: it is KX1's first experiment, to
   boot Darwin 25 with `plktool`'s current output. If it boots, that format stays; if
   not, a fileset kernel collection builder is written and the EFI loader learns to load
   it. Either way the loader moves to revision 1 of `boot_args` (`KC_hdrs_vaddr` and the
   new fields).
4. **kxld.** Minkar prelinks every kext into the kernelcache, so loading at run time is
   needed by no gate. In KX1 and KX2 every kext goes in the boot collection. Turning
   `config_kxld` back on, or building an auxiliary collection, is decided after KX2, and
   only if the need appears.
5. **Missing headers** (CoreEntitlements V2, TrustCache, `CodeSignature/Entitlements.h`,
   image4 dlxk) and the AMFI interface's provider. Clean-room stand-ins are accepted:
   written only from the call sites in the published xnu, under BSD-2-Clause, each with a
   provenance note citing the xnu files its interface was deduced from. No other source.
6. **corecrypto's license.** A priority, independent of the kernel move, because it
   concerns today's public tree. A report on its origin and every file's license is
   written (2026-11-20); corecrypto is not changed, nor moved to Darwin 25's function
   table, until the maintainer decides on it. **KX1 does not start before that.**
7. **hfs's license text.** Each file's header rules. `Kernel/_PROVENANCE` and `NOTICE`
   now say what the headers say (2026-11-20): the kext is APSL 2.0; `hfs_util` and
   `hfs_japanese` are APSL 1.2; hfs's `APPLE_LICENSE` is the APSL 1.2 text, and is not
   touched. The files under an APSL older than 2.0, in hfs and in the old families, are
   listed for the maintainer (section 10).
8. **Stale provenance.** `Libraries/_PROVENANCE` corrected (2026-11-20): dyld-750.6 and
   each component's real Darwin 19 tag.
9. **The userland moves with the kernel.** dyld, libsyscall, Libc, libplatform,
   libpthread (library and kext), libmalloc, libdispatch, objc4, Libinfo, Libnotify,
   IOKitUser, kext_tools and configd move to their Darwin 25 versions together with the
   kernel. launchd-842 and CF-Lite have no Darwin 25 version: they stay and are adapted.
   Checking launchd against Darwin 25's libxpc and boot interfaces is part of KX1.
   libunwind, libc++ and compiler-rt still come from the tree's toolchain.
   *Corrected on 2026-12-06: the kernel does not need IOKitUser, kext_tools or configd to
   move (only IOKitUser's MIG is regenerated); they move when gate BC asks for it. In stage
   3 IOKitUser and configd were rebuilt and audited, not upgraded (section 13).*
10. **Gate M2's minimum.** Determined in KX1 by test boots, taking kexts out one at a
    time. Section 5's "KX1" column is the starting point.
11. **Kernel version policy.** Resolved by the frame above.
12. **Toolchain.** A compile-only check of xnu-12377.121.6's x86-64 tree with the tree's
    clang, outside the tree, is part of KX0: section 9.

When arm64 arrives: clang sets `minos 11.0` on arm64 objects by itself, so dyld and the
load checks must accept it while `ProductVersion` is 10.15.

## 8. arm64 boot target (open)

Not decided, and not part of this ADR's scope. The facts (2026-11-20, from the
published sources only):

- The published arm64 kernel builds only for the vendor's SoCs (`T6000` to `T8142`) and
  `VMAPPLE`. For any of them the link force-loads `lib<machine>.os.<config>.a`, which
  ships only in the closed Kernel Debug Kit; SPTM, TXM and Exclaves need closed libraries
  and headers. There is no generic arm64 machine and no QEMU `virt`.

The two candidates, with no recommendation:

| Candidate | What it needs | Where it runs |
| --- | --- | --- |
| VMAPPLE | Replacing `lib<machine>.os.<config>.a` (Kernel Debug Kit only), a boot loader of Minkar's own; VMAPPLE is not on the list of SoCs with SPTM, so it would use the PPL pmap | Only on a host with the vendor's arm64 processors: not on the build server, not in the CI |
| Minkar's own platform for QEMU `virt` | A new arm64 platform inside XNU (machine configuration, pexpert, interrupt controller, pmap mode) | On the build server and in the CI; depends on nothing closed |

Research to do together with KX1, not now: measure the real size of that library by
linking VMAPPLE's arm64 kernel without it and listing the undefined symbols (from the
published sources only), and find out whether the PPL pmap, or one with no monitor,
works on cores other than the vendor's.

## 9. Toolchain check (KX0)

A compile-only check of xnu-12377.121.6's x86-64 RELEASE kernel with the tree's clang
21.1.6, outside the tree (2026-11-20): Minkar's Linux build-file changes ported to the
new `SETUP/` and `makedefs/` (14 files), `setup` and `exporthdrs` run, then every object
compiled with `gmake -k`. Nothing linked or booted.

- **685 of 1085 objects compile (63 %).** With a stand-in for three builtins of the
  vendor's compiler (wrong semantics on purpose, only to see past them), **1016 (93.6 %)**.

| Component | Objects | Compile | Vendor builtins | Missing headers | Generators | Other |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| osfmk | 369 | 300 | 54 | 15 | — | 0 |
| bsd | 501 | 276 | 198 | 26 | — | 1 |
| libkern | 76 | 53 | 22 | 1 | 1 | 1 |
| iokit | 105 | 25 | 78 | 2 | 22 | 0 |
| pexpert | 10 | 9 | 1 | 0 | — | 0 |
| libsa | 1 | 0 | 1 | 0 | — | 0 |
| security | 23 | 22 | 1 | 0 | — | 0 |

(The generator failures are counted after the stand-in; in the first pass they hide behind
the builtins.)

What fails, and what a full compile needs:

1. **The vendor compiler's type builtins** (355 objects): `__builtin_xnu_type_signature`,
   `__builtin_xnu_type_summary` and `__builtin_xnu_types_compatible`, used by `kalloc.h`
   and `IOLib.h` with no fallback. No vendor-only compiler *option* broke anything on
   x86-64 (bounds safety and pointer authentication are off there).
2. **Headers absent from the published sources** (44 objects): `TrustCache/API.h` (38,
   through `osfmk/vm/pmap_cs.h`, in the VM, the loader and the file systems),
   `CoreEntitlements/V2/API.h` (5), `CodeSignature/Entitlements.h` (1). The clean-room
   stand-ins of 7.5.
3. **Generators:** the tree's MIG does not know `-mach_msg2` (without it osfmk's stubs
   compile, but in the old message format); the tree's IIG passes `.iig` files through
   untranslated (23 objects).
4. **Other** (2 objects): the SDK's `os/firehose_buffer_private.h` is the old one; Darwin
   25's libdispatch has the one xnu needs.

The report, its build-file patch and the per-object results are kept outside the
repository with the lane's other reports. Linking, CTF, the kexts' exports and the DEBUG
and DEVELOPMENT configurations were not checked.

## 10. New questions

Found while writing this version. None is answered here; each has a recommendation.

1. **GPL-3 code in the corecrypto kext.** The corecrypto report found 13 headers identical
   to Darling's corecrypto (GPL-3); one, `ccrsa.h`, is compiled into the kext that ships in
   the image, the other 12 are unused. *Recommendation:* decide it with the corecrypto
   report, before KX1 and independently of it: point the kext at xnu's own published
   `EXTERNAL_HEADERS/corecrypto/ccrsa.h` and remove the unused ones.
2. **APSL 1.1 files built today.** 45 sources under the APSL 1.1, in AppleAPIC,
   AppleI386PCI, AppleIntelPIIXATA, ApplePS2Controller, IOACPIFamily and IOPCIFamily, are
   compiled into the image now; the rule is that the APSL 1.1 does not come into Minkar.
   *Recommendation:* list them as pending replacements; in KX, take IOPCIFamily from
   Darwin 25's release if its files are APSL 2.0 there (not checked yet), and replace the old PC kexts (APIC,
   PCI host, PS/2) with Minkar's own; drop AppleIntelPIIXATA from the image if no supported
   machine needs it.
3. **APSL 1.2 in hfs_util.** `/sbin/hfs.util` is built from two APSL 1.2 files.
   *Recommendation:* replace it with the hfs_util of the hfs release KX adopts, once its
   headers are checked.
4. **The type builtins.** *Recommendation:* for KX1, a fallback in the headers (no typed
   kalloc isolation); then implement the three builtins in the tree's clang, clean room,
   from their uses in the published xnu.
5. **MIG and IIG.** *Recommendation:* take MIG from the published release that knows
   `-mach_msg2` (bootstrap_cmds), if Darwin 25's is published; for IIG, find out where the
   tree's pre-generated DriverKit sources (`10f5a67837`) came from before deciding between
   generated outputs and a clean-room generator.
6. **firehose headers.** *Recommendation:* install Darwin 25's libdispatch firehose headers
   in the SDK when libdispatch moves (7.9).

**Decided by the maintainer on 2026-11-21:**

1. corecrypto: a clean-room `ccrsa.h` and the 13 GPL-3 headers removed (`433d7cc1ee`);
   the fourteen files without a license grant replaced by Minkar's own digests and AES,
   and the kext's vendor headers made identical to xnu's published ones again
   (`d21db0b446`, `cd552fcb3a`). This meets condition 1 of this ADR.
2. The APSL 1.1 files stay for now, listed in `NOTICE`, and are replaced in KX
   (IOPCIFamily from Darwin 25 if it is APSL 2.0 there; the APIC, PCI host and PS/2
   kexts by Minkar's own). AppleIntelPIIXATA stays until KX.
3. `hfs_util` is replaced in KX by the hfs release KX adopts.
4. A fallback in the headers for KX1, then the three builtins in the tree's clang,
   clean room.
5. MIG from Darwin 25's published release; for IIG, first find where the tree's
   pre-generated DriverKit sources (`10f5a67837`) came from.
6. The firehose headers move with libdispatch in KX.

## 11. KX1, stage 2: checkpoints 1 to 3 (30 Nov – 1 Dec 2026)

The work ran on `darwin25` from 30 Nov 21:26 to 1 Dec 07:12 without stopping at checkpoints
2 and 3; this section is that report, given afterwards. Checkpoints 4 to 7 have not started:
Darwin 25 does not boot yet.

**2.1 Sources.** From distribution-macOS macos-265: `xnu-12377.121.6` (`fd37d24615`),
AvailabilityVersions-157.2's header templates (`7feb0b9602`; the vendor's generator and its
data carry no license and stay out), libpthread-539.100.4's kext sources (`9cdd1dbf3f`,
`0715ce239d`), hfs-715.120.4's kext (`2d81ced80d`), libdispatch-1542.100.32's kernel
firehose header and sources (`c2ee2377db`, `3b81b9156e`), MIG from bootstrap_cmds-138 (in
the toolchain). Licenses were read from every file's header. xnu-12377 has 26 files under
the APSL 1.1: the four for arm64 and the code signing monitors (`ppl.c`, `txm.c`,
`platform_error_handler.c/.h`) were left out; the other 22 came in as transitional, listed in
NOTICE, by the maintainer's decision of 30 Nov (this departs from the stage's rule that no
APSL 1.1 file enters). With the trees around them, 52 files under the APSL 1.x entered with
xnu-12377 (`tools/check/apsl1x-allowed.txt`). IOPCIFamily-726 (17 files under the APSL 1.1) is
not adopted. Without a published release: the TrustCache, CoreEntitlements V2,
CodeSignature and image4 headers, AMFI, and the vendor's iig.

**2.2 The kernel builds on Linux.** Minkar's Linux build changes redone against Darwin 25's
SETUP/ and makedefs/ (`b2d73eef62`); libkxld and libkmod (`89f2d9c8bf`); xnu driven from the
tree with the toolchain's iig (`3b81b9156e`); stand-ins for the vendor compiler's type
builtins in `alloc_util.h`, which give up typed allocation's isolation (`0f23994826`); the
kernel's own headers root, KERNEL_SDKROOT, and the link (`0dbf39667b`); the kexts built
against it (`846105b9ea`, `19e6534ad6`, `17da25c87d`); the kernel's CTF in version 4
(`1871c46813`). `-fbounds-safety` stays off, as makedefs does on x86-64. Result: the 1087
objects compile and the kernel links. iig: the tree's pre-generated DriverKit sources came
from the vendor's closed iig (their header names it); they are gone, and the toolchain has a
new generator written in a clean room (minkar-toolchain `7760d7f106`, its decisions in
`iig/DESIGN.md`). MIG: bootstrap_cmds-138's migcom, which knows `-mach_msg2` (minkar-toolchain
`0165d00b16`). Both are in toolchain release `21.1.6-swift6.4.2-2`, not yet published
(`f629e58468`, `d03e47c572`).

The userland stays on Darwin 19 while the kernel is Darwin 25 (`b9d67d3deb`): it builds with
Darwin 19's kernel headers and libsyscall, fetched with a sparse clone of `devel` pinned by
commit (`Kernel/xnu-userland/MANIFEST`, `bfe58bc756`), as old binaries run on a newer
kernel; DARWIN_VERSION stays 19.6.0 for it.

**2.3 What is not published.** Written from the call sites of xnu-12377.121.6 only, each with
a note naming its sources (`431dcb07d8`): `<TrustCache/API.h>` (from `libkern/amfi/amfi.h`,
`bsd/kern/kern_trustcache.c`, `bsd/sys/trust_caches.h`, `bsd/vm/vm_unix.c`,
`osfmk/vm/pmap_cs.h`), `<CoreEntitlements/V2/API.h>` and `V2/Kernel.h` (from `amfi.h`,
`pmap_cs.h`, `kern_codesigning.c`, `ubc_subr.c`, `code_signing.h` and arm64's `pmap.c`) and
`<CodeSignature/Entitlements.h>` (the constants `kern_exec.c` and `necp_client.c` use). Their
enumerations' values and layouts are Minkar's. The AMFI and image4 interfaces are in
MinkarCodeIntegrity (`8a200a1fc4`), each entry from its callers, cited in
`AMFIInterface.cpp`; noisy stubs, logged once: DER-only entitlements, XML to DER, image4
trust caches, the monitor paths, legacy profile exemptions, UDID, `query_context_to_object`;
`OSEntitlements_query` and the CoreEntitlements table stay NULL (only arm64's monitor calls
them). corecrypto fills Darwin 25's `struct crypto_functions` (`b9be7d0fb9`): random
generators added (xoshiro256** per CPU, seeded from the kext's PRNG), digests by algorithm;
HMAC stays a noisy stub. Several of these call sites are files under the APSL 1.1; reading
them as callers is allowed, but whoever read them does not rewrite them (Licensing.md).

**After checkpoint 3**, on 1 Dec, xnu's files under the APSL 1.x were rewritten on a local
branch before this branch's gate M2. They are kept aside, not published
(`darwin25-l3-early`), until M2 passes and each file's audit is closed (Licensing.md).

## 12. KX1, stage 2: checkpoints 4 to 7 (2 Dec 2026)

**2.4 The boot collection (option B2).** Darwin 25 on x86-64 takes its kexts only from a
kernel collection in the fileset format. `plktool --fileset` wraps the prelinked kernel in
an `MH_FILESET` header with one `LC_FILESET_ENTRY` per kext, linked in place and unslid, so
no chained fixups are needed (`9e77bf9033`); the loader accepts it and passes its header in
`boot_args` revision 1 (efiloader patches 0013 and 0014, `8f7d472178`, `9e77bf9033`). The
x86 platform port and the kexts were carried (`3439b4a12d`, `1f881f46a5`), and the boot
fixed in corecrypto's PRNG table, the commpage and the security extensions' filter
(`44d76c00da`, `916a9f5483`, `9820909db1`). The 31 kexts start and the HFS+ root mounts.

**2.5 Minkar's kernel commits.** The 116 commits of `devel` on `Kernel/xnu` were sorted one
by one (a table outside the tree): 28 carried, 28 for stage 3, 22 redone in 2.2, 8 not carried
for licensing (xnu is rewritten after M2), 8 that belong to the userland, 6 whose files Darwin
25 no longer has, 6 without code lines, 5 already in Darwin 25, 3 not needed (the boot shows
it), 2 not applicable. The 13 marked for M2 were carried or set aside in `67801fd44a`.

**2.6 Darwin 19's userland on Darwin 25.** `vfork(2)` is back as CONFIG_VFORK, run as
`fork(2)` (`e7fd7e606c`). Three shortcuts, marked `SHORTCUT(KX1 2.6)` and taken when the
userland moves to Darwin 25: the legacy `mach_msg` trap is allowed, every task is opted
out of Mach hardening, and no binary gets platform restrictions (`e7fd7e606c`). The first
went with Darwin 25's libsyscall (`0a8b9f69d6`). In stage 3, step 9, the opt-out became a
list of platform binaries (`4798d875ce`), emptied as launchd, launchctl, kextstart, syslogd
and cupsd were fixed (`a17e1d6271`, `7b99c2981e`) and then removed (`b2f203d2f7`): every
task gets Mach hardening. `vfork(2)` went too (`7f03d30fc9`): launchd and launchctl no
longer call `vfork()`, Libc's `vfork()` is `fork()`, and trap 66 is `nosys` as upstream.
Platform restrictions came back last (`4bc556614c`), once the guards they make fatal were
fixed where they were raised: libxpc and libsystem_asl forgot the parent's ports in a forked
child (`256e3e15ff`, `fade237115`), and so does LaunchServices' session (`84a1419bc7`);
pboard and iosurfaced no longer free a request's out-of-line bytes that MIG frees
(`1d3db6cbd3`, `a8b57ce9e4`). Every platform binary gets restrictions level 3, so its Mach
port and virtual-memory guards are fatal, and no `SHORTCUT(KX1 2.6)` is left. Under KVM
the TSC is measured against the PIT under any hypervisor, and machine lockdown waits until
every processor has started (`7048bfee3a`). kextstart's boot message does on Minkar what
kernelmanagerd does in Darwin 25, and `kern.console_quiet` came from `devel`
(`8dce76435d`). In QEMU, with xHCI, HID, HDA, E1000 and AHCI, and on PC 1 (i7-7700, 8
threads), the kexts loaded and the drivers started match `devel`'s one for one; Darwin 25
adds `com.apple.kpi.kcov` and `IOSystemStateNotification`. The desktop comes up.

**2.7 Gate M2.** The image built whole from `darwin25` at `8dce76435d` passes `boottest
GATE=M2` (17 of 17 markers) under TCG with 2 processors and under KVM with 4. Open, not
blocking: E1000 gets no interrupts under TCG and polls (not under KVM). The Mach port guards
that sshd's children raised are gone since stage 3, step 9 (`256e3e15ff`).

## 13. Stage 3, blocks 0 and 1: the userland on Darwin 25 (3–10 Dec 2026)

Stage 3 moves the userland of `darwin25` from Darwin 19 to Darwin 25. Block 0 took stock of
what stage 2 left: the noisy stubs it added and an inventory of every shortcut and security
relaxation (kept outside the tree; what is still open is at the end of this section).
Block 1 moved the components one at a time: each imported unmodified with its provenance,
then Minkar's changes carried, built against Darwin 25's headers, and gate M2 after each.

**Steps 0 to 8: the components.**

| Step | What | Commits |
| --- | --- | --- |
| 0 | Minkar's own expander for AvailabilityVersions' templates (`VersionMap.h`, `dyld_version_defines.h`); Darwin 25's `SPI_` availability macros in the SDK | `371abbd5ce`, `027fdce354` |
| 1a | Darwin 25's libsyscall, on `mach_msg2`; the legacy `mach_msg` trap refused again, as in Darwin 25 (shortcut #3 of 2.6 gone) | `e13ded52be`, `d4ac92095b`, `0a8b9f69d6` |
| 2 | libplatform-375 and libpthread-539, together; `XNU_USERLAND_PTHREAD` gone | `fab269766a`, `25db5cf9e3`, `bc93cfad1b`, `9e8b918291`, `7465c59d3d` |
| 3 | libmalloc-812 | `2667a7be14`, `d656858308` |
| 4 | libdispatch-1542 | `aa70cefca8`, `3c7eb16a55` |
| 5 | Libc-1752 and libdarwin; the SDK takes Darwin 25's headers and Darwin 19's xnu (`Kernel/xnu-userland`) is retired | `93d8d92005`, `f2515bab5c`, `0ff1120ba6`, `2f56eafeaf` |
| 6 | The leaves: removefile-85, copyfile-240, syslog-406's libsystem_asl, Libnotify-348, `os_map`/`os_set` from Libc-1752, Libinfo-600's APSL 2.0 lookup files (Minkar's substitutes stay for its APSL 1.x parts), libresolv-96 | `0be712fc00`, `33f01854f3`, `cb83da4913`, `7b9c7dac84`, `e23d302f43`, `f89dc155bd`, `67b6fb4317`, `7394776c9b`, `68928fa99c`, `9468903d64`, `4f1d194912`, `0e59ccbc89`, `6cc9a36bdd` |
| 7a | dyld-1378 without a shared cache (option (c)); Minkar's changes carried: `_availability_version_check`, `_dyld_is_objc_constant`, the symbols moved from CoreFoundation and Foundation, standard descriptors for a process started without them | `25878fd44d`, `36fafb0119`, `d50146f3b9`, `c1e90cbb03`, `f289ff51eb`, `3ccea36bc9` |
| 7b | objc4-951; libdyld's transitional bridge for objc4-787 removed | `5119e04f53`, `d0841459b1`, `abd746f2cb` |
| 8 | Libsystem-1356; libSystem's current version is 1356 | `c94ac8e347`, `5f7b0634fb`, `e408ff45af`, `d8f14cc890` |

Found on the way and fixed: libdyld's remote introspection crashed without
`Dyld.framework`, which Minkar does not have (`57e610a373`); `leaks` missed blocks whose
pointers carry objc4-951's flags in their top byte (`2e235bd310`); `sample` lists dyld among
the images (`4df1f0545b`).

**Step 9: the IPC sweep.** Every component that moves Mach ports was made to work under
Darwin 25's Mach hardening and platform restrictions, and the two kernel shortcuts that
switched them off were removed.

| Sub | What | Commits |
| --- | --- | --- |
| 9a | liblaunch and libxpc in `NOTICE` and `_PROVENANCE`; a platform helper for the hardening test (`Kernel/tests/mach-hardening`, in the trust cache) | `6a9dbed716`, `8db978fe27`, `c707afbf7e` |
| 9b | `Libraries/Libsystem/private` (Darwin 19's private headers) gone: 38 Makefiles take Darwin 25's; objects compared before and after, code and data identical | `752bbd72a6` … `681cc771b0` |
| 9c | A census, not committed: a kernel that logs instead of raising the hardening guards, through the base tests and the full suite. It gave the first list (launchd, launchctl, kextstart, syslogd, cupsd) and the sites to fix | — |
| 9d | The global opt-out became a list of platform binaries, matched by the signing identifier of the code directory the trust cache names; third-party apps hardened from here on, as on the reference system | `78f605e75e`, `4798d875ce`, `ac6ae20565` |
| 9e | `job.defs` moves lists of ports without out-of-line port arrays, both sides at once; launchctl, kextstart, syslogd and cupsd leave the list | `19f8319b43`, `a17e1d6271` |
| 9f | launchd: forwarded requests get their reply through a proxy port, exception ports with `EXCEPTION_STATE_IDENTITY_PROTECTED`, no `vfork()`; launchd leaves the list, which is empty | `bd92cc1738`, `6118df9e3f`, `efd04139ca`, `7b99c2981e`, `91b7c62c39` |
| 9g | libxpc: rights released once and by their type; a forked child forgets its parent's rights; `xpc_copy_entitlement_for_token` reads the kernel's entitlements | `3c22fd12fe`, `256e3e15ff`, `a9b0cb0cbd` |
| 9h | libnotify (entitlements, rights, fork), syslogd and libsystem_asl (a failed `create_aux_link`, a dead task's session, the message tracer pipe after fork) | `de5d8096d5`, `6b028a4b2c`, `5f8cfa1a5a`, `00f4dcc194`, `fade237115` |
| 9i | CFMessagePort, CFRunLoop, IOKitUser's `IOMIGMachPort`, SystemConfiguration (a dead server's notification port, `SCDynamicStoreNotifyWait`, the per-thread session after fork); IOKitUser and configd keep their versions | `ff9ccbb3d6`, `eb01e5a8ae`, `1f1c5c6e8a`, `2c4b541468`, `db7ab584f4`, `3d474b923b`, `2574436cd9`, `b66b6ea772` |
| 9j | The exclusion list and its `SHORTCUT(KX1 2.6)` removed; `CONFIG_VFORK`, libsystem_kernel's `vfork.c` and `___vfork` removed (Libc-1752's `vfork()` is `fork()`; nothing imports `___vfork`) | `b2f203d2f7`, `7f03d30fc9`, `723156f72d` |
| 9k | pboard and iosurfaced no longer free a request's out-of-line bytes that MIG frees; LaunchServices' session forgotten after fork; platform restrictions for platform binaries (`kern_exec.c` identical to the import) | `1d3db6cbd3`, `a8b57ce9e4`, `84a1419bc7`, `4bc556614c`, `86ce7c2867` |

**The Mach-hardening exception list.** It existed from 9d to 9j: five platform binaries in
9d, four left it in 9e, launchd in 9f, and the empty table, its lookup and its comment were
removed in 9j (`b2f203d2f7`). No task is opted out of Mach hardening, and every platform
binary gets platform restrictions level 3 (`4bc556614c`), so its port and virtual-memory
guards are fatal. With 9k's image (`86ce7c2867`) the only guards in a full run of the tests
are the intended ones of the tests `mach-hardening` and `mach-msg2`; sshd raises none.

**Clean-room groups taken into `darwin25`.** Files under the APSL 1.x, and interface values
whose only origin was not an allowed input, were rewritten by separate sessions
(Licensing.md). Each group's originals were set aside in a commit of their own before the
rewrite.

| Group | What | Commits | What it fixed |
| --- | --- | --- | --- |
| 1, 1b | xnu's config tool, `byte_order.h`, `err_iokit.sub`, `sys_record_event.c`, `stackshot.c`, `_limits.h`, dtrace's `darwin.d` and `io.d` | `bfff22d4ea` … `00f734dbfc`, `ba63a05a91`, `413520a676` | 16 xnu files no longer under the APSL 1.1 |
| 4, 4b | IOPCIFamily (headers, MSI controller, `IOPCIDevice`, `IOPCIBridge`) and AppleI386PCI's host bridge | `ef250bfb6f` … `9382e4932a`, `e38164b730`, `809a7a1e71` | Both off the APSL 1.1; 4b: MSI-X turned on only once its vectors are set up, and a function gets its pin back, so NVMe interrupts arrive |
| 5, 5b | IOGraphics: headers, `IOGraphicsDevice`, `IODisplayWrangler`, `IODisplay`, `IOI2CInterface`, `IOFramebuffer` and its user clients; 5b kept only the names something uses | `b72609288a` … `f439acd61f`, `ea02c79260` … `76637e496a` | IOGraphics off the APSL 1.1, from about 14,600 lines to 2,100 |
| 5c | IOGraphics' and IOPCIFamily's interface values | `c8539830f9` … `ebe0cf065f` | Registry and info-dictionary keys from cited sources, keys without one left without a value, `IOI2CRequest` as published, reserved slots, noisy stubs for the framebuffer connections' missing calls |
| 5d, 5d-2 | Three faults gate M4 found in QEMU | `f0262259b9`, `3c6053f0b5`, `7a96fde9bb`, `7a84d43a3e` | Every MSI-X entry is a source, with a vector only while a handler is registered; the display idle timer restarts after a wake; each framebuffer gets its own OpenGL index |
| launch-h | liblaunch's `launch.h`, which carried a public header's text without a notice | `96e4d1ec95`, `56d19d336e`, `41b1108733` | `launch.h` is Minkar's own (BSD-2-Clause) |
| makefile-template | `bsd/conf/Makefile.template` | `0612a630da`, `81a51b03e4`, `bb7f922e90`, `3e6c43269d`, `6699ec01d3` | BSD-2-Clause; the second round restored the per-object flags, and the 498 objects build as before |
| dyld | dyld-1378's five files under the APSL 1.0 (`common/Defines.h`, `common/TargetPolicy.{h,cpp}`, `lsl/UUID.h`, `lsl/Vector.h`) | `a65fa8cd99`, `a1c1abb70d`, `80a289c3fa`, `1d597516d1`, `8bca18a965`, `7c323fadce` | dyld has no file under the APSL 1.0 |
| kdebug | kdebug, its storage and its triage strings; on 9 Dec, a revision of its interface values | `74620d30b9`, `50a26b6f5a`, `5324cbb0e9`, `b64f842c9f`; `001a3d12e9` … `50193fd3d4` | kdebug off the APSL 1.1; triage codes and messages Minkar's own; values from sources and measurements; boot tracing's minimum storage, and it stops when full; unread `trace_` boot-args reported (BootArgs.md) |
| membership | A revision of libsystem_info's membership code | `bfe41cb78c` (on `devel`, `f6beb8d201`) | Nested groups in `/etc/group` count again, so an administrator is in `_lpadmin` |
| printerdb | `printerdb.h` | `705bfd014d` (on `devel`, `7198f48d00`) | The layout of `prdb_property` and `prdb_ent` declared Minkar's own |

**Where block 1 ends.** At `86ce7c2867` (9k): gate M2 17 of 17 under KVM and TCG, gate M3
22 of 22, the full suite failing only tests that failed before the step or pass when run
alone, and gate BC with the same apps working, app by app, as before step 9. With the 5d
groups, gate M4 passes in QEMU and on PC 1 (`7a84d43a3e`, `3312b6f427`). IOKitUser and
configd keep their versions: they were rebuilt and audited, not upgraded.

**What is left after block 1.** The shortcuts and relaxations are listed below with what
retires each:

- Typed allocation without isolation, the AMFI and corecrypto noisy stubs, root acting as
  the kext catalogue's manager and the filter of kernel external components: block 4.
- The code-signing group (seven xnu files under the APSL 1.1), moved ahead of block 4 on
  9 Dec; it is being rewritten in the clean room.
- dyld's relaxations: no shared cache, the code-signing policy and the sandbox
  answered inside dyld, an empty process snapshot.
- Deferred by decision: `xpc_event_publisher_*` until after KX3 unless an app or a service
  asks; the stubs of Libsystem's `stubs.c` (`_libtrace_init`, `_libSC_info_fork_*`).
- PC 2 for gate M4 and the rest of KX2, with `MinkarBGE` (the BCM57762), which QEMU cannot test: stage 3's block 6 (decided on 13 Dec 2026); the boot progress bar's race with MinkarAMDGPU's mode
  change, seen in QEMU in 9e and 9f: fixed in `356844b1b0` (the bar is not drawn while the
  console's framebuffer is mapped again; section 14).

### Shortcuts and relaxations still in the tree

What `darwin25` still accepts or skips that Darwin 25 would enforce, with where it is, why,
and what retires it. `git grep -n 'SHORTCUT(KX1'` finds nothing in code, only the history
in this ADR and in the ROADMAP.

**Kernel.**

| What | Where | Why | Retired by |
| --- | --- | --- | --- |
| Typed allocation without isolation | `libkern/os/alloc_util.h`, stand-ins for `__builtin_xnu_type_*` (`0f23994826`) | The tree's clang lacks the vendor compiler's builtins: `kalloc_type` only tells data from pointers | **Recorded in block 4** (stays; confirmed by the maintainer on 13 Dec 2026). What prevents the builtins: they are not in the published llvm-project (swift-6.4.2-RELEASE has none of `__builtin_xnu_type_*`), so they would be a patch of Minkar's own to the toolchain, built in its own repository (R1) and written clean room from their consumers in this tree (`kalloc.h`, `IOLib.h`, `osfmk/kern/kalloc.c`, which parse the signature and the summary). What is lost meanwhile: kalloc_type puts types of one size in the same buckets whatever their layout, so a freed object can be reused as another type; and in C++ a plain struct (trivially copyable, standard layout) counts as data only even when it holds pointers, so it is allocated in the data heap. Not done in block 4: the toolchain step is the maintainer's (R1 releases) |
| ~~root acts as the kext catalogue's manager~~ | `iokit/Kernel/IOUserClient.cpp`, `IOCatalogueSendData` (`67801fd44a`) | Minkar had no entitlement in kextstart's signature for it | **Retired in block 4** (`1732772385`): kextstart is signed with `com.apple.private.security.iocatalog-management` and is in the trust cache; root without it gets the kernel's faked success, as published (test `kext-catalogue`) |
| kextstart sends `kIOCatalogKextdFinishedLaunching` | `IOUserClient.cpp`, same function (`8dce76435d`) | Minkar has no kernelmanagerd; a design choice, not a Darwin 19 leftover | Stays, guarded by the entitlement above |
| Kexts need not carry the vendor's copyright string | `libkern/c++/OSKext.cpp`, the copyright check (`9820909db1`) | The tree's kexts are Minkar's | Stays (decision of `devel`) |
| ~~Kernel external components are not filtered by bundle ID~~ | `libsa/bootstrap.cpp`, `loadKernelExternalComponents` (`9820909db1`) | The filter only knows the published prefix | **Retired in block 4** (`1732772385`): the published filter, `com.apple.kec.`; the tree's two external components (pthread, corecrypto) already use it and no other kext claims the key |
| ~~AMFI noisy stubs: XML to DER, DER-only entitlements, the monitor paths, legacy profile exemptions, UDID, `query_context_to_object`, image4 trust caches~~ | `Kernel/Extensions/MinkarCodeIntegrity/AMFIInterface.cpp` (`8a200a1fc4`) | No published implementation; written from the callers | **Retired in block 4**, each one implemented or justified: XML to DER implemented (`csops` `CS_OPS_DER_ENTITLEMENTS_BLOB`; VSCodium's Electron framework imports `csops`), the encoding worked out from the 33 distinct XML and DER pairs in the designated apps' signatures; in the image the kernel gives the apps' own DER byte for byte for the 28 an ad hoc probe may claim (the policy refuses the other 5 at exec: they hold entitlements restricted outside the trust cache, `com.apple.vm.*` and `keychain-access-groups`) (test `image/der-entitlements`). Justified and kept as noisy stubs: the two monitor paths (`CODE_SIGNING_MONITOR` is 0, so they are not compiled in), image4 trust caches (only the arm pmap calls `TrustCache.load`), legacy profile exemptions, UDID and `query_context_to_object` (no caller in xnu), DER-only entitlements (none of the designated apps' 966 Mach-O files has them). None of them logged in gates M2, M3, M4, W0 and BC |
| ~~A platform binary with a page changed after signing runs on: the trust cache knows the CodeDirectory's hash, not the pages, and platform binaries carry no `CS_KILL` or `CS_HARD`~~ | `Kernel/Extensions/MinkarCodeIntegrity/MinkarCodeIntegrity.cpp`, `check_signature`; not listed before 12 Dec 2026 (found by the code-signing battery of 3.1) | Neither the reference image nor the rewrite set them | **Retired in block 4**: the policy sets both with `CS_PLATFORM_BINARY`; such a binary is killed when the page is touched (test `image/codesign-rejection`); a debugger that attaches clears them (`cs_allow_invalid`) ([Decisions](../Decisions.md)) |
| ~~System Integrity Protection is off: the loader passes `kBootArgsFlagCSRBoot` on every boot, so `csr_check` allows everything but device configuration and recovery systems~~ | efiloader `loader.c` (`efiloader-0002`); not listed before 12 Dec 2026 | Darwin 19's bring-up; Minkar 19.6.0 shipped with it | **Retired in block 4**: only the loader key `csr-boot` passes the flag; `csr-active-config` decides, by default `0x3FB`, an intermediate step towards `0x3F1` and then `0` ([BootArgs.md](../BootArgs.md#system-integrity-protection)) |
| ~~corecrypto's HMAC entries log and fail~~ | `Kernel/Extensions/corecrypto/kext/cc_kernel_api.c` (`b9be7d0fb9`) | The kext had no HMAC; the by-algorithm entries have no caller, but IPsec AH and flow divert call the table's `cchmac` entries (not listed before 12 Dec 2026: they were stubs too, and gave a zeroed MAC) | **Retired in block 4**: the kext's own HMAC (`algorithms/hmac.c`, RFC 2104) behind both, checked at start with RFC 4231's test case 2; the host test compares 630 cases with Python's `hmac` (tests `unit/corecrypto-hmac`, `image/corecrypto-hmac`) |

**dyld and libdyld.**

| What | Where | Why | Retired by |
| --- | --- | --- | --- |
| No shared cache: every dylib is loaded from disk, page-in linking is off, prebuilt loaders are never used, and their layout version is a constant | `Libraries/dyld/Makefile`; `minkar/include/PrebuiltLoader_version.h` | Option (c) of block 1: the published cache builder is empty and needs unpublished parts; dyld-1378 runs without a cache by design | A cache builder of Minkar's own, with the performance work after 25.x |
| ~~The code-signing policy allows every process `@`-paths, `DYLD_*` path and print variables, a custom shared cache, fallback paths, failed insertions and interposing~~ | `minkar/dyld_stubs.c`, `amfi_check_dyld_policy_self` | Minkar's kernel had no such policy | **Retired in block 4** (`51f36122a0`): dyld asks MinkarCodeIntegrity (`__mac_syscall`), which answers per process: a restricted process (setuid or setgid, a `__RESTRICT` segment, `CS_RESTRICT`, or a platform binary while System Integrity Protection is on) gets only interposing; a hardened one without `com.apple.security.cs.allow-dyld-environment-variables` no `DYLD_*` variables; the rest what dyld-750 allowed (test `codesign-rejection`) |
| ~~The sandbox never denies a path or a system call to dyld~~ | `minkar/dyld_stubs.c`, `sandbox_check` | dyld is static and cannot call libsystem_sandbox; dyld only asks to word its errors | **Retired in block 4**: dyld's `sandbox_check` asks MinkarSandbox through `__mac_syscall` (`SB_CALL_CHECK`, the call libsystem_sandbox's uses), so a load the process's profile denies is reported as "file system sandbox blocked open(...)" (test `image/dyld-sandbox`) |
| Remote introspection falls back to libdyld's own code without `Dyld.framework` | `libdyld_introspection/dyld_introspection.cpp`, `dyldFrameworkIntrospectionVtable` (`57e610a373`) | Minkar has no `Dyld.framework`; without the check every `_dyld_process_info_*` call crashed | Stays, unless Minkar ships that framework |
| Process snapshots are empty | `common/AAREncoder.cpp`, `encodeFile`, `encodeLink` (as published) | dyld-1378's published encoder has empty bodies, so the compact information `dyld_process_snapshot_*` reads is empty | An encoder of Minkar's own, when a tool of the tree or a designated app needs snapshots. Checked in block 4 (12 Dec 2026): no designated app imports `dyld_process_snapshot_*` and nothing in the tree but libdyld's own introspection calls them, so it stays (confirmed by the maintainer on 13 Dec 2026) |
| Symbols the reference platform's CoreFoundation exports are found in Foundation, and some of Foundation's in AppKit | `dyld/Loader.cpp`, `Loader::resolveSymbol` (`f289ff51eb`) | Minkar's frameworks are split differently ([ADR 0008](0008-CF-Bridge-Symbols.md), option A) | Stays while the symbols live where they do |
| `_dyld_is_objc_constant` answers from the images' `__cfstring` sections | `libdyld/libdyldGlue.cpp`, `minkar/objc_constants.c` (`c1e90cbb03`) | Without a cache dyld's own answer is always no | With a shared cache |

## 14. Stage 3, blocks 5 and 6: gate BC and the physical machines (13–14 Dec 2026)

**Block 5, gate BC.** The baseline is `Docs/progress/compatibility.tsv` at `v19.6.0`. On
`a49867a365` (gate log and matrix in the evidence of that commit), with SIP at `0x3FB` and
the published binaries unmodified, every app reaches at least the stage it reached then:
TextMate, Platypus, Sloth, Firefox, Hex Fiend and Skim work; KeepingYouAwake and VLC start
without a window; iTerm2, KeePassXC and UTM stop at the signature (restricted entitlements
their embedded profiles grant, which Minkar does not verify yet: they stay blocked, by
decision); Transmission, IINA and LibreOffice do not load (QuickLookUI, PIP and Kerberos
are missing); VSCodium's DMG does not mount. Two apps went further: Cyberduck from
at-start to window (`2279705922`, `54bc9ea510`, `acff948327`, `759b15e930`), UTM from
install to signature.

**Block 6, the machines.** On `a49867a365` gates M2, M3, M4, BC, M5, M6 and the
installation pass in QEMU. PC 1 was installed from the medium of `8562e34206` and updated
to `a49867a365` keeping its accounts; there M2, M3 and M4 pass (35 checks, M4's session
part once the maintainer logged in at the machine), and so do M5 (`tools/m5-gate.sh`: the
session, the Dock, Files, a display mode change and back) and M6's DMG (`tools/m6-dmg.sh`:
Hex Fiend downloaded, mounted, copied and opened), on 14 Dec 2026. PC 2 is the
build host: the tests meant for it ran on PC 1 (decided 13 Dec 2026), so its GCN 1.0
display and its BCM57762 (`MinkarBGE`) are untested on hardware and not taken as working.
KX2 was closed on 14 Dec 2026 by the maintainer's decision with that hardware untested; it
goes with the tests on PC 2 in 25.x.

**The boot screen on PC 1.** A graphical boot showed black for about seven seconds
between the picker and the login. Four causes, each fixed:

- The tick of the boot progress bar drew into a mapping the console was freeing when a
  display driver took it (a page fault in QEMU): `356844b1b0`.
- The picker cleared the screen through the firmware's text console, which put its own
  mode back; the loader then set the boot's mode again: `b4c3c7c889`.
- The console was given the driver's framebuffer three times, each redrawing the screen:
  `cd4da26b0c`.
- The RX 6600's driver turned the transmitter off and on twice, for the 60 Hz mode and for
  the HDMI link; both now go in one change, and the console has drawn the boot screen
  before the display engine shows the new framebuffer: `a49867a365`.

The faster native mode makes the display resynchronise once, a change of refresh rate no
driver can avoid.

## Consequences

- KX1 starts after Minkar 19.6.0 ships, after R1, and once the maintainer has decided on
  the corecrypto report; on a branch, with the kexts marked "KX1" in section 5, and with
  7.3, 7.4 and 7.10 as its experiments.
- arm64's boot is outside this ADR (section 8); ARM0, compiling only, goes on.
- Until KX3, `devel` builds on Darwin 19.6.0, keeps its version strings, and new framework
  and desktop code must not depend on interfaces only one of the two kernels has.
- If Darwin 26 drops x86-64, x86-64 Minkar stays on a Darwin 25 branch (7.2).
