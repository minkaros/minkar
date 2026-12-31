# Licensing: replacing the APSL 1.x

Minkar's own code is BSD-2-Clause; third-party code keeps its license, listed in
[NOTICE](../NOTICE). Some of the code Minkar comes from is still under versions 1.0, 1.1
and 1.2 of the Apple Public Source License. The FSF does not consider those versions free
licenses (it does consider version 2.0 free, though incompatible with the GPL), so Minkar
is replacing every file under them on `devel` (Darwin 25; the branch was named `darwin25`
until 12 Dec 2026); `darwin19`, Darwin 19's frozen line, keeps its own. This page is the
plan and its state, the clean room it uses, and the interface values that still have no
source.

## Where it stands

On 1 Dec 2026, `devel` has 61 files under the APSL 1.x (60 under 1.1 and 1 under 1.2;
none under 1.0 any more), down from 855 that morning. [tools/check/apsl1x-allowed.txt](../tools/check/apsl1x-allowed.txt) lists
each of them, and NOTICE sums them up by component. The list may only shrink:
`tools/check/apsl1x.py`, which the CI runs, fails when a file under the APSL 1.x is not on
it, and when the list names a file that no longer is (`apsl1x.py --update` takes it off).

Most of what is left is built (about 60,000 lines).

On `darwin25` (now `devel`), on 11 Dec 2026, no file had a header under the APSL 1.x any
more: the last code under it, xnu's code signing and trust cache files, was rewritten in the
clean room, as were xnu's small files, kdebug, IOPCIFamily, AppleI386PCI, IOGraphics,
ApplePS2Controller, AppleAPIC, IOACPIFamily and dyld-1378's files under the APSL 1.0
([ADR 0003, section 13](ADR/0003-Kernel-Upgrade.md)).

That is not the end of it. The same day, `43a77efd99` replaced the last three entries, the
license texts of hfs (the APSL 1.2) and of libsystem_info and libsystem_notify (the APSL
1.1), with the APSL 2.0's, saying they no longer covered any file. They did: next to them
are files with no license notice of their own, which take, to be distributed, the license of
the repository they come from (decided on 2026-12-03), and those repositories were published
with these texts. Changing the text next to a file does not change its license. On
12 Dec 2026 the three texts were put back as published, with NOTICE's section for the
APSL 1.x.

`apsl1x.py` counts those files too. A file with no license statement of its own is under
the license that the nearest `APPLE_LICENSE` above it was published with;
[tools/check/apsl1x-origins.txt](../tools/check/apsl1x-origins.txt) pins each published
version, names the places whose release's text is elsewhere (notifyd and notifyutil come from
Libnotify, fsck_hfs, mount_hfs and newfs_hfs from hfs) and the files there that did not come
from the release (ravynOS's makefiles). The check fails while a text under the APSL 1.x is
replaced and files still inherit it. On 12 Dec 2026 the list has 261 entries: the three texts
and 258 files that inherit them: 204 of hfs (193 in its directory, 11 in fsck_hfs, mount_hfs
and newfs_hfs), 21 of libsystem_info, 25 of libsystem_notify, and 8 of notifyd, notifyutil and
notifyd's launchd plist. Most are unused (tests, the livefiles plug-ins, CopyHFSMeta, Xcode projects); the
kexts' Info.plist files, notify.conf, notifyd's plist, libsystem_info's `si_compare.c` and
fsck_hfs's decomposition data are built or installed. Later that day `si_compare.c` and
`si_compare.h` were rewritten in a clean room (BSD-2-Clause), and no longer inherit the
APSL 1.1.

On 13 Dec 2026 (`83349875b6`) nothing inherited the three texts any more, and they were
removed, by a one-time exception the maintainer made to the rule that no `APPLE_LICENSE*`
file is changed ([Decisions.md](Decisions.md)). Each of the three directories got the APSL
2.0's text as `APSL-2.0.txt`, for its files with an APSL 2.0 header; the only files there
without a notice of their own are ravynOS's makefiles, under `LICENSE-ravynOS`.
`apsl1x-origins.txt` keeps the three places, marked retired, so that a new file without a
license there would still be counted as inheriting the APSL 1.x. `apsl1x.py` now reports
no file under the APSL 1.x, by header, text or inheritance, and its list is empty: L6 is
done on `devel`.

## How a file goes

In this order of preference:

1. **Removed**, when nothing builds, installs or includes it.
2. **Replaced by free code already published**: a later release of the same component
   under the APSL 2.0 or another free license, or an equivalent from FreeBSD or NetBSD,
   after the usual review of license and origin.
3. **Rewritten in a clean room**, as BSD-2-Clause: by someone who has not read the file,
   from how the rest of the code uses it (its callers, types and public headers) and from
   public documentation, with each decision's source written down (as `iig` was).

Whoever rewrites a file does not read it, its history or copies of it elsewhere; the file
is set aside before the work starts. A rewrite is checked against the original's behavior
(tests, boot gates), never against its code.

What a rewrite may start from, and what it may not:

- **Allowed:** public and installed headers; the files that call the original; public
  documentation; and the original's behavior measured from outside: its output, its
  errors, the files it writes.
- **Not allowed:** dumps of the original's declarations, its IR or its assembly; `strings`
  on binaries built with debugging symbols; and the preprocessed form of the header being
  replaced.
- Internal names (statics, locals, macros that are not exported) are chosen by whoever
  rewrites the file.
- **Interface values are not invented.** A value that can be seen from outside the file is
  interface, not internal code: an IOKit registry key, a sysctl or notification name, a
  selector or message number, a trace code, a string of a protocol. A published binary
  carries the original value compiled in, and must find it. Such a value is taken from an
  allowed input, which the commit cites. The allowed inputs, in this order: a file of a
  release of the same component whose own license header is a free license, checked file
  by file, never by component (a release may mix licenses: most of IOGraphics-600,
  `IOGraphicsTypes.h` included, is under the APSL 1.1); third-party open source that uses
  the value (Firefox's sources may be read for this, as decided on 2026-11-26), only the
  files the project wrote itself, never the vendor's headers it carries, each pinned by
  commit and its license checked file by file; public documentation; a measurement of
  numbers on Minkar's own reference build made with the originals (never the vendor's
  system), by a program that passes numeric values and does not include the original
  header. When none gives the value, whoever writes the file stops and asks; a
  provisional value is never written.
- **What is not interface is Minkar's own.** A value that no binary outside the tree can
  see (no designated app, nothing outside the kernel that is not the tree's, a header
  installed only as private) is chosen by whoever writes the file, and the file says why.
  So far: the layout of `printerdb.h`'s structures (`prdb_get` and `prdb_getbyname` return
  NULL) and kdebug's triage codes and messages (only the kernel and the tree's lldb macros
  read them). If something outside comes to read such a value, it becomes interface and
  needs a source.
- **A file without a license header.** To distribute it, it takes the license of the
  repository it comes from (decided on 2026-12-03). To use it as a source of values for a
  rewrite, only its own header counts: without one it is not a source.
- A file rewritten from an input that is not allowed is marked as having an incident, and
  is rewritten again by another session before it enters a published branch.

The records of incidents and the audit table are kept outside the repository.

## How the clean room works

- Each group is a list of files. Before the rewrite, the originals are set aside in a
  commit of their own ("the originals set aside before the rewrite").
- A new session that has not read the files writes the group, in an environment of its
  own, from a brief that names the files, the symptoms to fix and the tests, never the
  original's values.
