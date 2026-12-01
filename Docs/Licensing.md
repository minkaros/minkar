# Licensing: replacing the APSL 1.x

Minkar's own code is BSD-2-Clause; third-party code keeps its license, listed in
[NOTICE](../NOTICE). Some of the code Minkar comes from is still under versions 1.0, 1.1
and 1.2 of the Apple Public Source License. The FSF does not consider those versions free
licenses (it does consider version 2.0 free, though incompatible with the GPL), so Minkar
is replacing every file under them. This page is the plan and its state.

## Where it stands

On 1 Dec 2026, `devel` has 110 files under the APSL 1.x (109 under 1.1 and 1 under 1.2;
none under 1.0 any more), down from 855 that morning. [tools/check/apsl1x-allowed.txt](../tools/check/apsl1x-allowed.txt) lists
each of them, and NOTICE sums them up by component. The list may only shrink:
`tools/check/apsl1x.py`, which the CI runs, fails when a file under the APSL 1.x is not on
it, and when the list names a file that no longer is (`apsl1x.py --update` takes it off).

Most of what is left is built (about 60,000 lines).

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

## Milestones

| | What | Size |
|---|---|---|
| L0 | NOTICE lists everything under the APSL 1.x; the CI refuses new files | done 1 Dec 2026 |
| L1 | Remove what is not used; carry dtrace's replacement from the darwin25 branch | done 1 Dec 2026 |
| L2 | Per component: is there a free release, or a BSD equivalent? A report; the maintainer decides | a week |
| L3 | The kernel: xnu's files under the APSL 1.x (kdebug, stackshot, code signing, trust cache, SETUP...), with the move to Darwin 25 | 2–4 weeks |
| L4 | The kexts from Darwin 19 (AppleAPIC, AppleI386PCI, ApplePS2Controller, AppleIntelPIIXATA, IOATAFamily, IOPCIFamily, IOGraphics...), after checking which the target hardware still needs | 4–8 weeks |
| L5 | The userland: libsystem_info, libsystem_c, dyld, IOKit's headers, what Security still builds, with the userland's move to Darwin 25 | 2–4 weeks |
| L6 | No file under the APSL 1.x anywhere: the list is empty and NOTICE has no such section | days |

Already done: dtrace's files under the APSL 1.1 are Minkar's own, and minkar-toolchain's CTF
tools have none. hfs.util is rewritten in a clean room (BSD-2-Clause), and fstyp_hfs,
which nothing used, is gone.
