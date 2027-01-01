# Minkar's project structure

Status: **accepted**, 2026-11-21 (the maintainer's answers, section 8). The decision is
the maintainer's (2026-11-20); this document says how each step is done, with the numbers
of the inventory made the same day (step R0, done). R1, the toolchain, is done
(30 Nov 2026; section 3, "How it was done"); R4, Atlas's apps, is done
(1 Jan 2027; section 6); R2 and R3 have not started.

## 1. The decision

**The system's core stays in one repository and is not split:** Kernel, Libraries,
Frameworks, WindowServer, the daemons in CoreServices, Dock, Files, loginwindow and
SystemUIServer. They change together, and the gates boot the whole image: a kernel,
framework or session change is only checked when all of them are built into the same
image.

**What does not change with the core leaves the tree**, in this order and at these times:

| Step | What | When | Why then |
| --- | --- | --- | --- |
| R0 | The inventory and this document. Nothing moves | Now (2026-11-20) | It does not touch the build |
| R1 | The toolchain (`Developer/Default.xctoolchain`) to its own repository; the tree uses it as a prebuilt artifact pinned by SHA-256. In the same step, AArch64 joins LLVM's targets | Right after 19.6.0 ships, before KX1 | It has to be built again for arm64 anyway, and the new kernel starts on the cleaned structure |
| R2 | BSD's third-party sources become pinned downloads plus a directory of patches, through `minkar.extlib.mk` | During 25.x, one component per commit | A mechanical, reversible change, with no risk for the first release |
| R3 | The CI publishes each built layer (toolchain, kernel and kexts, base sysroot), so a change builds only its own layer | During 25.x, after R1 | It needs the toolchain to be an artifact already |
| R4 | Atlas's apps (the eleven of section 6) to their own repository, built against the generated `Minkar.sdk` | During 25.x (2026-12-29 to 2027-01-01) | It needs an SDK that builds them without the tree |

**Before 19.6.0 ships, nothing of R1–R4 is done.** Until R1, arm64 in the CI (ARM0) used
the clang of the swift.org release the build already downloaded, with the header overlay
made from `Kernel/xnu`; since R1 it uses the tree's own clang, whose LLVM has AArch64.

**Rules:**

- One step at a time; each step is a reversible commit, and after each one the gates and
  the batch tests pass.
- No history is rewritten. A new repository gets its history with `git subtree split`;
  in the main repository the directory is removed by an ordinary commit.
- Licenses, copyright lines and `NOTICE` entries travel with the code.
- The maintainer creates the repositories.
- Each R step starts only after the maintainer confirms it.

## 2. What the inventory found (R0)

From the inventory of 2026-11-20 (tracked files only, checked against the upstreams by
blob hash where possible; the report is kept outside the repository):

| Class | Files | Size |
| --- | ---: | ---: |
| Minkar's own | 4,248 (1.7 %) | 60 MB (1.0 %) |
| Third-party, unmodified | 215,871 (88.3 %) | 2,762 MB (45.3 %) |
| Third-party, modified | 1,058 (0.4 %) | 15 MB (0.3 %) |
| Third-party, not verified | 9,370 (3.8 %) | 201 MB (3.3 %) |
| Generated | 13,981 (5.7 %) | 3,058 MB (50.2 %) |
| Total | 244,528 | 6,096 MB |

- **The toolchain is most of the tree:** `Developer/Default.xctoolchain` holds 151,677 files
  (62 %) and 1,716 MB. Its LLVM is swiftlang's `swift-6.4.2-RELEASE` in 147,681 of 147,885
  files; Minkar's changes are 14 files (124 lines), one added file and the build files.
- **Half the bytes are build output committed by mistake:** `BSD/lib/ncurses/obj_s` holds
  10,786 compiler dump files (3.03 GB), from before the fork; the ncurses sources themselves
  are unmodified. They were removed on 2026-11-21 (`723a0f77ba`; the history keeps them).
- **`Developer/Minkar.sdk` holds 2,946 copies** of other tracked files (libc++ and xnu
  headers, manual pages), which the build could produce instead.
- **Coupling:** since the fork, 69 % of commits touch only one of Kernel, Libraries,
  Frameworks, CoreServices, BSD and Developer. CoreServices' commits touch Frameworks too
  55 % of the time; Developer's touch Libraries 40 % of the time; Frameworks' touch
  Developer 2 % of the time. This supports the core as decided: CoreServices and
  Frameworks move together, and the toolchain is the part that changes alone.
- **Times** (existing measurements only): from scratch, on the previous host, the toolchain
  took 52 minutes and everything after it 16 to 19 ([BUILDING.md](BUILDING.md)); in the CI
  the toolchain takes about two hours when its cache misses. A batch run's median is 18
  minutes (86 batches, 17–20 Nov). Gate BC adds 2 to 3 hours under TCG.

## 3. R1 — the toolchain as an artifact

**What moves:** `Developer/Default.xctoolchain` (LLVM and clang, Swift, cctools and ld64,
mig, xar, gmake, unifdef, the CTF tools, rpcgen, plktool, xcbuild, ibtool, iig, codesign).
`tools/toolchain` (its manifest and `manifest.sh`) moves with it.

**Repository:** `minkaros/minkar-toolchain` (decided 2026-11-21).

**How it is published:** the new repository's CI builds the toolchain for the build host
(Ubuntu 24.04, x86-64) and publishes one archive per release, with its SHA-256, tagged
by the toolchain's version (for example `21.1.6-swift6.4.2-1`). Its manifest records the
sources' trees, the tools' versions and the reproducibility check that `manifest.sh check`
does today.

**How the tree uses it:** a pinned manifest in the main repository (url, sha256, version),
fetched by the same mechanism as the other pinned downloads
(`BSD/lib/libdrm/fetch.sh`), unpacked into `../build/Developer/Platforms/Minkar.platform`,
and checked with `manifest.sh check` against the published manifest. `bmake` builds
the stages after `Developer` exactly as now.

**The other way:** `TOOLCHAIN_SOURCE=<a checkout of minkar-toolchain>` builds it from its
sources, as the tree does today, for a change to the toolchain itself or a host the
artifact does not cover.

**plktool and the build tools that belong to the system:** `plktool` (the kernelcache
builder) and `codesign` are tools of the system's build, not of the compiler: they could
stay in the main repository (`tools/` or `Developer/`) and be built with the host's
compiler. They stay (decided 2026-11-21).

**AArch64:** in the same step, `LLVM_TARGETS_TO_BUILD` becomes `X86;AArch64`, with the
default target triple still x86-64. clang, lld and the Swift compiler then target arm64,
and ARM0 moves to the tree's own toolchain.

**How it is undone:** restore the directory with an ordinary commit from the history and
point the build back at it.

**What validates it:** the full build from the artifact, `bmake layers-check`, gates M2
and M3, gate BC, the batch tests with `LOTE_SCOPE=base`, and `manifest.sh check`.

### How it was done

Done on 30 Nov 2026. What changed from the plan above, decided by the maintainer when R1
started (2026-11-30):

- **Where the artifact is built:** on the build host, not by the new repository's CI;
  it is checked with `tools/manifest.sh check` before it is published. The repository's
  CI may later build it again and compare the SHA-256.
- **Two archives per release, not one.** The tree builds more than the toolchain from
  the toolchain's sources: the system's own runtimes (compiler-rt, libc++, libunwind,
  Swift's standard library, the image's LLVM tools) and a few host tools (cctools'
  libmacho and libstuff for kxld and kextsymboltool, lzvndecode, the headers in
  `include/`). So each release publishes the toolchain built (with the part of its host
  build of LLVM that Swift's standard library is built against: its cmake packages,
  headers, static libraries and tblgen, about 400 MB, their paths put back when
  unpacked) and its sources at the tag. `tools/toolchain/MANIFEST.bin` and
  `MANIFEST.src` pin both; every path to the sources goes through `TOOLCHAIN_SRC` and
  `LLVM_HOST_DIR` (the top-level `Makefile`). "Nothing of LLVM or Swift is compiled"
  means the host's compilers: the runtimes for Minkar are built as before.
- **plktool and codesign** are in `Developer/plktool` and `Developer/codesign`.
- **Building the toolchain needs a Minkar checkout:** ld64 compiles xnu's digests, the
  CTF tools build from `BSD/usr.sbin/dtrace`, and mig and ld64 read xnu's headers. Its
  README says so; moving those sources is not part of R1.
- **The repository is public**, like this one, so that anyone can fetch the toolchain.
- **Timing:** the toolchain built from its sources for x86-64 and arm64 took 3 h 14 min
  on the build host (3 h 12 min for x86-64 alone before); fetched, `Developer` takes
  2 min. A build from scratch went from about 5 h to 1 h 47 min (measured
  on a clean clone on 30 Nov 2026). A CI run took 2 h 18 min with the toolchain cached; after R1, fetching it, the first run
  (on `darwin25`, built without booting) took 1 h 49 min, 1 h 41 min of it the build.

## 4. R2 — BSD's third-party sources as pinned downloads

**What moves:** each third-party component under `BSD` (and `GNU`) becomes a manifest
(url, sha256, version) plus a `patches/` directory, built through `minkar.extlib.mk`, one
component per commit. 32 components are already pinned downloads (31 by URL and SHA-256,
WPE WebKit by git commit; its JavaScriptCore, which gate W1 tests, is no longer built
apart).

**Order, easiest first** (from the inventory):

1. The three that `minkar.extlib.mk` already builds from an in-tree copy (`EXTLIB_SOURCE`):
   freetype, libjpeg, libpng. The rule exists; only the source changes. fontconfig and
   libxml2 are no longer built in `BSD`: their dylibs are linked from the static libraries
   CoreText builds, so they move with CoreText's copies.
2. Unmodified components with their own build system (66), for example vim, openssl, bind,
   git, sudo, zsh, nano, libtiff, ksh, tcpdump, rsync, tcsh, htop, liburcu, libuv, dash and
   ncurses (whose committed build output goes with it).
3. Lightly patched ones (122), for example heimdal (3 files), curl (3 files), pixman,
   dtrace, mDNSResponder, bash.
4. Heavily modified or unverified ones (65), for example configd, launchd, the hfs and nfs
   tools, Info-ZIP, SQLite, libedit, libarchive, pfctl.

**What does not fit:** the FreeBSD commands built with bmake's own rules (most of
`BSD/bin`, `sbin` and `usr.bin`) cannot become downloads through `minkar.extlib.mk` as it
is: it builds projects with their own build system. They stay in the tree (decided
2026-11-21).