- What it writes is collected, scanned for copies of the originals, audited, built and
  tested (gate M2 and the group's own tests), and only then taken into `devel` (`darwin25` until 12 Dec 2026). When the
  audit finds something, a revision group follows (5b, 5c, 5d-2, makefile-template-2,
  membership, kdebug's revision).
- Behaviour is measured on Minkar's reference build made with the originals, never on the
  vendor's system (decided on 2026-12-10). The reference is built by the main session, the
  auditor, without debugging symbols or internal names (the kernel keeps only its global
  symbols, the kexts are built with `strip -x`). Before each round of measurements its
  SHA-256 is checked against the one meant for that group, so that the session measures the
  group's originals and not its rewrite; the session measures on a copy and deletes the copy
  when it is done, and never while a full build is running.
- How it is measured (decided on 2026-12-11): by passing values and reading results, and by
  intercepting the public calls a program of the session makes on the reference build (their
  names and arguments, with `DYLD_INSERT_LIBRARIES`). Never by dumping the library's internal
  memory, disassembling, or `strings` or `nm` on the image's binaries. What a rewrite
  reproduces is the effect a caller can see; a difference that depends only on a private
  layout is not imitated (`acl_get_flag_np` on a flagset shifted inside an ACL).
- A symbol the original declares and does not define is left that way (`acl_valid_link_np`,
  decided on 2026-12-11).

**The reference incident of 9 Dec 2026.** Group 5d (three faults gate M4 found in
IOPCIFamily and IOGraphics) was measured, once, on a reference image built on 7 Dec, after
the rewrites of those two families had been taken: its "reference" values were the
rewrites' own. The audit found it. The reference with the originals was put back, and
revision group 5d-2 measured again: the MSI-X and display sleep fixes stood, and the second
framebuffer's OpenGL index was corrected (`7a84d43a3e`). The SHA-256 check before each group
is how it is prevented.

## Where Minkar is stricter than the reference

Where the reference build crashes or corrupts data, Minkar returns an error; where it leaves an
`errno` that no documentation gives, Minkar does not imitate it. Minkar may be stricter than
the reference, never less safe (decided on 2026-12-11; the freed ACL's entry on 2026-12-12).
Each difference has its test, in the image tests:

| Call | The reference | Minkar | Test |
|---|---|---|---|
| `acl_delete_entry` on an empty ACL | crashes | `EINVAL` | `libc-deliberate-differences` |
| `acl_delete_entry` with an entry outside the ACL given | reads past the ACL | `EINVAL` | `libc-deliberate-differences` |
| `acl_delete_entry` with an entry of an ACL already freed | returns 0 | `EINVAL` | `libc-deliberate-differences` |
| The ACL functions with invalid pointers (NULL, small values, misaligned, mapped memory that is no ACL) | crash | `EINVAL`; unmapped memory may still crash, as there | `libc-acl-pointers` |
| `res_query` with a NULL answer buffer | crashes | -1 | `libc-deliberate-differences` |
| `getlastlogxbyname` finding nothing | leaves `errno` 21 | leaves `errno` alone | `libc-deliberate-differences` |

**Not measured yet** (decided on 2026-12-12): what `acl_get_permset` and `acl_get_flagset_np`
do with an invalid output pointer; and the flag functions do not check the flag value they are
given, which is measured when another ACL group opens for another reason.

## Which branch

Since 12 Dec 2026 there is one working branch, `devel`, on Darwin 25; `darwin19`, Darwin 19's
line, is frozen. Until then the kernels of `devel` (Darwin 19) and `darwin25` (Darwin 25)
carried different versions of xnu's files, so work on them was not shared:

- On `devel` the lane only touched what is the same under both kernels: the kexts of the
  tree, the userland and the frameworks.
- xnu's files (`Kernel/xnu`, milestone L3) were done once, on `darwin25`, after that
  branch passed gate M2.
- The lane does not move while a checkpoint of the kernel move's stage 2 is open.

## Milestones

| | What | Size |
|---|---|---|
| L0 | NOTICE lists everything under the APSL 1.x; the CI refuses new files | done 1 Dec 2026 |
| L1 | Remove what is not used; carry dtrace's replacement from the darwin25 branch | done 1 Dec 2026 |
| L2 | Per component: is there a free release, or a BSD equivalent? A report; the maintainer decides | Overtaken: each component was decided as it came (removed, replaced, or rewritten in the clean room), and L6 closed on 13 Dec 2026 |
| L3 | The kernel: xnu's files under the APSL 1.x (kdebug, stackshot, code signing, trust cache, SETUP...), once, on `darwin25` after its gate M2 | Done: the small files and kdebug on `darwin25` (4–9 Dec 2026), code signing and the trust cache in the clean room (10 Dec 2026) |
| L4 | The kexts from Darwin 19 (AppleAPIC, AppleI386PCI, ApplePS2Controller, AppleIntelPIIXATA, IOATAFamily, IOPCIFamily, IOGraphics...), after checking which the target hardware still needs | Done: AppleAPIC and ApplePS2Controller Minkar's own, their interface values taken again in a later group with IOACPIFamily's (10 Dec 2026); IOATAFamily and AppleIntelPIIXATA removed (1 Dec 2026); IOPCIFamily, AppleI386PCI and IOGraphics rewritten on `darwin25` (5–10 Dec 2026) |
| L5 | The userland: libsystem_info, libsystem_c, dyld, IOKit's headers, what Security still builds, with the userland's move to Darwin 25 | Done: dyld on `darwin25` (7 Dec 2026); libsystem_info's files under the APSL 1.x and those that inherited it rewritten in the clean room or removed (11–13 Dec 2026); nothing else of the userland was left under the APSL 1.x |
| L6 | No file under the APSL 1.x anywhere, by its header, its text or inheritance: closed by `apsl1x.py`'s output with no file listed, never by an empty list alone; NOTICE has no such section | Done on `devel` on 13 Dec 2026 (`83349875b6`): `apsl1x.py` reports "0 files still under the APSL 1.x (0 by their own header or text, 0 inherited), none new". It had been marked done on 11 Dec 2026 and reopened on 12 Dec 2026, because files without a license notice of their own still inherited the APSL 1.x. `darwin19` keeps its files |

Already done: dtrace's files under the APSL 1.1 are Minkar's own, and minkar-toolchain's CTF
tools have none. hfs.util is rewritten in a clean room (BSD-2-Clause), and fstyp_hfs,
which nothing used, is gone.

## What the rewrites of IOGraphics and IOPCIFamily left out

The clean-room rewrites of IOGraphics and IOPCIFamily on `darwin25` (5–6 Dec 2026) keep only
what the tree uses: IOGraphics went from about 14,600 lines to 2,100. An audit on 2026-12-08
compared what each family offered with what the rewrite offers, and what the tree and the
designated apps' binaries ask for. It found 34 parts left out. What happens to each kind,
as the maintainer decided on 2026-12-08:

| Left out | Risk | What happens |
|---|---|---|
| Display registry keys whose value was the name of their own macro (`a8fbedd68d`): the published values, which binaries compile in, were not used | high | Corrected now, in a clean room, from cited allowed inputs only; a test reads the keys as a published binary does (gate M4) |
| Saving and restoring PCI devices' state across sleep, ASPM, LTR | medium | A requirement of system sleep (ACPI S3) |
| Hardware gamma and color lookup tables | medium | With color management |
| The C++ ABI of `IOFramebuffer`, `IOPCIDevice` and `IOPCIBridge` (virtual method order, reserved slots, layout) | medium | Minkar's own, see below |
| Custom display timings, DDC over I2C, backlight fades, VT-d, Thunderbolt and PCIe hot-plug, the older MSI interface | medium | Wait until a designated binary, the noisy-stub log or the test hardware asks for them; Thunderbolt is on PC 2's list of checks |
| The boot framebuffer, IONDRVSupport, the blit plug-in, the hardware cursor and its shared memory, AGP, mapped I/O for non-x86 | low | Out |

The driver ABI of these two families is Minkar's own (decided on 2026-12-08). The tree's
drivers are built against it; loading binary drivers made for the reference platform into
these two families is not promised, and the ABI is never restored from the original or
from a binary built from it. Each class reserves slots of its own so it can grow without
breaking the tree's drivers; whoever writes the class chooses how many. A driver method
comes back only when a kext of the tree, or an open source driver that can be cited, asks
for it.

What apps use does come back, as noisy stubs: the window server connection's six missing
selectors and the cursor's shared memory, with the tree's IOKit library as their source.
The audit's tables and its measurements of the originals' binaries are kept outside the
repository and do not reach whoever writes the code.

## Interface values without a source

**The libsystem_info incident of 1 Dec 2026.** That day a clean-room session rewrote
libsystem_info's membership and the headers around it; the audit recorded the rewrite as an
incident. Some of the values it wrote are interface that apps use, and no allowed input has
given them since. They are kept and marked, the rows below say so, and they are never
counted as taken from a source. When a public source turns up, it is cited and the mark is
removed (decided 11 Dec 2026).

A clean-room rewrite writes an interface value (a number, a key, a field order, a boot-arg, a
sysctl) only from an allowed input: a licensed file of the tree that uses it, a public
specification or documentation, or a measurement of Minkar's reference build from outside,
where the clean room's method allows it. Never a value made up, and never a measurement of the
vendor's system. When no allowed input gives a value, no provisional one is written, and the
code carries one of three marks next to it (decided 15 Dec 2026):

- `MINKAR-OWN-INTERFACE`, **Minkar's own**: nothing outside the tree reads it (no app, no
  third-party kext, no tool from outside), and the row says who does. Kexts built for the
  reference platform are not a compatibility target, so a kext interface whose header is
  installed nowhere outside the build is Minkar's own. Not counted as without a source.
- `MINKAR-INTERFACE-UNSOURCED-WAITING`, **waiting**: something outside the tree could read it,
  and nothing designated does today. Reopened when an app, a tool or a script asks for it.
  A mark a clean-room group searched for without finding an allowed input also goes to
  waiting, with its search recorded, and is not searched again (decided 22 Dec 2026); it is
  reopened only when a designated app fails on it.
- `MINKAR-INTERFACE-UNSOURCED`, **open**: what apps use. It waits for a designated app that
  fails on it, or for documentation or cited open source.

The count is made from the tree by `tools/check/unsourced.py` (`--update` writes it into this
document and the roadmap; legends that only explain the marks are not counted). A header
installed in several places counts once per copy, and once among the distinct values:
<!-- unsourced:count:begin -->210 marks in 149 files: 25 Minkar's own, 74 waiting and 111 open (106 distinct values)<!-- unsourced:count:end -->.
`git grep` on the three marks must find nothing that is not listed below.

### Minkar's own

| Where | What has no source | What Minkar does | Who reads it |
|---|---|---|---|
| `ApplePS2Device.h` | The operations of a request and their numbers, `kMaxCommands`, the layout of `PS2Command` and `PS2Request` | As the tree's own ApplePS2Keyboard and ApplePS2Mouse need them; whether this driver ABI is Minkar's own, as IOGraphics's and IOPCIFamily's are, is the maintainer's decision | The tree's ApplePS2Keyboard and ApplePS2Mouse, in the same kext |
| `ApplePS2Controller.h`, `ApplePS2KeyboardDevice.h`, `ApplePS2MouseDevice.h` | The order of the virtual methods (and the controller's layout) | As written; power management, reserved slots and the power control actions are left out | The tree's ApplePS2Keyboard and ApplePS2Mouse, in the same kext |
| `Apple8259PIC.h`, `AppleAPIC.h` | The order of the virtual methods and the members of the 8259 and I/O APIC controller classes | As written | The tree's AppleAPIC and IOACPIFamily |
| `PICShared.h`, `AppleAPIC.cpp` | The name of the platform function called on the interrupt controllers around system sleep | Not defined; the controllers answer no such function | The tree's platform expert and interrupt controllers (nothing calls it today) |
| `IOACPITypes.h` | The layout of `IOACPIAddress` | As written; `IOACPIAddressSpaceDescriptor` is left out, nothing in the tree asks for it | The tree's platform expert and IOACPIFamily |
| `IOACPITypes.h` | The values of the ACPI device types | `kIOACPIDeviceTypeDevice` is 0, which a new device takes; the others are not defined | IOACPIFamily; the type stays in the device and is never put in the registry |
| `IOACPIPlatformDevice.h` | The order of the virtual methods, the instance members, `initACPIPowerManagement`'s return type and access, the type of the I/O methods' map parameter and the methods' default arguments | As written; the tree's only client, IOPCIFamily, uses none of them | The tree's IOACPIFamily and IOPCIFamily |
| `kdebug.c` | The boot-args for wrapping mode, a type filter at boot and writing the events at panic; the one-letter boot-arg; the console message when boot tracing starts; the kdebug debug sysctl node | Not read; a `trace_` boot-arg kdebug does not read is reported on the console | Nobody: kdebug does not read them, and none reaches user space |
| `kdebug.c` | When and with which arguments `TRACE_TIMESTAMPS`, `TRACE_RETROGRADE_EVENTS` and `TRACE_PAST_EVENTS` are written | Not emitted | Nobody: the events are not emitted |
| `kdebug.c` | The format of the file of events written at panic | No file is written | Nobody: no file is written |
| `code_signing.h` | The field order of `cs_profile_register_t` | The caller's initializer order, `uuid` last | Kexts, through `csblob_register_profile`; only the tree's are built against it |
| `code_signing_internal.h` | The arguments and results of the code-signing functions exported to kexts that nothing in the tree calls | Noisy stubs that read no argument | Kexts; nothing in the tree calls them |
| `code_signing.h` | The bits of `CS_CONFIG_INTEGRITY_SKIP`, `CS_CONFIG_GET_OUT_OF_MY_WAY` and `CS_CONFIG_CSM_ENABLED` | 0, inside the kernel only (decided 10 Dec 2026) | The kernel only (`XNU_KERNEL_PRIVATE`); being 0, they never show in `security.codesigning.config` |
| `stackshot.c` | The result and `sc_flags` of `kern_stack_snapshot_with_reason` | Its callers (IOHIDFamily's key chords) ignore the result | Kexts; its only callers are the tree's, and they ignore the result |
| `stackshot.c` | The flags of `kern.stackshot_single_thread` on a DEVELOPMENT or DEBUG kernel | Writeable there; the RELEASE flags are measured | Only a development or debug kernel Minkar builds for itself; the published kernel is RELEASE |
| `sys_record_event.c` | The result for a type or subsystem out of range, a string that is too long, and one that cannot be read | `EINVAL`, or the error of reading the string; callers without the entitlement get `EPERM` first | Only a process with `com.apple.private.record_system_event`, a restricted entitlement only the trust cache's binaries get |
| `SETUP/config/mkmakefile.c` | The contents of `CONFIG_DEFINES` (which options, their order and spelling) | What the tree's makefiles need (decided 10 Dec 2026) | The kernel's own build |
| `NetworkPrivate.h` (Network) | The values of the enumerations of Network's C API besides the path monitor's (error domains, endpoint types, connection, listener and browser states, the WebSocket version, framer start results, browse result changes, path unsatisfied reasons) | Chosen for that file; the WebSocket opcodes are the wire's (RFC 6455, section 5.2). The header is installed as a private header only (18 Dec 2026, group cr/network) | Network.framework and libswiftNetwork only: no designated app calls these functions from C (`~/network-importados.tsv` names only the path monitor's) |

### Waiting

The display, I2C and PCI keys and the D libraries' values were put here on 15 Dec 2026. Four
others were put here then because something outside the tree can read them, so they are not
Minkar's own: the interrupt specifiers' first word and flags (in the registry's
`IOInterruptSpecifiers`), the value `security.codesigning.config` reports (any process reads
it), and the errno of `stack_snapshot_with_config` (a root process outside the tree can call
it).

| Where | What has no source | What Minkar does |
|---|---|---|
| `IOFramebuffer.cpp` | `IOFramebufferOpenGLIndex` of a framebuffer that is not the first on its device | The next value of the counter, as for any other framebuffer |
| `IOGraphicsTypes.h`, `IODisplayLib.c` | The info-dictionary keys `kDisplayBundleKey`, the chromaticity and gamma keys (`kDisplayRedPointX` … `kDisplayWhiteGamma`), `kDisplayViewAngleAffectsGamma`, `kDisplayFixedPixelFormat`, `kDisplaySubPixelLayout` | Not defined; `IODisplayCreateInfoDictionary` leaves them out |
| `IOGraphicsTypes.h`, `IODisplayLib.c` | `kAppleDisplayTypeKey`, `kIODisplayOverrideMatchingKey` | Not defined; the first display override applies |
| `IOGraphicsTypes.h`, `IOGraphicsLib.c` | `kIOFBI2CInterfaceIDsKey` | Not defined; `IOFBGetI2CInterfaceCount` finds no bus |
| `IOI2CInterface.h`, `IOI2CInterface.cpp`, `IOGraphicsLib.c` | `kIOI2CInterfaceIDKey` | Not defined; the ID is kept but not published, and `IOI2CCopyInterfaceForID` matches nothing |
| `IOI2CInterface.h`, `IOGraphicsLib.c` | The prototype of an I2C request's completion routine | Asynchronous requests are not done |
| `IOI2CInterfacePrivate.h` | The layout of `IOI2CBuffer` | Minkar's own, shared by IOKit.framework and the tree's user client |
| `IOPCIPrivate.h`, `IOPCIBridge.cpp` | The name of the property that hides a PCI function | `gIOPCIDeviceHiddenKey` is NULL; no function is hidden |
| `IOPCIPrivate.h`, `IOPCIConfigurator.cpp` | `kACPIPCILinkChangeKey` | Not defined; the configurator does without it |
| `PICShared.h`, `AppleAPIC.cpp` | Whether the first word of an interrupt specifier on the I/O APIC is the GSI or the controller's pin | Read as the GSI (the same on an I/O APIC whose first GSI is 0) |
| `PICShared.h` | The values of `kInterruptTriggerLevel` and `kInterruptPolarityLow` (marked 14 Dec 2026) | As written |
| `kern_codesigning.c` | Which flag each bit of the value `security.codesigning.config` reports is | The measured value, `0x7C000000`, kept whole as `CS_CONFIG_REPORTED` (decided 10 Dec 2026) |
| `stackshot.c` | The errno for `KERN_OPERATION_TIMED_OUT`, `KERN_INSUFFICIENT_BUFFER_SIZE`, `KERN_MEMORY_PRESENT`, `KERN_FAILURE` and every other `kern_return_t` not listed | `mach_to_bsd_errno()` |
| `darwin.d` | `UT_VFORK`'s value; what `cwd` and `root` give; in `psinfo_t` and `lwpsinfo_t`, the types of `pr_fname`, `pr_psargs`, `pr_clname` and `pr_lwpid`, which of illumos's members are left out, the Darwin members `pr_uniqueid` and `pr_basepri`, `pr_sname`'s 'I', and what `lwpsinfo_t`'s members are translated from (the order and the other types are illumos's since 14 Dec 2026, below); the binding version of `THREAD_TAG_*` (decided 10 Dec 2026) | The values written there; the library does not load on the reference build, so nothing in it can be measured |
| `darwin.d` | `PR_IDLE`'s value and binding: illumos gives `0x00000400` and "1.4" (below) | `0x10000000` and "1.0", as written before; no translator sets it (decided 14 Dec 2026) |
| `io.d` | What `dev_name`, `dev_statname`, `dev_pathname` and the `fileinfo_t` names give; the binding version of `DTYPE_*`, of `fds` and of the `O_*` flags other than `O_RDONLY` (`bufinfo_t`'s order is illumos's and `O_RDONLY`'s binding was measured, 14 Dec 2026, below) | The values written there, for the same reason |
| `QLThumbnailErrors.h` | The string of `QLThumbnailErrorDomain` (the documentation gives the name and the `QLThumbnailError` codes, not the string) | Declared, not defined; the generator answers with `NSCocoaErrorDomain` errors (`NSFileReadNoSuchFileError`, `NSFileReadUnknownError`); no designated app imports the symbol |
| `Browser.swift` (Swift's Network overlay) | The raw values of `NWBrowser.Result.Change.Flags` (`identical`, `interfaceAdded`, `interfaceRemoved`, `metadataChanged`): the documentation gives their names, not their bits | Bits 0 to 3 in that order (18 Dec 2026, group cr/network); no designated app imports the type |
| `os.swift` (Swift's os overlay) | The layout of `OSAllocatedUnfairLock`: the designated apps import only its descriptor, so their own code may lay it out, and the documentation says only that the lock is allocated with its state (searched for in group cr/unsourced-11, 21 Dec 2026, without a source; not searched again) | One reference to a buffer whose header is the state and whose element is the `os_unfair_lock` |
| `checkpw.h` (Security) | `CHECKPW_SUCCESS`, `CHECKPW_UNKNOWNUSER`, `CHECKPW_BADPASSWORD`, `CHECKPW_FAILURE` (searched for in group cr/unsourced-9, 20 Dec 2026, without a source; not searched again) | The values written there (0, -1, -2, -3); the reference build exports no `checkpw()`, so they cannot be measured. Kept because apps use this interface; its only recorded origin is the incident of 1 Dec 2026, and it has no allowed source |
| `CAGradientLayer.m` (QuartzCore) | The strings of `kCAGradientLayerAxial`, `kCAGradientLayerRadial` and `kCAGradientLayerConic`: the documentation gives the names, not the strings (searched for in group cr/unsourced-9, 20 Dec 2026, without a source; not searched again) | Each holds its own name (decided 16 Dec 2026): SwiftUI's AppKit engine sets them by symbol |
| `libsandbox.c` (libsandbox) | The arguments and the result of `sandbox_apply_container`: only its name is known, from iTerm2's imports; the tree's xnu tests use `sandbox_apply`, not this (18 Dec 2026, group cr/iterm2-libs) (searched for in group cr/unsourced-11, 21 Dec 2026, without a source; not searched again) | A noisy stub that reads no argument, applies nothing and returns -1 with `ENOTSUP`, `sandbox_apply`'s failure convention: nothing is relaxed |
| `NSAttributedString.m` (Foundation) | The string of `NSPresentationIntentAttributeName` (18 Dec 2026, group cr/iterm2-libs) (searched for in group cr/unsourced-9, 20 Dec 2026, without a source; not searched again) | It holds its own name; the attribute is kept, not applied |
| `CAKeyframeAnimation.m`, `CAEmitterLayer.m` (QuartzCore) | The strings of `kCAAnimationLinear`, `kCAEmitterLayerPoint` and `kCAEmitterLayerAdditive`, and of the default they stand beside (the unordered render mode) (18 Dec 2026, group cr/iterm2-libs) (searched for in group cr/unsourced-9, 20 Dec 2026, without a source; not searched again) | Each holds its own name; the unordered mode is held as nil |
| `CGColorSpace.m`, `CGContext.m`, `CGWindowList.m` (CoreGraphics) | The string of `kCGColorSpaceExtendedDisplayP3`; the signatures of `CGContextSetFontSmoothingStyle`, `CGContextGetFontSmoothingStyle` and `CGSDefaultConnectionForThread` (only their names are known, from iTerm2's imports) (18 Dec 2026, group cr/iterm2-libs) (searched for in group cr/unsourced-9, 20 Dec 2026, without a source; not searched again) | The color space holds its own name, as the other names there do, and is matched by Display P3's profile; the smoothing style is an `int` kept with the context and read back; the connection takes no argument and is the process's one |
| `AXUIElement.c` (ApplicationServices) | The string of `kAXTrustedCheckOptionPrompt` (18 Dec 2026, group cr/iterm2-libs) (searched for in group cr/unsourced-9, 20 Dec 2026, without a source; not searched again) | It holds its own name; no process is trusted, so asking is a noisy stub |
| `NSPersistentStoreCoordinator.m` (CoreData) | The string of `NSSQLiteManualVacuumOption` (18 Dec 2026, group cr/iterm2-libs) (searched for in group cr/unsourced-11, 21 Dec 2026, without a source; not searched again) | It holds its own name, as the store's other options there do |
| `CNContactFetchRequest.m`, `CNContactStore.m` (Contacts) | The strings of the six contact keys (`CNContactGivenNameKey` …) and of `CNErrorDomain` (18 Dec 2026, group cr/iterm2-libs) (searched for in group cr/unsourced-11, 21 Dec 2026, without a source; not searched again) | Each holds its own name; the store has no contacts |
| `DCAppAttestService.m` (DeviceCheck) | The string of `DCErrorDomain` (18 Dec 2026, group cr/iterm2-libs) (searched for in group cr/unsourced-11, 21 Dec 2026, without a source; not searched again) | It holds its own name; the service is not supported |
| `CFURLResources.c` (CoreFoundation) | The string of `NSURLContentTypeKey` (18 Dec 2026, group cr/keepassxc-libs) (searched for in group cr/unsourced-9, 20 Dec 2026, without a source; not searched again) | It holds its own name (decided 16 Dec 2026): iTerm2 passes it back by symbol; `CFURLCopyResourcePropertyForKey` answers it, Foundation's `NSURL` does not yet |
| `CMIOHardware.h` (CoreMediaIO) | The values of the system object, of the devices property's selector and of the result codes (19 Dec 2026, group cr/vscodium-libs; CoreAudio's same-named values were first used by analogy and removed) (searched for in group cr/unsourced-11, 21 Dec 2026, without a source; not searched again) | Not defined: `CMIOObjectGetPropertyData` answers every property of every object as empty (no bytes, `noErr`), as there are no devices; a NULL address or `dataUsed` is `paramErr` |
| `ForceFeedbackConstants.h` (ForceFeedback) | The values of `FF_OK` and the `FFERR_` codes (19 Dec 2026, group cr/vscodium-libs; COM's codes of the same meaning were first used and removed) (searched for in group cr/unsourced-11, 21 Dec 2026, without a source; not searched again) | Not defined: the functions return COM's HRESULTs (`S_OK`, `E_INVALIDARG`, `E_NOINTERFACE`, from `CFPlugInCOM.h`) |
| `GCController.m` (GameController) | The strings of `GCControllerDidConnectNotification`, `GCControllerDidDisconnectNotification` and the `GCHapticsLocality` values; the value of `GCHapticDurationInfinite` (19 Dec 2026, group cr/vscodium-libs) (searched for in group cr/unsourced-11, 21 Dec 2026, without a source; not searched again) | Each string holds its own name (decided 16 Dec 2026); the duration is `INFINITY`, as the documentation describes it as infinite. No notification is ever posted |
| `CHHapticPattern.m` (CoreHaptics) | The strings of the event types and parameter identifiers VSCodium imports (19 Dec 2026, group cr/vscodium-libs) (searched for in group cr/unsourced-11, 21 Dec 2026, without a source; not searched again) | Each holds its own name |
| `CBManager.m` (CoreBluetooth) | The strings of the advertisement data keys and `CBCentralManagerScanOptionAllowDuplicatesKey` (19 Dec 2026, group cr/vscodium-libs) (searched for in group cr/unsourced-11, 21 Dec 2026, without a source; not searched again) | Each holds its own name; no advertisement is ever reported |
| `MLFeatureValue.m` (CoreML) | The string of `MLModelErrorDomain` (19 Dec 2026, group cr/vscodium-libs) (searched for in group cr/unsourced-11, 21 Dec 2026, without a source; not searched again) | It holds its own name |
| `StoreKit.m` (StoreKit) | The string of `SKErrorDomain` (19 Dec 2026, group cr/vscodium-libs) (searched for in group cr/unsourced-11, 21 Dec 2026, without a source; not searched again) | It holds its own name |
| `MediaAccessibility.c` (MediaAccessibility) | The string of `kMACaptionAppearanceSettingsChangedNotification` (19 Dec 2026, group cr/vscodium-libs) (searched for in group cr/unsourced-11, 21 Dec 2026, without a source; not searched again) | It holds its own name; it is never posted |
| `UTCoreTypes.h`, `UTCoreTypes.m` (UniformTypeIdentifiers) | The identifiers of `UTTypeInternetLocation` and `UTTypeInternetShortcut` (19 Dec 2026, group cr/vscodium-libs) (searched for in group cr/unsourced-9, 20 Dec 2026, without a source; not searched again) | Each is its own name, a type nothing declares |
| `CGColorSpace.m` (CoreGraphics) | The strings of `kCGColorSpaceDisplayP3_PQ` and `kCGColorSpaceITUR_2020_sRGBGamma` (19 Dec 2026, group cr/iina-utm-libs) (searched for in group cr/unsourced-9, 20 Dec 2026, without a source; not searched again) | Each holds its own name; no profile matches them, and they draw as the device's RGB, as the other HDR names do |
| `CALayer.m`, `CATransition.m` (QuartzCore) | The strings of `kCAContentsFormatRGBA8Uint`, `kCAContentsFormatRGBA16Float`, `kCATransition`, and of the transition types and subtypes, which were declared and defined nowhere before (19 Dec 2026, group cr/iina-utm-libs) (searched for in group cr/unsourced-9, 20 Dec 2026, without a source; not searched again) | Each holds its own name; a layer's contents format starts as RGBA8Uint, a transition's type as fade |
| `ColorSyncProfile.c` (ColorSync) | The strings of `kColorSyncGenericRGBProfile` and of the four tag constants (`kColorSyncSigRedColorantTag`, ...) (19 Dec 2026, group cr/iina-utm-libs) (searched for in group cr/unsourced-11, 21 Dec 2026, without a source; not searched again) | Each holds its own name; `ColorSyncProfileCopyTag` and `ColorSyncProfileContainsTag` map them to ICC.1:2010's signatures (`rXYZ`, `gXYZ`, `bXYZ`, `wtpt`) and also take a tag's four characters |
| `CABase.m` (QuartzCore) | The members of `CAFrameRateRangeDefault` (19 Dec 2026, group cr/iterm2-selectors) (searched for in group cr/unsourced-9, 20 Dec 2026, without a source; not searched again) | `{0, 0, 0}`, read as the display's own rate; `CAAnimation.preferredFrameRateRange` starts there |
| `CNContactFormatter.m` (Contacts) | The strings of `CNContactPhoneticGivenNameKey`, `CNContactPhoneticFamilyNameKey` and `CNContactPhoneticOrganizationNameKey` (19 Dec 2026, group cr/iterm2-selectors) (searched for in group cr/unsourced-11, 21 Dec 2026, without a source; not searched again) | Each holds its own name (decided 16 Dec 2026); used inside the formatter's key descriptor, not exported |
| `WKWebView.m` (WebKit) | The directory of the stores `WKWebsiteDataStore.dataStoreForIdentifier:` makes, and each store's name in it (19 Dec 2026, group cr/iterm2-selectors) (searched for in group cr/unsourced-9, 20 Dec 2026, without a source; not searched again) | `~/Library/WebKit/<bundle identifier>/WebsiteDataStore/<UUID>`, its cache under `~/Library/Caches`; no designated app reads the path |
| `NSAttributedStringDocuments.m` (AppKit) | The keys of a web archive's resource besides `WebMainResource` (`WebResourceData`, `WebResourceMIMEType`, `WebResourceTextEncodingName`, `WebResourceURL`, `WebResourceFrameName`) (25 Dec 2026, group cr/panels-documents-1) | Named after WebKit's documented `WebResource` properties; only the writer uses them, the reader takes the main resource's one data value and a character set name from its strings |

### Open

| Where | What has no source | What Minkar does |
|---|---|---|
| `ApplePS2Device.h` | `kSC_Pause`, the byte the Pause key sends in scan code set 1: Brouwer's "Keyboard scancodes" and FreeBSD give the sequence that key sends (its prefix `e1`, which no other key uses), but no source says which single byte the name stands for (group unsourced-5, below) | Not defined: nothing in the tree uses it |
| `err_iokit.sub` | A text for the USB codes 4, 5, 8, 9, 82–85 and 88–92 | None: `mach_error_string` gives "unknown error code", as the reference build does |
| `err_libkern.sub` | A text for the kext-collection codes 0x1c–0x1f | None: "unknown error code" |
| `architecture/byte_order.h` (xnu and the SDK) | The types of `NXSwappedFloat`, `NXSwappedDouble` and of the functions that use them; the argument and result type of the `NXSwap*Long*` functions | `unsigned long`; the little-endian Long conversions keep 4 bytes, from `<mach-o/fat.h>` (APSL 2.0; accepted as the source on 10 Dec 2026) |
| `membership.h` | `ID_TYPE_UUID`, `ID_TYPE_GROUP_NFS`, `ID_TYPE_USER_NFS` | The values written there (6, 7, 8); membership is not measured, since the reference build's answers are not the original's. Kept because apps use this interface; its only recorded origin is the incident of 1 Dec 2026, and it has no allowed source |
| `membershipPriv.h` | `SID_TYPE_USER`, `SID_TYPE_GROUP`, `MBR_REC_TYPE_USER`, `MBR_REC_TYPE_GROUP`, `ID_TYPE_UID_OR_GID`, `ID_TYPE_NAME`, `ID_TYPE_WINDOWS_FQN` | The values written there, for the same reason. Kept because apps use this interface; its only recorded origin is the incident of 1 Dec 2026, and it has no allowed source |
| `ntsid.h` | The layout of `nt_sid_t` (its members, their order and types); the kernel's `<sys/kauth.h>` describes `ntsid_t`, not the user-space type, so it is not a source for its layout or packing (decided 11 Dec 2026) | The members written there, with the natural alignment of their types and no packing. Kept because apps use this interface; its only recorded origin is the incident of 1 Dec 2026, and it has no allowed source |
| `membership.c` | What `mbr_identifier_translate` gives for a NULL identifier or a size of 0, for a translation to the same kind, and for the targets `ID_TYPE_UID_OR_GID` and `ID_TYPE_NAME`; which group kinds `mbr_check_membership_ext` takes (not `ID_TYPE_GROUPNAME`) and what it gives for another | What the code did before: `EINVAL`, a copy, and `EIO`. Kept because apps use this interface; its only recorded origin is the incident of 1 Dec 2026, and it has no allowed source |
| `sys/acl.h` (libsystem_c and the SDK's two copies) | `ACL_UNDEFINED_ID` | Not defined; acl(9) names it without a value, and FreeBSD's `((uid_t)-1)` is FreeBSD's only |
| `sys/acl.h` (libsystem_c and the SDK's two copies) | The availability annotations of `acl_maximal_permset_mask_np`, `acl_get_permset_mask_np`, `acl_set_permset_mask_np` | None written |
| `si_compare.c` (libsystem_info) | Whether `si_destination_compare` with statistics orders by two different round trip times, by Wi-Fi or cellular interfaces, or by netsrc's AWDL and temporary-address flags: the test VM records only the minimum round trip time and has only Ethernet, loopback and tunnel interfaces. Whether the connection history goes by the successes or by the round trip time (a route with successes always has one). Whether rule 7 goes by the source's address or by its label in the kernel's policy table (the same with the default table). How rule 7 treats an IPv4-compatible source (`::/96`, which RFC 6724's policy table lists): the kernel refuses to assign one (`in6.c`, `SIOCAIFADDR_IN6` gives `EINVAL`), so it is never a source and could not be measured. Which rule puts a destination with a `sa_len` of 0 or 1 before a well-formed one that netsrc gives no source: rule 8 (its scope is 0) and an earlier rule give the same order in every case measured | None of the first ones is used; a known round trip time against an unknown one measured to make no difference. The history goes by the successes, rule 7 by the address (6to4's `2002::/16` and Teredo's `2001::/32` only; an IPv4-compatible source is not a transition one). A `sa_len` of 0 or 1 is decided by rule 5, as `sa_len` 2 to 4 measured to be decided before rule 8. Measured and matched (13 Dec 2026): rule 7 (a 6to4 or Teredo source goes after a native one, whatever the interface) and the connection history (more than 10 attempts and no success go after a destination with successes, before rule 1 and the routeable check: measured 13 Dec 2026 with a destination that has successes but no source), and the loopback rule, skipped like the directly-attached one between two destinations without a usable route (measured 13 Dec 2026 with lo0 without addresses: one IPv4 destination through lo0 against three without a usable route, with statistics true and false; IPv6 through lo0 not measured) |
| `ABCAPI.m` (AddressBook) | The strings of `kABPersonRecordType` and `kABTitleProperty`: the documentation gives the names, not the strings | Each holds its own name (decided 16 Dec 2026): LibreOffice gives them back to the address book's functions and never reads them |
| `CTFontCollection.h`, `CTFontDescriptor.m` (CoreText) | The strings of `kCTFontCollectionRemoveDuplicatesOption` and `kCTFontEnabledAttribute` | Each holds its own name (decided 16 Dec 2026): LibreOffice gives them back to CoreText's functions and never reads them |
| `NSTextContent.m` (AppKit) | The strings of `NSTextContentTypeUsername`, `NSTextContentTypePassword`, `NSTextContentTypeOneTimeCode`, `NSTextContentTypeName`, `NSTextContentTypeTelephoneNumber`, `NSTextContentTypeEmailAddress` and `NSTextContentTypeURL`: the documentation gives the names, not the strings | Each holds its own name (decided 16 Dec 2026): SwiftUI's AppKit engine sets them on text fields, and nothing reads them back |
| `NSSpeechSynthesizer.m` (AppKit) | The strings of `NSVoiceIdentifier`, `NSVoiceAge`, `NSVoiceGender`, `NSVoiceDemoText`, `NSVoiceLocaleIdentifier`, `NSVoiceSupportedCharacters`, `NSVoiceIndividuallySpokenCharacters` and of the `NSVoiceGender*` values: the documentation gives the names, not the strings (`NSVoiceName` and `NSVoiceLanguage` come from VLC's source, which reads them as strings) | Each holds its own name (decided 16 Dec 2026): VLC reads only the name and the language |
| `CTFontDescriptor.m`, `CTTypesetter.m` (CoreText) | The strings of `kCTFontCascadeListAttribute` and `kCTTypesetterOptionForcedEmbeddingLevel`: the documentation gives the names, not the strings | Each holds its own name (decided 16 Dec 2026): HarfBuzz, in VLC's subtitle plugins, passes them by symbol |
| `CoreText.h` (CoreText) | The values of the `kCTVersionNumber` constants after `kCTVersionNumber10_10` (HarfBuzz, MIT, gives that one: `0x00070000`) | Not defined; `CTGetCoreTextVersion` answers `kCTVersionNumber10_10`, which HarfBuzz compares against |
| `HITheme.h` (Carbon) | Whether `HIThemeTextInfo` is packed: the HITheme Reference gives its members, their types and their order, not their alignment (17 Dec 2026, group carbon-events-abtypes) | Each member's natural alignment (two bytes of padding after `fontID`, `font` at offset 40). Since a packed structure would end before `truncationHappened` (version 0) or `font` (version 1) lie here, `HIThemeDrawTextBox` reads only `version`, `state`, `fontID` and the enumerations after them, never `font`, and does not write `truncationHappened`: it draws with the theme font. LibreOffice's `libvclplug_osxlo` uses the structure |
| `sandbox.c` (libsystem_sandbox) | The text of `APP_SANDBOX_READ` and `APP_SANDBOX_READ_WRITE`: Chromium's `sandbox/mac/seatbelt_extension.cc` declares them, without their value (19 Dec 2026, VSCodium) | Minkar's own names (`org.minkar.sandbox-extension.read`, `.read-write`); callers only pass them back to `sandbox_extension_issue_file`, which issues nothing yet |
| `NSWindow.m`, `NSScrollView.m`, `NSFont.m` (AppKit) | The strings of `NSWindowDidChangeScreenNotification`, `NSWindowDidChangeOcclusionStateNotification`, the three `NSScrollView*LiveScrollNotification`s and `NSFontSetChangedNotification`: the documentation gives the names, not the strings (18 Dec 2026, group cr/iterm2-libs) | Each holds its own name (decided 16 Dec 2026): iTerm2 observes them by symbol |
| `NSBitmapImageRep.m`, `NSImageRep.m`, `NSImageStandardImages.m`, `NSOutlineView.m`, `NSAttributedString.m` (AppKit) | The strings of `NSImageFrameCount`, `NSImageCurrentFrame`, `NSImageCurrentFrameDuration`, `NSImageHintInterpolation`, `NSImageNameTouchBarColorPickerFill`, `NSOutlineViewDisclosureButtonKey` and `NSWritingDirectionAttributeName` (18 Dec 2026, group cr/iterm2-libs) | Each holds its own name (decided 16 Dec 2026): iTerm2 passes them back by symbol |
| `NSTypesetter_concrete.m` (AppKit) | What `baselineOffsetInLayoutManager:glyphIndex:` measures from (20 Dec 2026): the documentation page cannot be read without a browser, and no open source at hand implements it | The distance from the bottom of the glyph's line fragment up to its baseline (the line's descent), as iTerm2 reads it (half of it, negated, is its underline offset); the font's descent when the glyph is not laid out |
| `CTFontDescriptor.m` (CoreText) | The strings of `kCTFontFeatureTypeNameKey` and `kCTFontFeatureSelectorNameKey` (18 Dec 2026, group cr/iterm2-libs; `kCTFontFeatureTypeSelectorsKey` has a source since 21 Dec 2026, below) | Each holds its own name (decided 16 Dec 2026) |
| `MTKTextureLoader.m` (MetalKit) | The string of `MTKTextureLoaderOptionTextureStorageMode` (18 Dec 2026, group cr/iterm2-libs) | It holds its own name; there is no Metal device, so no texture is made |
| `pcsclite.h` (PCSC) | Whether `SCARD_READERSTATE` is packed: the documentation gives its members, their types and their order, not their alignment (18 Dec 2026, group cr/keepassxc-libs). Waiting: no designated app calls `SCardGetStatusChange` | Each member's natural alignment. There is no reader, so only the PnP pseudo-reader and unknown names are answered |
| `NSImageRep.m` (AppKit) | The string of `NSImageHintUserInterfaceLayoutDirection` (18 Dec 2026, group cr/keepassxc-libs) | It holds its own name (decided 16 Dec 2026): KeePassXC passes it back by symbol; the hint changes nothing, as no image is drawn flipped |
| `MPNowPlayingInfoCenter.m` (MediaPlayer) | The string of `MPNowPlayingInfoPropertyCurrentPlaybackDate` (19 Dec 2026, group cr/vscodium-libs) | It holds its own name, as the file's other keys |
| `UserNotifications.m` (UserNotifications) | The string of `UNNotificationAttachmentOptionsTypeHintKey` (19 Dec 2026, group cr/vscodium-libs) | It holds its own name; notifications have no attachments yet |
| `VTSession.c`, `VTSession.h` (VideoToolbox) | The strings of `kVTCompressionPropertyKey_EncoderID`, `_MaxKeyFrameIntervalDuration`, `_ReferenceBufferCount` and `kVTEncodeFrameOptionKey_BaseFrameQP` (19 Dec 2026, group cr/vscodium-libs) | Each holds its own name; no encoder is registered |
| `CVConstants.c`, `CVPixelBuffer.h` (CoreVideo) | The string of `kCVImageBufferAmbientViewingEnvironmentKey` (19 Dec 2026, group cr/vscodium-libs) | It holds its own name |
| `ASWebAuthenticationSession.m` (AuthenticationServices) | The strings of `ASAuthorizationOperationLogin` and `ASAuthorizationOperationRefresh` (19 Dec 2026, group cr/vscodium-libs) | Each holds its own name |
| `MTLCommandDescriptors.m` (Metal) | The strings of `MTLCommonCounterTimestamp`, `MTLCommonCounterSetTimestamp` and the three device notifications (19 Dec 2026, group cr/vscodium-libs) | Each holds its own name; no device notification is ever posted |
| `CIDetector.m` (CoreImage) | The strings of `CIDetectorTypeFace`, `CIDetectorTypeText`, `CIDetectorAccuracy`, `CIDetectorAccuracyLow` and `CIDetectorAccuracyHigh` (19 Dec 2026, group cr/vscodium-libs) | Each holds its own name |
| `Vision.m` (Vision) | The strings of the 17 `VNBarcodeSymbology` values VSCodium imports (19 Dec 2026, group cr/vscodium-libs) | Each holds its own name; no symbology is supported |
| `AVCapture.m` (AVFoundation) | The strings of `AVCaptureDeviceTypeMicrophone` and `AVCaptureDeviceTypeContinuityCamera` (19 Dec 2026, group cr/vscodium-libs) | Each holds its own name; no device of either type exists |
| `NSImageRep.m` (AppKit) | The string of `NSImageHintCTM` (19 Dec 2026, group cr/vscodium-libs) | It holds its own name |
| `MTLMoreDescriptors.m` (Metal) | The string of `MTLCommandBufferEncoderInfoErrorKey` (19 Dec 2026, group cr/iina-utm-libs) | It holds its own name (decided 16 Dec 2026) |
| `MTKTextureLoader.m` (MetalKit) | The strings of `MTKTextureLoaderOptionSRGB`, `MTKTextureLoaderOptionOrigin` and `MTKTextureLoaderOriginBottomLeft` (19 Dec 2026, group cr/iina-utm-libs) | Each holds its own name |
| `MTKTextureLoader.m` (MetalKit) | The strings of `MTKTextureLoaderErrorDomain` and `MTKTextureLoaderErrorKey`: the documentation gives the names, not the strings (25 Dec 2026, group cr/system-questions-1) | Each holds its own name; `newTextureWithCGImage:options:error:` without a Metal device gives an error in that domain, its description under that key, code 0 (no codes are documented) |
| `hv_types.h` (Hypervisor) | The values of the `hv_return_t` constants, of the register names, of the VMX capability fields, of the memory flags and of the options (19 Dec 2026, group cr/iina-utm-libs) | None is defined: every function fails with Mach's `KERN_NOT_SUPPORTED`, never with success, and reads no such value |
| `HITheme.h` (Carbon) | The values of `kHIThemeFocusRingOnly`, `kHIThemeFocusRingAbove` and `kHIThemeFocusRingBelow` (19 Dec 2026, group cr/cyberduck-skim-swift) | 0 to 2, in the order the HITheme Reference names them |
| `CISampler.m` (CoreImage) | The strings of the eight `kCISampler...` options (19 Dec 2026, group cr/cyberduck-skim-swift) | Each holds its own name |
| `vmnet.h` (vmnet) | The values of the `vmnet_return_t` constants, of the operating modes and of the interface events (19 Dec 2026, group cr/iina-utm-libs) | None is defined: every call fails with `KERN_NOT_SUPPORTED`; `vmnet_start_interface` calls its handler with that failure and gives NULL |
| `vmnet.c` (vmnet) | The strings of the eleven interface keys UTM imports (19 Dec 2026, group cr/iina-utm-libs) | Each holds its own name |
| `VZConfiguration.h`, `VZConfiguration.m` (Virtualization) | The values of `VZErrorCode` (but for `VZErrorInstallationFailed`, 10007, which UTM gives; group cr/unsourced-13, below); the values of `VZDiskImageCachingMode`, `VZDiskImageSynchronizationMode` and `VZEFIVariableStoreInitializationOptions` (19 Dec 2026, group cr/iina-utm-libs) | No code or case is defined: failures are `NSCocoaErrorDomain` errors (`NSFeatureUnsupportedError`), and the modes are kept as given |
| `VZVirtualMachine.h` (Virtualization) | The values of `VZVirtualMachineState` (19 Dec 2026, group cr/iina-utm-libs) | None is defined: `isSupported` is NO, no machine starts, and its state reads 0, which is not claimed to be any case |
| `NSPressureConfiguration.h` (AppKit) | The values of the `NSPressureBehavior` constants (19 Dec 2026, group cr/iina-utm-libs) | The type is declared and the constants are not; a configuration keeps the number it is made with, and `set` is a noisy stub |
| `VTSession.c` (VideoToolbox) | The strings of five compression keys and of the twelve H.264 profile levels IINA imports (19 Dec 2026, group cr/iina-utm-libs) | Each holds its own name; no encoder reads them, since none is registered |
| `VTPixelTransfer.c` (VideoToolbox) | The strings of the four pixel transfer keys and of `kVTScalingMode_CropSourceToCleanAperture` (19 Dec 2026, group cr/iina-utm-libs) | Each holds its own name; the transfer converts into the destination's Y'CbCr matrix, and fails (`kVTPixelTransferNotSupportedErr`) where a conversion of primaries, transfer function or clean aperture would be needed |
| `MPNowPlayingInfoCenter.m` (MediaPlayer) | The strings of `MPNowPlayingInfoPropertyChapterCount`, `...ChapterNumber`, `...PlaybackQueueCount` and `...PlaybackQueueIndex` (19 Dec 2026, group cr/iina-utm-libs) | Each holds its own name, as the others' |
| `AVSampleBufferAudioRenderer.m` (AVFoundation) | The strings of `AVSampleBufferAudioRendererOutputConfigurationDidChangeNotification` and `AVSampleBufferAudioRendererWasFlushedAutomaticallyNotification` (19 Dec 2026, group cr/iina-utm-libs) | Each holds its own name; neither is posted, since the renderer neither changes its output nor flushes by itself |
| `AccessoryAccess.h` (AccessoryAccess) | The methods of `AAUSBAccessory`, `AAUSBAccessoryManager` and `AAUSBAccessoryMatchingCriteria` (19 Dec 2026, group cr/iina-utm-libs) | The classes only; any message they do not implement is a noisy stub that answers nil |
| `CoreDisplay.h` (CoreDisplay) | The signature and the dictionary of `CoreDisplay_DisplayCreateInfoDictionary` (19 Dec 2026, group cr/iina-utm-libs) | Minkar's own signature (a display ID in, a dictionary out); a noisy stub that gives an empty dictionary |
| `PIP.h` (PIP, private) | The methods of `PIPViewController`, and its superclass (19 Dec 2026, group cr/iina-utm-libs) | A subclass of `NSViewController`, by its name; any message it does not implement is a noisy stub that answers nil |
| `NSControl.h` (AppKit) | The values of `NSControlBorderShape` (`Automatic`, `Capsule`, `RoundedRectangle`, `Circle`): the documentation gives the names, in that order, not their numbers (19 Dec 2026, group cr/iterm2-selectors) | 0 to 3 in that order; iTerm2 sets a button's border shape by them |
| `NSTouch.h` (AppKit) | The values of `NSTouchTypeDirect` and `NSTouchTypeIndirect`, and of their masks: the documentation gives the names, in that order, and each mask as its type's (`NSTouchTypeMaskFromType`), not their numbers (19 Dec 2026, group cr/iterm2-selectors) | 0 and 1, and one bit for each type; `NSView.allowedTouchTypes` is indirect by default. Minkar's events carry no touches |
| `NSPageController.h` (AppKit) | The values of `NSPageControllerTransitionStyle` (`StackHistory`, `StackBook`, `HorizontalStrip`): the documentation gives the names, in that order, not their numbers (19 Dec 2026, group cr/iterm2-selectors) | 0 to 2 in that order; kept, the pages change at once in every style |
| `NSAnimator.m` (AppKit) | The pacing of a change made through an animator when neither the animation nor `NSAnimationContext` gives a timing function: the documentation read for this does not say which it is (22 Dec 2026, group cr/iina-launch-stubs) | The default timing function of the tree's Core Animation (`kCAMediaTimingFunctionDefault`); since group cr/quartz-timing-1 Core Animation itself paces a `CAAnimation` without one linearly, as its `timingFunction` page says, which does not decide this case; the value reaches its end at the group's duration whatever the pacing |
| `NSRuleEditor.h`, `NSRuleEditor.m` (AppKit) | The values of `NSRuleEditorRowType` (`Simple`, `Compound`) and the string of `NSRuleEditorRowsDidChangeNotification`: the documentation gives the names, in that order, not their numbers or the string (23 Dec 2026, group cr/shared-stubs-2) | 0 and 1 in that order, which the delegate is given; the notification holds its own name. IINA and Transmission add rows with `addRow:` |
| `Files.c` (CoreServices) | The value of `kFSCatInfoVolume`, and where `FSCatalogInfo` holds the volume: the File Manager's documentation lists the catalog information bits, one each, in order (text encoding, node flags, volume, ...), and the structure's first members (`nodeFlags`, a `UInt16`, then `volume`), not their numbers or offsets; the order was not checked against the page in the clean room, which has no network (23 Dec 2026, group cr/shared-stubs-2) | The third bit, 0x4; the volume 2 bytes in, the same whether the structure is packed or not, and the only member written. VLC reads the volume of the disc it opens |
| `NSWindow.h` (AppKit) | The values of `NSDirectSelection`, `NSSelectingNext` and `NSSelectingPrevious`: the documentation gives the names, in that order, not their numbers (23 Dec 2026, group cr/appkit-stubs-3) | 0 to 2 in that order, as `keyViewSelectionDirection` returns them (direct outside a selection, next or previous while the window moves the key view); the type stays `int`. VSCodium reads it through its browser engine |
| `NSFileWrapper.h` (AppKit) | The values of `NSFileWrapperReadingImmediate`, `NSFileWrapperReadingWithoutMapping`, `NSFileWrapperWritingAtomic` and `NSFileWrapperWritingWithNameUpdating`: the documentation, read from memory in the clean room, which has no network, gives the names in that order; their numbers were not checked against it (24 Dec 2026, group cr/appkit-selectors-4) | One bit each in that order (1 and 2 for each type); Skim writes a lone RTFD file with `NSFileWrapperWritingAtomic` and everything else with 0. Every write goes to a sibling first and is then renamed into place, so an atomic write and a plain one behave alike |
| `AXUIElement.h` (ApplicationServices) | The values of `kAXErrorInvalidUIElement`, `kAXErrorAttributeUnsupported`, `kAXErrorActionUnsupported`, `kAXErrorNotificationUnsupported`, `kAXErrorNotImplemented`, `kAXErrorNotificationAlreadyRegistered`, `kAXErrorNotificationNotRegistered`, `kAXErrorNoValue`, `kAXErrorParameterizedAttributeUnsupported` and `kAXErrorNotEnoughPrecision`: the AXError reference gives each name with its number; the clean room, which has no network, wrote them from memory of that page, in its order, and did not check them (24 Dec 2026, group cr/accessibility) | -25202 and -25205 to -25214, between the errors the tree already had; ApplicationServices and AppKit's accessibility server answer with them |
| `AXNotificationConstants.h` (ApplicationServices) | The strings of `kAXMenuOpenedNotification` and `kAXMenuClosedNotification`: the documentation gives their names and meaning, not their strings (24 Dec 2026, group cr/accessibility) | Each holds its own name; AppKit posts them when a menu begins and ends tracking |
| `NSAttributedString.h` (Foundation) | The values of `NSInlinePresentationIntent`, `NSAttributedStringMarkdownParsingFailurePolicy`, `NSAttributedStringMarkdownInterpretedSyntax`, `NSPresentationIntentKind` and `NSPresentationIntentTableColumnAlignment`, and the strings of `NSInlinePresentationIntentAttributeName`, `NSAlternateDescriptionAttributeName`, `NSImageURLAttributeName`, `NSLanguageIdentifierAttributeName` and `NSMarkdownSourcePositionAttributeName`: the documentation, read from memory in the clean room (no network), gives the names in their order, not their values (24 Dec 2026, group cr/appkit-selectors-4) | Each enumeration counts from 0 in that order, the inline intents one bit each in that order; each name holds its own name (decided 16 Dec 2026). Sparkle (Cyberduck, IINA) reads release notes through them |
| `CAKeyframeAnimation.m` (QuartzCore) | The strings of `kCAAnimationDiscrete`, `kCAAnimationPaced`, `kCAAnimationCubic`, `kCAAnimationCubicPaced`, `kCAAnimationRotateAuto` and `kCAAnimationRotateAutoReverse`: the documentation gives the names and what each mode does, not their strings (25 Dec 2026, group cr/appkit-unimplemented-1) | Each holds its own name, as `kCAAnimationLinear` does; the renderer follows a keyframe animation's path by them (calculation and rotation modes) |
| `PDFDocument.h` (PDFKit) | The values of `kPDFPrintPageScaleNone`, `kPDFPrintPageScaleToFit` and `kPDFPrintPageScaleDownToFit`: the documentation, read from memory in the clean room, which has no network, gives the names in that order, not their numbers (26 Dec 2026, group cr/appkit-missing-calls-1) | 0 to 2 in that order; `printOperationForPrintInfo:scalingMode:autoRotate:` fits each page by them. Skim prints by them |
| `NSLayoutManager.h` (AppKit) | The values of `NSGlyphPropertyNull`, `NSGlyphPropertyControlCharacter`, `NSGlyphPropertyElastic` and `NSGlyphPropertyNonBaseCharacter`: the documentation, read from memory in the clean room, gives the names in that order, not their numbers (26 Dec 2026, group cr/appkit-missing-calls-1) | One bit each in that order, as `getGlyphsInRange:glyphs:properties:characterIndexes:bidiLevels:` gives them |
| `NSColor.m` (AppKit) | The name of the exception `catalogNameComponent`, `colorNameComponent` and `patternImage` raise for a color of another type: the documentation says one is raised, not which (26 Dec 2026, group cr/appkit-missing-calls-1) | `NSInternalInconsistencyException`, the name AppKit raises for a call the object's state does not allow |
| `NSScriptObjectSpecifiers.m` (Foundation) | The four-character codes of an object specifier record's parts (`keyAEDesiredClass`, `keyAEContainer`, `keyAEKeyForm`, `keyAEKeyData`), of its forms (absolute position, name, unique ID, property, range, relative position, test, whose), of the absolute ordinals, of next and previous, of a range's ends, and of `typeAbsoluteOrdinal`, `typeCurrentContainer` and `typeObjectBeingExamined`: the Apple Event Manager's documentation, read from memory in the clean room, which has no network; the tree's `AEDataModel.h` gives only `typeObjectSpecifier`, `typeProperty`, `typeNull`, `typeEnumerated` and `typeType` (26 Dec 2026, group cr/appkit-interaction-1) | `+objectSpecifierWithDescriptor:` reads them as written there; a whose test is not supported and says so in the log |
| `NSTableView.m` (AppKit) | The user defaults key the columns are saved under and what is stored there: the documentation says they are saved in the user defaults under the autosave name, not how (26 Dec 2026, group cr/appkit-interaction-1) | Minkar's own: `NSTableView Columns <name>`, an array with each column's `Identifier` and `Width` in order; columns saved on the reference system are not read |
| `NSCharacterSet.m` (Foundation) | The key a character set is archived under (31 Dec 2026): the tree did not archive character sets | It holds its own name, `NSCharacterSetBitmapRepresentation`; the value is the documented bitmap representation; a set archived on the reference is not read |
| `NSFontDescriptor.m` (AppKit) | The key a font descriptor's attributes are archived under (27 Dec 2026, group cr/secure-coding-1): the tree did not archive descriptors and no public source gives the reference's key | It holds its own name, `NSFontDescriptorAttributes`; a descriptor archived on the reference is not read |
| `NSTextBlock.m`, `NSTextTable.m`, `NSTextTableBlock.m` (AppKit) | The keys a text block, a table and a table cell are archived under (27 Dec 2026, group cr/secure-coding-1) | Each holds its own name (`NSTextBlockBackgroundColor`, `NSTextBlockDimensions`, `NSTextTableNumberOfColumns`, `NSTextTableBlockStartingRow`...) |
| `NSTextList.m` (AppKit) | The keys a text list is archived under (27 Dec 2026, group cr/secure-coding-1) | Each holds its own name (`NSTextListMarkerFormat`, `NSTextListOptions`) |
| `NSShadow.m` (AppKit) | The keys a shadow is archived under (27 Dec 2026, group cr/secure-coding-1) | Each holds its own name (`NSShadowOffsetWidth`, `NSShadowOffsetHeight`, `NSShadowBlurRadius`, `NSShadowColor`) |
| `NSTextAttachment.m` (AppKit) | The keys a text attachment is archived under (27 Dec 2026, group cr/secure-coding-1) | Each holds its own name (`NSTextAttachmentFileContents`, `NSTextAttachmentFileName`); only a regular file's contents and name are archived |
| `NSBitmapImageRep.m` (AppKit) | The key a bitmap image rep is archived under (27 Dec 2026, group cr/secure-coding-1) | `NSTIFFRepresentation`, the tree's key for NSImage's TIFF |
| `NSBezierPath.m` (AppKit) | The keys a Bezier path is archived under (27 Dec 2026, group cr/secure-coding-1) | Each holds its own name (`NSBezierPathElements`, `NSBezierPathPoints`, `NSBezierPathLineWidth`...) |
| `CAMediaTimingFunction.m` (QuartzCore) | The key a timing function's control points are archived under (27 Dec 2026, group cr/secure-coding-1) | It holds its own name, `CAMediaTimingFunctionControlPoints` |

**The PS/2 and interrupt controllers' hardware values (14 Dec 2026, group unsourced-1).** The
values of the 8042 controller, the PS/2 keyboard and mouse, the 8259 and the I/O APIC's version
register that the groups of 1 and 10 Dec 2026 had left without a source were taken from FreeBSD's
sources at the tag `release/14.2.0`, each file's license checked by its own header, the numbers
and their meaning only (no code, comments or structures): `sys/dev/atkbdc/atkbdcreg.h`
(BSD-3-Clause; SHA-256 `469a987311892b01d4cc4d2910b66f5c76af2026fe620a9a389c82ea7d596593`), `sys/dev/atkbdc/atkbd.c` (BSD-2-Clause; `60cae2491ebdbc08bc7639327e4ef8d7fe2d22d05601418e28cdf700f8c84f1b`),
`sys/dev/ic/i8259.h` (BSD-2-Clause; `ff3d0bdc5701b767243b7600ef3e6d308cb5f25ced4f2c090d6aec5b1422c298`), `sys/x86/include/apicreg.h` (BSD-2-Clause;
`751d83271f91031ce1d5c6d12a82826d32b85560e9c0b364a5370e976147e8e9`) and `sys/x86/x86/io_apic.c` (BSD-2-Clause; `dcd92de983ca1d6737c978263855627566a79afbc9f7d2f2c0ca9779de13b5fd`). Every value
matched the one already written, and none changed; the compiled kexts are the same. Each
header cites the macro it takes a value from. What they do not give is in the rows above.

**The 8259's and the ELCR's values (14 Dec 2026, group unsourced-3).** The values of
`Apple8259PIC.h` that had been marked that day were taken from FreeBSD's sources at the tag
`release/14.2.0` (commit `c8918d6c7412fce87922e9bd7e4f5c7d7ca96eb7`), each file's license checked by
its own header, the numbers and their meaning only (no code, comments or structures):
`sys/dev/ic/i8259.h` (BSD-2-Clause; SHA-256 `ff3d0bdc5701b767243b7600ef3e6d308cb5f25ced4f2c090d6aec5b1422c298`),
`sys/x86/isa/icu.h` (BSD-3-Clause; `5d1742b56d1472898f96e47fb673cd79f2a9904b855dfe03d4a0dca4254c1188`),
`sys/x86/isa/atpic.c` (BSD-2-Clause; `785e6797f040c7d7502d7afa9fd64a64356225d15ac7228399f1f9d380311319`),
`sys/x86/isa/elcr.c` (BSD-2-Clause; `ecdf26ce704fa4f410fabe9b9b97dbaca742a47a17dd654484e73e8833f4d181`) and
`sys/isa/isareg.h` (BSD-3-Clause; `50dad9ba490cf6c7e3e761991ddeebb0d4d1d246cef75139bc05935c6c2f02cf`).
The number of lines and the slave's line, the base ports, the ELCR ports (the second is the first plus
one, as `elcr.c` reads it), the port each command word goes to (from `i8259.h`'s even and odd
addresses and the ports `atpic.c` writes each word to), and the ICW1, ICW4, OCW2 and OCW3 bits
matched the values already written, and none changed. Three bits have another name there: Minkar's
`kPIC_ICW1_MBO`, `kPIC_ICW4_uPM` and `kPIC_OCW3_MBO` are FreeBSD's `ICW1_RESET`, `ICW4_8086` and
`OCW3_SEL`, whose meaning the same header gives. OCW2's level mask is the sum of its three level bits.
`kClockIRQ` had no source there and stayed marked (group unsourced-4 cited it, below); `PICShared.h`'s
marks are IOKit's interface, not the chip's, and FreeBSD does not give them for Darwin.

**The system timer's 8259 line (15 Dec 2026, group unsourced-4).** `kClockIRQ` of `Apple8259PIC.h`
was taken from FreeBSD's sources at the tag `release/14.2.0` (commit
`c8918d6c7412fce87922e9bd7e4f5c7d7ca96eb7`), the file's license checked by its own header, the number
and its meaning only (no code, comments or structures): `sys/x86/isa/clock.c` (BSD-3-Clause; SHA-256
`2221b64561be5266b0cb619a6509e08892c5c0644e23514eade9652fc8f2df63`), the i8254 timer's driver, whose
`attimer_attach` takes the timer's interrupt as source 0 (`intr_lookup_source(0)` and the IRQ resource
0) and hooks its interrupt handler to it. That number is FreeBSD's own; group unsourced-3's
`sys/x86/isa/atpic.c` (above) closes what it means on the 8259s: source 0 is `INTSRC(0)`, line
0 % 8 on chip 0 / 8, the master (`IO_ICU1`'s, IRQ base 0), and `atpic_vector`, the number
`atpic_handle_intr` indexes its sources by, is the chip's IRQ base plus the line. So the timer is
line 0 of the master, the value already written, which did not change; `Apple8259PIC.h` cites both
files and its mark is removed. The comment-stripped files are the same as before and the compiled
objects match.

**The other PS/2 values (15 Dec 2026, group unsourced-5).** Five of the six PS/2 values of
`ApplePS2Device.h` that FreeBSD's sources did not give with their meaning (group unsourced-1, above)
were taken from public sources, each file's license checked by its own header or, without one, by the
repository it was published in, the numbers and their meaning only (no code, comments or structures):
NetBSD's src at commit `801ea1ad6f14feab69b483488d687ff4efba8e59`, `sys/dev/pckbport/pckbdreg.h`
(SHA-256 `a958a7a5a828077631967d52eb80da2b103e82b02d365107562b23b7d099b7c2`) and
`sys/dev/pckbport/pmsreg.h` (`a23a603fd036c8ef515bc2c1104e47e647ad7c31f78a5908c4593959df63f0cd`), with
no license header of their own, so under the BSD license NetBSD publishes its repository with;
Haiku at commit `32e15a42c828a983eb58b9ca54065d2681475a2f`,
`src/add-ons/kernel/bus_managers/ps2/ps2_defs.h` (MIT;
`d4821d11ca5553a88f0c94e0776b8a0c97220cdaaa3f5d58b757453ce86b464a`); and Andries Brouwer's public
document "Keyboard scancodes", version 1.2g of 2009-07-07, pages `scancodes-1.html`
(`2a6ae61f7358cc6266bffe489dedf82544f2dc02ae2c39f915c2909332f67d65`), `scancodes-11.html`
(`38bd7ea1fd05e16fc6a10f1f5db96c2bc3d694cd8d18e2e1ae41cb95d2b1ce1d`), `scancodes-12.html`
(`aa9a26c845d103c666c6249071a140bccabb0f1737c83b0c74fdc157c67f09e1`) and `scancodes-13.html`
(`889605730c8f30d6b27690476d53212e8179d6434b577897e6bf850524fb9057`), which declares no license and
which the maintainer accepted to cite for facts only. OpenBSD's `pckbdreg.h`, `pmsreg.h` and
`i8042reg.h` at commit `76e74b3134c324036a9b69a305c3bba98c3f99bb` and NetBSD's `i8042reg.h` were read
too and give the same numbers or another meaning; they are not cited. Linux was not used.
- `kDP_SetDefaultsAndDisable` (0xF5, the value written, which did not change): to the keyboard it
  restores the defaults and disables it (Brouwer, section 12, command f5; NetBSD's `KBC_DISABLE`); to
  the mouse it only disables it (Brouwer, section 13, command f5; NetBSD's `PMS_DEV_DISABLE`).
  Disabling is what the drivers send it for when they stop. Its mark is removed.
- `kCB_SystemFlag`: bit 2 (0x04) of the 8042's command byte, "System flag" (Brouwer, section 11.2).
  NetBSD's and OpenBSD's `i8042reg.h` name that bit of the command byte otherwise (`KC8_CPU`), and
  their `KBS_WARM` is a bit of the status register, so they are not cited for it.
- `kDP_Resend`: 0xFE, the host's command asking the keyboard or the mouse to resend (Brouwer, sections
  12 and 13, command fe; NetBSD's `KBC_RESEND`), a command although the device's reply `kSC_Resend` has the
  same number.
- `kDP_GetMouseInformation`: 0xE9, "Get mouse information" (Brouwer, section 12), the mouse's status
  request (section 13, command e9; Haiku's `PS2_CMD_MOUSE_GET_INFO`).
- `kSC_SelfTestPassed`: 0xAA, what a device sends when its self-test passes (Brouwer, section 1.2, and
  section 12, command ff; NetBSD's `KBR_BAT_DONE`). Haiku's `PS2_REPLY_TEST_PASSED` (0x55) is the
  8042's own reply to its test (Brouwer, section 11.3), not a device's, and is not cited.

Nothing in the tree uses the last four, so, as the header does for the other device commands with a
source, they are cited in its comments and not defined; their marks are removed. `kSC_Pause` stays
marked (row above): the sources give the sequence the Pause key sends, not which single byte the name
stands for. No value written changed, and no value was defined. The objects of
ApplePS2Controller are the same byte for byte.

**The 8042's values without Linux (15 Dec 2026, group unsourced-6).** Until then `ApplePS2Device.h`
cited the build host's Linux headers (`include/linux/i8042.h` and, for the data port,
`arch/powerpc/include/asm/io.h`, GPL-2.0), which the maintainer had allowed on 9 Dec 2026 for the
numbers only, for eighteen values of the 8042: the data port, three bits of the status register,
nine controller commands and five bits of the command byte. The maintainer decided on 15 Dec 2026
that no value rests on Linux. Each of the eighteen now cites, with the same meaning, Haiku's
`ps2_defs.h` (MIT, above) and, but for the data port and the status register's bit 5, FreeBSD's
`sys/dev/atkbdc/atkbdcreg.h` at the tag `release/14.2.0` (commit
`c8918d6c7412fce87922e9bd7e4f5c7d7ca96eb7`; BSD-3-Clause; SHA-256
`469a987311892b01d4cc4d2910b66f5c76af2026fe620a9a389c82ea7d596593`); the data port also keeps FreeBSD's
atkbdc.4 in the tree. Brouwer's section 11 (the 8042) gives the same numbers and meanings; his index,
`scancodes.html` (`b94a1f603087c294a1a672479ea33fde87df2a4afb73b5de8d92960ad3bf463c`), gives the version
and date cited, 1.2g of 2009-07-07. Not cited, with another meaning: FreeBSD's `KBDS_AUX_BUFFER_FULL`
(0x21, the status register's bits 0 and 5 together, not bit 5 alone) and NetBSD's `KBS_TERR` (0x20, a
transmission error). NetBSD's and OpenBSD's `i8042reg.h` give most of the other numbers too, but not
the data port, and one of their comments (0x02) is unclear; they are not cited. No source gave another
value; none is left without a source, and no mark was added. Only comments changed: the header without
comments is the same, and no value written changed: ApplePS2Controller's objects and kext are the
same byte for byte, and gate M2 passes before and after (17 of 17). The header no longer cites Linux,
and its legend no longer lists it.

**The D libraries' values (14 Dec 2026, group unsourced-2).** The marks of `darwin.d` and `io.d`
that are DTrace's common interface (the order and types of the translated structures' members, the
binding versions of identifiers that other systems define too) were checked against the public D
libraries of illumos and FreeBSD, each file's license checked by its own header (CDDL-1.0), the data
only (orders, types, numbers, binding versions; no code, comments or translators): from illumos-gate
at commit `f28739e5d85ee5bb8b160d6adf16cde9d5a4b7c4`, `usr/src/lib/libdtrace/common/io.d.in` (SHA-256
`f9593b52b84ad2aee1a5389288b3e9d15f8de6ad087c9b0ae7335bcd07df2cd8`), `io.sed.in`
(`edbcbd1b874ebae5db9f88e62880073b2c082745736006b9b8b48e9a2a4736ad`), `procfs.d.in`
(`0d6058cfc92628f4783803b42e1a61ecc7902301c9b1ce6204c82d7c0222f0aa`), `procfs.sed.in`
(`45f754c83dc9d4c5e0046b7d9872dceb750ae4d04475943cab8f9f1b5466af30`), `sched.d`
(`454a293dfd41514ae2c92392058b6bf3d37833517bb5174a802e801dceaf20b4`) and `usr/src/uts/common/sys/procfs.h`
(`62f0f6f13647f900cf7cbe3bb61c3918605099234aa6860b741154f6d57e7cf6`); from FreeBSD at the tag
`release/14.2.0`, `cddl/lib/libdtrace/io.d` (`fd3b07d5f0b540be405a2198f64e18a9feda168341581649bea60bb73e8f40c5`),
`psinfo.d` (`16ec4206f3a278c1a7fed017821d1c23bd03d5a6d678c9900b5c0a34b9027fac`) and `sched.d`
(`bd6ffea1f51267cf7a2887fb587f4a757217ce38ff3234f47975801107394275`). None gave the value written for
a marked item. The maintainer decided each difference the same day, and the files were changed to
follow the sources where noted:
- `bufinfo_t`: illumos has the same ten members and types, with `b_lblkno` before `b_blkno`; FreeBSD
  has `b_blkno` first, as `io.d` had, but adds `b_cmd`, makes `b_bcount` a `long` and has no `b_iodone`
  or `b_edev`. The two sources disagree with each other. Decided: illumos's order, once measured on
  Minkar's reference build (`offsetof` in D: `b_lblkno` comes first there too); `io.d` now has
  `b_lblkno` before `b_blkno`, and its mark is removed.
- The binding of the `O_*` flags that illumos and FreeBSD also define (`O_ACCMODE`, `O_RDONLY`,
  `O_WRONLY`, `O_RDWR`, `O_APPEND`, `O_CREAT`, `O_EXCL`, `O_NOCTTY`, `O_NONBLOCK`, `O_SYNC`,
  `O_TRUNC`) is "1.1" in both, and that of `fds` "1.1" in illumos; `io.d` binds them to "1.0". The
  other `O_*` flags and `DTYPE_*` are in neither. Measured on Minkar's reference build: `O_RDONLY`
  compiles under `-xversion=1.0`, so it is bound to "1.0" there; `fds` could not be measured (that
  build does not declare it). Decided: the reference's behaviour stays: every flag and `fds` stay
  "1.0"; `O_RDONLY` is cited as measured, illumos and FreeBSD are recorded as differing, and the
  rest stay marked.
- `psinfo_t` and `lwpsinfo_t`: the members `darwin.d` shares with illumos's `procfs.h` are in
  illumos's relative order, but there `pr_fname`, `pr_psargs` and `pr_clname` are character arrays,
  `pr_argv` and `pr_envp` are `uintptr_t` and `pr_lwpid` is an `id_t`; FreeBSD has `pr_psargs` as a
  `string`, as here, no `pr_flag` in `psinfo_t`, and another order in `lwpsinfo_t`. Decided: illumos's
  relative order and types are cited, `pr_argv` and `pr_envp` are now `uintptr_t` (the same size on
  x86-64), and the strings and `pr_lwpid` stay as they are and marked (a 16-byte array would cut
  Darwin's 17-byte `p_comm`, and a 32-bit `id_t` its 64-bit thread ids). `pr_sname`'s letters are
  illumos's, but for 'I'.
- The Darwin-specific marks (`UT_VFORK`, `THREAD_TAG_*`, what `cwd`, `root`, the `dev_*` names and
  the `fi_*` names give) are in neither source, which translate from their own kernels' structures.
- Not marked, and found to differ: `PR_IDLE` is `0x00000400` with binding "1.4" in illumos
  (`procfs.h`, `procfs.d.in`), `0x10000000` with "1.0" in `darwin.d`; the other 21 `PR_*` values
  and their bindings match, and are now cited. Decided: `PR_IDLE` is kept and marked; the tree's
  `BSD/usr.sbin/dtrace/dist/scripts/procfs.d`, which is not installed and whose header names no
  license (so it is no source), has the value written. Both sources give their translators a binding version (`"1.0"`, and
  `"1.1"` for illumos's `fileinfo_t` of a `struct file`); `darwin.d` and `io.d` give none.

**si_compare's deliberate differences (decided 12 Dec 2026).** libsystem_info's destination
ordering follows RFC 6724's rule 3 and RFC 4429's rule 3 bis as written: a destination whose
source is deprecated, or optimistic, goes after one whose source is not, where the reference
build puts it first. Equal destinations compare equal and the comparison is symmetric, where the
reference build's per-process cache makes a destination it holds win over one it has to ask
about (a destination compared with itself, or one first given with a malformed `sa_len`, changes
later results within that second). Past the second, the reference build's process gives other
results after one call with a malformed `sa_len`. Measured 13 Dec 2026, one process per
malformed call, then seven pairs 1.2 s later. What the measurement shows of each pair is that,
before any malformed call, its result with statistics true differs from its result with
statistics false. Which rule of the reference build decides each pair was not measured, as for
the cycles below. The pairs were chosen with Minkar's rules that apply only with statistics true
in mind, and are named here after the rule that decides them in Minkar's code: four rules for
seven pairs, the directly-attached rule four (10.0.2.2 and 10.0.3.2 against 8.8.8.8, 10.0.2.2
against 9.9.9.9, fec0::2 against fec0::99), the loopback rule one (192.0.2.5 through lo0 against 10.0.2.2), the routeable check
one (2001:db8::1 against 2001:db8::2 through an interface that does not exist) and the
connection history one (127.0.0.9 with 15 refused connections against 10.0.2.2). Minkar's code
gives each pair, with statistics true and false, the results the reference build gives before any
malformed call (each pair in a new process) and after the malformed calls measured to change
nothing (below); after a malformed call that changes the reference build's results, as described
below, Minkar's stay those of before the call (measured with the same calls on Minkar's build).
The malformed calls that change them: 10.0.2.2 with `sa_len` 0,
1, 5 to 8, 10, 12, 14 and 15, and fec0::2 with 0, 1, 16, 20, 24, 26 and 27, each as the first
argument with statistics true; and, with `sa_len` 8 (or 0 for both), the call with statistics
false, as the second argument, against an IPv6 destination, with both malformed (fe80::1 and
10.0.2.2) and with another address (192.0.2.77, in no pair). After any of them, with statistics
true six of the seven pairs change (the four directly attached ones from 1 to 0, the loopback one
from 1 to -1, the history one from -1 to 1) and the routeable one stays 1; with statistics false
one changes (the routeable one, from -1 to 1) and the other six stay as they were. Both then give
the same result for each pair. So the change is not limited to the directly-attached pairs, nor
to the results with statistics true, nor to the address given malformed (192.0.2.77 is in no
pair). How long: the first directly-attached pair
measured with statistics true still changed at 1.2, 5.2, 20.2, 60.2 and 120.2 s after
10.0.2.2 with `sa_len` 8; after fec0::2 with `sa_len` 0, the loopback pair still changed at
93.9 s and that directly-attached pair at 95 s; every other case was measured at 1.2 s only.
Measured to change nothing: 10.0.2.2 with `sa_len` 2, 3 and 4 and fec0::2 with 2 and 8 (which
reach no byte of the address), `sa_len` 29, and `si_destination_compare_no_dependencies`. Other
lengths, addresses, pairs and times were not measured. In Minkar a call never depends on an
earlier one. getaddrinfo reads the network data once per sort and gives the order pairwise
comparisons give. Checked in `si-compare`'s class 16 with destinations that every pair orders
strictly: getaddrinfo against qsort(3) with `si_destination_compare` on lists of three and of
seven, each in six input orders; lists of eight (the seven and `fe80::2%en0`, which a DNS name
cannot give) with qsort(3) only, in six input orders; no list of four to six, nor of more than
eight. Where the history makes the comparison intransitive (class 17, three destinations in
their six input orders, with getaddrinfo and with qsort(3)), both give the reference build's
input-dependent orders. Each of these differences has its test in
`si-compare` (the malformed call's both within the second and past it), which fails on the
reference build for these cases only. Minkar keeps the kernel's answers for one second per
process, as the reference build does (measured: from when they were asked for, not renewed by
use, not dropped by a route change; decided 12 Dec 2026 so that repeated resolutions are not
slower than on the reference build), but only to avoid asking again: the comparison never
depends on where an answer came from. With statistics true the comparison also has strict
cycles (A before B, B before C, C before A), the same on both: measured on 13 Dec 2026 with
every pair of six IPv4 destinations within one network state, three cycles, each through
10.0.3.2 with successes and no usable route, and qsort(3) of one of those trios gives the same
three input-dependent orders on both. In Minkar the history rule, rule 1 and the loopback and
directly-attached rules make them; which rule decides each pair on the reference build was not
measured. `si-compare` checks the three cycles, the pairs they are made of and those sorts, with
another address on lo0 (127.0.0.19), and passes on both builds. The same pairs also have cycles
with ties, three destinations whose results no order with ties gives (10.0.2.2 ties with 10.0.2.8
and 10.0.2.8 with 10.0.2.9, but 10.0.2.2 goes before 10.0.2.9): three with statistics true, the
same on both, none with statistics false; `si_compare.c` lists them. Since 14 Dec 2026 `si-compare`
measures every pair of the six destinations within one network state and checks these cycles too, as
cycles, and passes on both builds.

**The code-signing configuration (decided 10 Dec 2026).** On a RELEASE x86-64 kernel without
a code signing monitor none of the three flags is ever set, so 0 behaves as the reference
build does. The limit: on a DEVELOPMENT or DEBUG kernel the modes that depend on them
(skipping the integrity check, `amfi_get_out_of_my_way`) are not turned on either, because
the bits are 0. If a program ever needs the position of the bits, the allowed sources are
public documentation or cited third-party open source code; never a measurement on the
vendor's system. If there is neither, the maintainer decides.

**Nested groups (decided 10 Dec 2026).** `mbr_check_membership(3)` counts a group's nested
groups, as its manual page in the tree documents. That a user's list of groups
(`getgrouplist(3)`, `initgroups(3)`, `id`) counts them too has no source: it is Minkar's own
decision, so that every answer about membership comes from one list and they never disagree
(libsystem_info's `file_module.c`). It had first been taken from a measurement on the vendor's
system (6 Dec 2026), which the rule above no longer allows.

**The path monitor's values (18 Dec 2026, group cr/network).** The values of `nw_path_status_t`
and `nw_interface_type_t` in Network.framework's public header, which the designated apps that call
the path monitor from C (KeePassXC, VSCodium) carry compiled, were taken from dotnet/macios at commit
`ad895c1b1871edbed00ad97eb75f3036d1d3d9e4`, `src/Network/NWEnums.cs`
(https://github.com/dotnet/macios/blob/ad895c1b1871edbed00ad97eb75f3036d1d3d9e4/src/Network/NWEnums.cs;
SHA-256 `52a7c319ab4d12948ba554101a4c1585ba6d7c47918b88cda853486d3c936076`), the numbers and their
meaning only (no code, comments or structures): `NWPathStatus` (line 251) invalid 0, satisfied 1,
unsatisfied 2, satisfiable 3; `NWInterfaceType` (line 193) other 0, Wi-Fi 1, cellular 2, wired 3,
loopback 4. The names of the types and of each case come from the public documentation of the
Network framework. The file has a copyright line (2019 Microsoft) and no license declaration of
its own, so it is under the MIT license the repository is published with (`LICENSE`, SHA-256
`2ad5be3c5907b028a63e6ac9983dc88349c9a7dcabc6f531389a555b5c8628e6`), as NetBSD's files of group
unsourced-5 are under NetBSD's (above); the maintainer decided to use it. `interface.h` and
`path.h` cite it next to the values. No other value of Network's public header is interface.

**Three accessibility strings (20 Dec 2026, group cr/unsourced-8).** Three of AppKit's strings
that held their own names were taken from third-party open source that uses them (the inputs'
files, each under its own license header): `NSAccessibilityLanguageAttribute` is `AXLanguage`,
which Chromium at commit `cddef8e1d35970e6cbbd6576575d44a892cf8c81`,
`ui/accessibility/platform/ax_private_attributes_mac.h` (BSD-3-Clause), line 31, defines as that
constant, in its words to override the SDK's definition; `NSAccessibilityTabButtonSubrole` is
`AXTabButton`, which Firefox 160.0, `accessible/base/RoleMap.inc` (MPL-2.0), line 363, gives a page
tab as its subrole and says "can be upgraded to NSAccessibilityTabButtonSubrole" (Chromium's
`ax_platform_node_cocoa.mm`, line 147, and LibreOffice 26.8.3's `vcl/osx/a11yrolehelper.mm`,
line 225, give that constant to the same role); `NSAccessibilityRequiredAttribute` is
`AXRequired`: Chromium's `ax_platform_node_cocoa.mm` lists the constant among a node's attributes
(line 1829), answers an attribute with the method its string names (`NSSelectorFromString`,
line 1993) and answers "required" with `-AXRequired` (line 2364); Firefox's
`accessible/mac/MOXAccessibleProtocol.h`, which names each getter's attribute by its string, gives
`AXRequired` (line 149) and `AXLanguage` (line 363). The other 17 AppKit marks and the 19 of
libSystem (`err_iokit.sub`, `err_libkern.sub`, `sys/acl.h`, `si_compare.c`, membership,
`ntsid.h`, `sandbox.c`) stay open: the same inputs (Firefox 160.0's `widget/cocoa`,
`accessible/mac` and `accessible/base`; Chromium's `ui/base/cocoa`, `ui/accessibility/platform`,
`base/mac`, `components/remote_cocoa`, `content/app_shim_remote_cocoa` and `ui/gfx/mac`;
LibreOffice 26.8.3's `vcl/osx`; wxWidgets 3.2.8's `src/osx` and `include/wx/osx`) and the tree
were searched for each name and for its string, and none gives a value, an order or a text.

**The Text Encoding Converter's codes (20 Dec 2026, group cr/unsourced-9).** CoreServices'
converter answered every failure with `paramErr`, as its own status codes had no source. A file
of the tree under a free license by its own header gives them: CarbonHeaders' published
`MacErrors.h` (APSL 2.0; "Version: CarbonCore-769~1"; `Developer/Minkar.sdk/_PROVENANCE`),
`Developer/Minkar.sdk/usr/include/MacErrors.h` (SHA-256
`43a31868f8b86a3b1167e406bfcd787a4c10acb8c32bdf8c5890d6f7c91c4f4a`), lines 2061, 2067, 2068 and
2080, the numbers and their meaning by the comments there: `kTextMalformedInputErr` (-8739),
`kTECNoConversionPathErr` (-8749, by its name; it has no comment), `kTECBufferBelowMinimumSizeErr`
(-8750, an output too small for the first input element) and `kTECOutputBufferFullStatus`
(-8785, no room for the next element, a partial conversion). CoreServices' own `MacErrors.h` now
defines them, citing that file, and `TECCreateConverter` and `TECConvertText` return them where
they returned `paramErr`, or `noErr` for a partial conversion. A character with no form in the
output has no code with a stated meaning there (`kTECUnmappableElementErr` has no comment), so it
stays as it was: `paramErr` when it is the first, and otherwise the conversion ends before it
with `noErr`.

The group's other 18 marks stay open: `CFURLResources.c`, `NSAttributedString.m` (Foundation),
`checkpw.h`, `AXUIElement.c`, `CGColorSpace.m` (two), `CGContext.m`, `CGWindowList.m` (two),
`WKWebView.m`, `CABase.m`, `CAEmitterLayer.m`, `CAGradientLayer.m`, `CAKeyframeAnimation.m`,
`CALayer.m`, `CATransition.m` and `UTCoreTypes.h` and `.m`. The same inputs (Firefox 160.0's
`widget/cocoa`, `netwerk/system/mac`, `uriloader/exthandler/mac`, `dom/media/platforms/apple` and
the Mac files of `gfx/2d`, `gfx/thebes`, `gfx/layers`, `xpcom/base`, `toolkit/xre` and
`security/manager/ssl`; Chromium's `base/mac`, `base/apple`, `ui/gfx/mac`,
`ui/accelerated_widget_mac`, `ui/display/mac`, `media/base/mac`, `media/gpu/mac`, `sandbox/mac`,
`ui/base/cocoa`, `components/remote_cocoa` and the Mac files of `skia/ext`, `net/cert` and
`crypto`; LibreOffice 26.8.3's `vcl/osx`, `vcl/quartz`, `vcl/inc/osx` and `vcl/inc/quartz`) and
the tree were searched for each name and for its string, and none gives a value, a signature or a
text. The nearest are other names: Firefox's and Chromium's `_CGSDefaultConnection(void)`
(`widget/cocoa/nsCocoaWindow.mm`, line 139;
`ui/base/cocoa/constrained_window/constrained_window_animation.mm`, line 58), not
`CGSDefaultConnectionForThread`; Security's authd and securityd (APSL 2.0) compare with
`CHECKPW_SUCCESS` by its name only; the tree's `Finder.h` gives the Finder's file types of
Internet locations, not their uniform type identifiers. On 22 Dec 2026 its marks left without a source went to waiting; they are not searched again.

**A feature dictionary's key (21 Dec 2026, group cr/unsourced-10).** CoreText's
`kCTFontFeatureTypeSelectorsKey` held its own name. Firefox 160.0, `gfx/thebes/CoreTextFontList.cpp`
(MPL-2.0), walks the array `CTFontCopyFeatures` gives and reads each feature dictionary with three
literal keys: `CTFeatureTypeIdentifier` (line 686), `CTFeatureTypeSelectors` (line 701), the
array of the feature's selectors, and, in each selector's dictionary, `CTFeatureSelectorIdentifier`
(line 713). The first and the last are the values the tree already had for
`kCTFontFeatureTypeIdentifierKey` and `kCTFontFeatureSelectorIdentifierKey` (Cocotron's
`NSFontDescriptor.m`, MIT, lines 28 and 29); the documentation names the key of a feature
dictionary's array of selectors `kCTFontFeatureTypeSelectorsKey`. It is now
`CTFeatureTypeSelectors`, citing that file. Nothing in the tree builds a dictionary with it
(`CTFontCopyFeatures` gives only each feature's OpenType tag), so no behaviour of the tree changes.

The group's other 26 marks stay open: `HITheme.h` (two), `CTFontCollection.h`,
`CTFontDescriptor.m` (`kCTFontFeatureTypeNameKey` and `kCTFontFeatureSelectorNameKey`,
`kCTFontEnabledAttribute`, `kCTFontCascadeListAttribute`), `CTTypesetter.m`, `CoreText.h`,
`MTLCommandDescriptors.m`, `MTLMoreDescriptors.m`, `AVCapture.m`, `AVSampleBufferAudioRenderer.m`,
`UserNotifications.m`, `CVConstants.c` and `CVPixelBuffer.h`, `VTPixelTransfer.c`, `VTSession.c`
(two) and `VTSession.h`, `MPNowPlayingInfoCenter.m` (two), `ABCAPI.m`, `CIDetector.m`,
`MTKTextureLoader.m` (two), `ASWebAuthenticationSession.m` and `Vision.m`. The same inputs as
group cr/unsourced-9 (above) and the tree were searched for each name, for the parts of its
string, and for every literal key of these frameworks, and none gives a value, an alignment or a
text. Chromium uses eight of the names by symbol only (`AVCaptureDeviceTypeContinuityCamera` in
`media/base/mac/video_capture_device_avfoundation_helpers.mm`, line 27;
`kCVImageBufferAmbientViewingEnvironmentKey` in `ui/accelerated_widget_mac/ca_renderer_layer_tree.mm`,
line 340; `kVTCompressionPropertyKey_EncoderID`, `_MaxKeyFrameIntervalDuration`,
`_ReferenceBufferCount`, `kVTEncodeFrameOptionKey_BaseFrameQP`,
`kVTPixelTransferPropertyKey_ScalingMode` and `kVTScalingMode_CropSourceToCleanAperture` in
`media/gpu/mac/vt_video_encode_accelerator_mac.mm`, lines 437 to 2044). Firefox's and
LibreOffice's HITheme code uses neither `HIThemeTextInfo` nor the focus rings. The other two
feature keys were not taken by analogy with the three Firefox reads.

**Fourteen frameworks and libraries (21 Dec 2026, group cr/unsourced-11).** None of the group's 17
marks found a source, and all stay open: `libsandbox.c` (`sandbox_apply_container`),
`CNContactFetchRequest.m`, `CNContactFormatter.m` and `CNContactStore.m` (Contacts),
`GCController.m` (two: the strings, and `GCHapticDurationInfinite`), `ColorSyncProfile.c`,
`CBManager.m`, `NSPersistentStoreCoordinator.m` (CoreData), `CHHapticPattern.m`, `MLFeatureValue.m`,
`CMIOHardware.h`, `DCAppAttestService.m`, `ForceFeedbackConstants.h`, `MediaAccessibility.c`,
`StoreKit.m` and `os.swift` (`OSAllocatedUnfairLock`). The same inputs as group cr/unsourced-9
(above) and the tree were searched for each name, for each framework's name and for string
literals with each framework's prefix, and none gives a value, a signature, a layout or a text.
Chromium's `sandbox/mac/seatbelt.cc` (lines 59 and 199) declares and calls `sandbox_apply`, not
`sandbox_apply_container`. The tree's mDNSResponder (`mDNSMacOSX/coreBLE.m`, lines 277, 284 and
365) uses `CBCentralManagerScanOptionAllowDuplicatesKey` and
`CBAdvertisementDataManufacturerDataKey` by symbol only; its literal `kCBAdvOptionUseFGInterval`
(line 221) is another key and was not taken by analogy. libplatform's `os/lock.h` (Apache-2.0,
line 82) says only that an `OSAllocatedUnfairLock` wraps the lock's memory at a stable address,
which the tree's layout already does, not how the structure holds it. On 22 Dec 2026 its marks left without a source went to waiting; they are not searched again.

**A profile signer's name (21 Dec 2026, group cr/unsourced-12).** profilecheckd requires the
certificate that signs a provisioning profile to have exactly the subject CN "Mac OS X Provisioning
Profile Signing", O "Apple Inc.", C "US", in that order, the maintainer's rule of 18 Dec 2026, stricter
than the vendor's policy. The vendor's published Security in the tree gives that name to its profile
signer: `Frameworks/Security/OSX/libsecurity_keychain/regressions/si-20-sectrust-provisioning.c`
(APSL 2.0 by its own header; SHA-256
`9fb942068417e2f3af27af7694e17bd4e16b3cd21eccf1c1791a92b13be90fe4`), line 37,
"subject:/CN=Mac OS X Provisioning Profile Signing/O=Apple Inc./C=US", of the certificate `c0`
(line 40), which the test evaluates under `SecPolicyCreateOSXProvisioningProfileSigning` and with
which it verifies its provisioning profile (lines 373 to 401; the profile is in
`si-20-sectrust-provisioning.h`, APSL 2.0). The certificate's own bytes there have the three
attributes in that order, and the profile's signer is that certificate (its issuer and serial
number). It is the value the tree had; `check.c` and `ProvisioningProfiles.md` cite it, its mark is
removed, and no check changed: nothing more is accepted than before.

The group's other 20 marks (17 distinct values) found no source and stay open: `VZConfiguration.h`
(three) and `.m` (two) and `VZVirtualMachine.h` (Virtualization), `sys/acl.h` (two, in each of the
SDK's two copies), `architecture/byte_order.h` (xnu's and the SDK's), `hv_types.h` (two;
Hypervisor), `vmnet.h` and `vmnet.c`, `AccessoryAccess.h`, `CoreDisplay.h`, `PIP.h` and
`ApplePS2Device.h` (`kSC_Pause`). The same inputs as group cr/unsourced-9 (above) and the tree were
searched for each name and for its string, and none gives a value, a type, a signature or a method.
xnu's unit tests (`tests/unit/hypervisor`, APSL 2.0) use `HV_SUCCESS`, `HV_ERROR`, `HV_DENIED`,
`HV_NO_RESOURCES` and the `HV_MEMORY_*` flags by name only, from kernel headers that are not
published; rsync's `RACL_UNDEFINED_ID` (`BSD/usr.bin/rsync/dist/lib/acl.h`, line 45) is rsync's own
constant for its own format; Firefox's `kVK_PC_Pause` (`widget/cocoa/TextInputHandler.mm`, line 1525)
is a virtual key code, not a byte of scan code set 1; and the permset mask calls' manual page in the
tree has a date (`.Dd August 24, 2010`) and no HISTORY, which is not an availability annotation.

**Three values from UTM and SPICE (21 Dec 2026, group cr/unsourced-13).** A second pass over the 119 open
marks, with new inputs, each file under its own permissive license header: UTM 5.0.9 (Apache-2.0),
Skim 1.7.19, Sloth 3.4 and Platypus 5.4.1 (BSD-3-Clause), swift-corelibs-foundation at
`swift-6.4.2-RELEASE` (`Sources/CoreFoundation` and `Sources/Foundation`; Apache-2.0) and WebKit at
commit `32717fabcb9dcad9aa00a54ef1f23e41ee64e849` (BSD; WebCore's `platform/mac`, `platform/cocoa`,
`platform/graphics/cocoa` and `platform/graphics/mac`, WebKit's `UIProcess/mac`, `UIProcess/Cocoa`,
`Shared/mac` and `Shared/Cocoa`, WTF's `wtf/cocoa`, `wtf/mac` and `wtf/darwin`; not PAL's or WTF's
`spi`, which copy the vendor's private declarations). Three marks found a source:
- `CGSSetGlobalHotKeyOperatingMode` (`CGWindowList.m`): UTM's `Services/Swift-Bridging-Header.h`
  (SHA-256 `ac5fe5902bdbc8cfc28391d377c78650d8bf33c7292fcfc8c30e69b4c82c5b3d`), lines 55 to 60,
  declares it by hand as taking a connection and a `CGSGlobalHotKeyOperatingMode` and returning a
  `CGError`, the mode a `uint32_t` enumeration with `kCGSGlobalHotKeyOperatingModeEnable` 0 and
  `kCGSGlobalHotKeyOperatingModeDisable` 1; `Platform/macOS/Display/VMMetalView.swift` (lines 392
  and 405) disables the hot keys when it captures the mouse. The mode was an `int`; it is now that
  type, of the same size and passing. UTM types `CGSConnectionID` as `uint32_t`; the file's
  `int32_t`, which its other CGS functions share and which no mark covers, is kept and the difference
  reported to the maintainer. The function is still a noisy stub.
- `VZErrorDomain` (`VZConfiguration.m`, and the string's part of `VZConfiguration.h`'s mark): UTM's
  `Services/UTMAppleVirtualMachine.swift` (SHA-256
  `21daa8671155b73e32642809989ea266b9abac1859e6086db10681f066b0f33a`) compares an error's domain
  with the literal `"VZErrorDomain"` (lines 834, 838, 869 and 1375), the value the tree had. The
  same file takes code 10007 as `VZErrorInstallationFailed` (lines 866 to 869); it is cited, not
  defined, as nothing in the tree installs a guest, and `VZErrorCode`'s other values stay marked.
- The SPICE agent's port name (`VZConfiguration.m`, `spiceAgentPortName`): the value is the SPICE
  protocol's, not the vendor's or UTM's (the maintainer, 21 Dec 2026): the name of the virtio-serial
  port the guest's agent opens. The SPICE project's public documentation, the Spice User Manual
  (https://www.spice-space.org/spice-user-manual.html, section Agent, Configuration, Using QEMU),
  gives it in QEMU's options for the agent, `-device virtserialport,chardev=vdagent,name=com.redhat.spice.0`
  (checked against the page on 22 Dec 2026; the clean room had quoted it without network, with
  `chardev=spicechannel0`), and UTM's
  `Configuration/UTMQemuConfiguration+Arguments.swift` (SHA-256
  `f3b7c907ace284ce72d947f50014f5d2a725a5ff202136b76bceadad773bc801`), line 1338, names QEMU's
  agent port the same. It held its own name and is now `com.redhat.spice.0`.

`CGSConnectionID` stays `int32_t` (decided by the maintainer on 21 Dec 2026): UTM declares it
`uint32_t`, which is the same at the binary level; `CGWindowList.m` says so, with no mark.

The other 116 marks stay open. Each name, its string and literals with each framework's prefix were
searched in the inputs and the tree. What the inputs have is short of a value:
- Uses by symbol only: WebKit's `NSWindowDidChangeScreenNotification` and
  `NSWindowDidChangeOcclusionStateNotification` (`WebKit/UIProcess/mac/WebViewImpl.mm`, lines 398
  and 399), `NSWritingDirectionAttributeName` (`WebPopupMenuProxyMac.mm`, line 90), `NSImageHintCTM`
  (`WebCore/platform/graphics/mac/WebKitNSImageExtras.mm`, line 44), `kCTFontEnabledAttribute`
  (`FontCacheCoreText.cpp`, line 663), `kCTFontCascadeListAttribute`
  (`SystemFontDatabaseCoreText.cpp`, line 162), `kCGColorSpaceDisplayP3_PQ`
  (`ShareableGainMap.cpp`, line 104), the four pixel transfer keys and
  `kVTScalingMode_CropSourceToCleanAperture` (`WebCore/platform/cocoa/VideoToolboxSoftLink.cpp`,
  lines 71 to 81) and `APP_SANDBOX_READ` and `APP_SANDBOX_READ_WRITE`
  (`WebKit/Shared/Cocoa/SandboxExtensionCocoa.mm`, lines 95 and 97); Skim's `NSURLContentTypeKey`
  (`SkimQuickLookPreview/SKPreviewProvider.m`, line 71), which swift-corelibs-foundation's
  `CFURL.h` (line 780) names only in a deprecation message; UTM's `VMNET_SUCCESS`,
  `VMNET_SHARED_MODE` and `VMNET_HOST_MODE` (`Services/UTMAppleVmnetNetworkManager.swift`, lines 60
  to 89) and `VZDiskImageCachingMode` and `VZDiskImageSynchronizationMode`
  (`Services/UTMAppleDiskImage.swift`, line 251).
- `PIPViewController` (`PIP.h`): WebKit's `WebCore/platform/mac/VideoPresentationInterfaceMac.mm`
  sends it `setDelegate:`, `setUserCanResize:`, `setPlaying:`, `setAspectRatio:`,
  `updatePlaybackStateUsingBlock:`, `presentViewControllerAsPictureInPicture:`,
  `dismissViewController:`, `setReplacementRect:`, `setReplacementWindow:` and `view` (lines 158 to
  430), but declares none: the declarations are in PAL's `spi`, which is not an input. The list of
  methods and their types stay open.
- AccessoryAccess (`AccessoryAccess.h`): UTM's `Services/UTMAppleUSBDevice.swift` and
  `UTMAppleUSBManager.swift` use `registryID`, `deviceDescriptorData`, the manager's `shared`,
  `registerListener(_:matchingCriteria:)` and the listener's `usbAccessoryDidConnect` and
  `usbAccessoryDidDisconnect` by their Swift names, which do not give the Objective-C selectors.
- `WKWebView.m`'s store directory: WebKit's `UIProcess/WebsiteData/Cocoa` is not among the inputs.