**Unreferenced:** 21 components no Makefile named (among them `GNU/`'s bash 5.2 and
dmidecode, and `BSD/lib/libutf8`) were removed on 2026-11-21 (`1d3e679f11`).

**How it is undone:** revert the component's commit. **What validates it:** the stage's
build, the component's tests, and the batch tests the files reach.

## 5. R3 — the CI publishes the built layers

**What changes:** the CI publishes, per commit on `main`, the built toolchain (from R1),
the kernel with its kexts, and the base sysroot, each with its SHA-256. A contributor who
changes one layer fetches the others and builds only theirs.

**How it is pinned:** by the commit that built each layer; the build checks that the
fetched layer matches the sources it claims (the tree hash of its directories).

**How it is undone:** the build falls back to building everything, as today.

**What validates it:** a build from the published layers gives the same image as a full
build (compared file by file), and the gates pass on it.

## 6. R4 — Atlas's apps to their own repository

**What moves** (decided 2026-12-29): eleven user apps of `CoreServices`, to
`minkaros/minkar-apps`: System Information first, then Terminal, SystemMonitor, Logs,
Calculator, ImageViewer, DocumentViewer, ArchiveManager, Screenshot and Disks, and
TextEditor last. Their history goes with them, as it is.

**What stays:** the Dock, Files, loginwindow, SystemUIServer, ForceQuit and the daemons.
(ForceQuit was in the list of those that leave until 2026-12-29.) SystemPreferences stays
too: its Mouse and Keyboard panes use the private SkyLight interface, and its panes share
notification keys and defaults names with the Dock and SystemUIServer (decided
2026-11-21).

**What the apps use outside the public SDK** (checked 2026-12-29 by compiling each one
against the SDK alone): Terminal, TextEditor, SystemMonitor and Logs include Files' color
header, which is not in the SDK, and ask AppKit for the active theme by a private
function; those four and Calculator set the title bar's height by a private method;
TextEditor draws its own tabs with private methods; ArchiveManager declares liblzma by
hand. Each goes before its app leaves, by the decisions of 2026-12-29 in
[Decisions.md](Decisions.md). None is left since Text Editor's tabs are AppKit's; what the apps
share (the bar's height, the icons with their license) is in `minkar-apps`' `AppsCommon`;
this tree's copy left with the last app, on 2026-12-31.

**How it is built:** `Apps/MANIFEST` pins a commit of the apps' repository, and the `Apps`
stage builds it in a directory of its own, against the SDK made from the generated
`Minkar.sdk` (`package.py --directory`) and with the toolchain, in a mount namespace where
this tree and the build's directory cannot be seen. `APPS_SOURCE` builds a checkout
instead. When R3 exists, a built artifact pinned by SHA-256 takes that place.

**For whoever clones this tree** nothing changes: the usual build fetches the pinned commit
and builds the apps with the rest. Changing an app takes a checkout of its repository
([CONTRIBUTING.md](CONTRIBUTING.md#changing-one-of-atlass-apps)).

**How each version is pinned:**

| What | Where | When it changes |
| --- | --- | --- |
| The apps the image takes | `Apps/MANIFEST` here: a commit of `minkar-apps` | In the batch that brings a change of an app, after that commit is in `minkar-apps` |
| The SDK's version | `SDK_VERSION` in `Apps/Makefile` here | When what the SDK holds changes for an app |
| The least SDK an app needs | The app's `MANIFEST` in `minkar-apps`; the build stops below it | In the commit that starts to use the new interface |
| The SDK and the toolchain to build the apps alone | `sdk.manifest` and `toolchain.manifest` in `minkar-apps`, by SHA-256 | With a new archive of either |

**The SDK's archive:** `tools/sdk/package.py VERSION SDKROOT TOOLCHAIN OUT` writes
`minkar-sdk-VERSION.tar.xz` and its `SHA256SUMS` from a build's `Minkar.sdk`. It holds the
public interface only (headers, module maps, text stubs instead of libraries), the build
rules of applications (`mk/`), the ad hoc signer, a `MANIFEST` with each file's SHA-256 and
`BUILDINFO`. `tools/check/sdk-check.py --archive` reads it before it is archived: no private
header, no compiled code, no key, no path of the build host, and every framework's main
header compiles against it alone. Without `--archive` the same check reads a build's SDK.
For Swift it holds the textual interfaces of the system's modules, which the published
toolchain does not have, and `BUILDINFO` says the exact version of Swift they need;
`tools/check/sdk-swift.sh` builds two minimal applications with them.
The CI runs these checks on every push to `devel`, on the SDK that its build leaves in
`Apps/sdk`, without making the archive.
An application's Makefile is the same in and out of the tree; outside,
`bmake -m <minkar-sdk>/mk TOOLCHAIN=<Default.xctoolchain>` builds it. The archive depends
only on the commit and the pinned toolchain (and on xz's version, which does not change
the content).

**What has moved:** System Information, the pilot; Image Viewer, Document Viewer, Screenshot
and Disks; Calculator and Archive Manager; Logs and System Monitor;
Terminal (30 Dec 2026); Text Editor, once its tabs were AppKit's (31 Dec 2026). None is left here.

**How it is undone:** each app has a commit of its own in each repository. Revert the one that
brought it to `minkar-apps`, pin that in `Apps/MANIFEST`, and revert here the one that removed
its directory; the other apps are not touched.
The apps share `AppsCommon`: the first one to come back needs the commit that removed it here
reverted too.

**What validates it:** the apps' own tests in the image, gate M5's desktop, and the
batch tests.

## 7. What this does not achieve

- **The history does not shrink.** Moving a directory out leaves every past version of it
  in the main repository's history, including the 3 GB of build output under ncurses;
  only a rewrite would remove them, and history is not rewritten.
- It does not split the core: the gates still boot one image built from one repository.

## 8. Decided on 2026-11-21

The maintainer answered the open questions of the proposed version:

1. The toolchain's repository is `minkaros/minkar-toolchain`, and its artifact is
   published as that repository's GitHub Releases.
2. The artifact covers only Ubuntu 24.04 on x86-64 for now.
3. `plktool`, `codesign` and the other tools of the system's build stay in the main
   repository, built with the host's compiler.
4. The FreeBSD commands built with bmake stay in the tree; R2 converts only the
   projects with their own build system.
5. The build output under `BSD/lib/ncurses/obj_s` was removed at once (`723a0f77ba`).
6. SystemPreferences stays in the core; R4 takes the other apps (but ForceQuit, which
   stays too: 2026-12-29).
7. `Developer/Minkar.sdk`'s copies are generated by the build from R1 on.
8. The 21 components no Makefile built were checked one by one and removed
   (`1d3e679f11`).
