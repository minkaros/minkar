/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * What dyld-1378's sources expect every file to see: the attributes they
 * spell with macros and the switches their #if lines test. Minkar builds
 * one configuration of it, dyld and libdyld for x86-64 (arm64: compile
 * only), without a dyld shared cache, a simulator or ExclaveKit; the
 * values below are that configuration's, each with the reason for it
 * (the callers, the build, or the reference system measured from
 * outside).
 *
 * Included by C, C++ and assembly (lsl/ProtectedStack.s): preprocessor
 * definitions only.
 *
 * A switch that dyld's headers shared by dyld and libdyld test
 * (DyldRuntimeState.h, DyldAPIs.h, DyldProcessConfig.h, Loader.h) has the
 * same value in both: libdyld calls dyld through those classes.
 */

#ifndef DYLD_Defines_h
#define DYLD_Defines_h

#include <TargetConditionals.h>
#ifndef __ASSEMBLER__
#include <assert.h>
#endif

/*
 * Attributes.
 */

// Not exported from the image. Spelled exactly as mach_o/MachODefines.h
// and common/ProcessAtlas.h define it too, so the definitions agree.
#ifndef VIS_HIDDEN
#define VIS_HIDDEN __attribute__((visibility("hidden")))
#endif

// MemoryManager's with*Memory() wrappers (lsl/Allocator.h): inlined into
// the caller, whose frame the protected-memory switch must cover.
#define ALWAYS_INLINE			__attribute__((always_inline))

// Allocator::makeUnique()/makeShared() (lsl/Allocator.h): thin forwarding
// helpers a debugger need not step into.
#define NO_DEBUG			__attribute__((nodebug))

// lsl's containers (BTree.h, OrderedSet.h, OrderedMap.h): passed in
// registers although they have destructors.
#define TRIVIAL_ABI			__attribute__((trivial_abi))

// Data dyld keeps in its __TPRO_CONST segment, which
// MemoryManager::writeProtect() (lsl/Allocator.cpp) makes read-only
// between writes, and which the Makefile orders as __data, __auth_got,
// __allocator. The default allocator's first pool (__allocator) is
// zero-filled, so it takes no room in the file.
#define TPRO_SEGMENT(_align) \
	__attribute__((section("__TPRO_CONST,__data"), aligned(_align)))
#define TPRO_SECTION(_section, _align) \
	__attribute__((section("__TPRO_CONST," #_section ",zerofill"), aligned(_align)))

// Size of the default allocator's first pool (sPoolBytes) and the least
// size of each pool it adds (lsl/Allocator.cpp).
#define ALLOCATOR_DEFAULT_POOL_SIZE	(64 * 1024)

// A precondition (common/ProcessAtlas.{h,cpp}): checked like assert().
#define contract(_cond)			assert(_cond)

// Hooks around the copies of another task's memory (SafeVMPrimitives.cpp,
// libdyld/dyld_process_info.cpp: "with hooks for audit builds"). This is
// not an audit build: they do nothing.
#define remote_memory_audit_start()	do { } while (0)
#define remote_memory_audit_end()	do { } while (0)

// lsl/BTree.h's expensive self-checks, tested with #if and if constexpr:
// off.
#define BTREE_VALIDATION		0

/*
 * Features of dyld's runtime (DYLD_FEATURE_*). dyld.xcconfig takes them
 * from an optional dyld_features.xcconfig, which is not published: these
 * are the defaults.
 */

// dyld's own allocator, whose first pool is in dyld's data: dyld has no
// malloc (its static libsyscall's returns NULL). libdyld uses the
// process's malloc (lsl/Allocator.cpp: "Libdyld does not use the internal
// allocator").
#if BUILDING_DYLD
#define DYLD_FEATURE_USE_INTERNAL_ALLOCATOR	1
#else
#define DYLD_FEATURE_USE_INTERNAL_ALLOCATOR	0
#endif

// Hardware-protected read-only memory (TPRO): pointer authentication and
// the os_thread_self_restrict_tpro_*() calls, arm64e only. Neither x86-64
// nor arm64 has it.
#define DYLD_FEATURE_USE_HW_TPRO		0

// Without TPRO, dyld's __TPRO_CONST and its allocator's pools are kept
// read-only with vm_protect() outside withWritableMemory() blocks.
// Measured: the reference system's dyld has __TPRO_CONST read-only
// (maximum protection read-write) while a program runs.
#if BUILDING_DYLD
#define DYLD_FEATURE_MPROTECT_ALLOCATOR		1
#else
#define DYLD_FEATURE_MPROTECT_ALLOCATOR		0
#endif

// Pages from a static arena instead of vm_allocate(), for environments
// without a VM system (common/Array.h, lsl/Allocator.cpp). Not needed:
// Mach's vm_allocate() is there.
#define DYLD_FEATURE_EMBEDDED_PAGE_ALLOCATOR	0

// The debugger interface: lldb_image_notifier(), which
// dyld_all_image_infos (ExternallyViewableState.cpp) points at and the
// Makefile exports, and the image lists in dyld_all_image_infos.
#define DYLD_FEATURE_BREAKPOINT_NOTIFICATIONS	1
#define DYLD_FEATURE_LEGACY_IMAGE_INFO		1

// The process atlas (a property list of the process's images) and the
// compact image info published through dyld_all_image_infos
// (ExternallyViewableState.cpp), read by libdyld's introspection. The
// atlas is needed off the simulator and ExclaveKit:
// ExternallyViewableState.h declares recordMetrics(PropertyList::
// Dictionary&) there, and includes PropertyList.h only with it.
// Compact info: measured, the reference system's dyld_all_image_infos
// has compact_dyld_image_info_addr set.
#define DYLD_FEATURE_ATLAS_GENERATION		1
#define DYLD_FEATURE_COMPACT_INFO_GENERATION	1

// Notifications sent to the Mach ports monitors register. libdyld exports
// both clients: dyld_process_register_for_image_notifications() waits for
// DYLD_REMOTE_EVENT_ATLAS_CHANGED (ProcessAtlas.cpp), and
// _dyld_process_info_notify() for the image list's LOAD/UNLOAD messages
// (dyld_process_info_notify.cpp), which only the legacy mode sends. Each
// client ignores the other's messages, so dyld sends both.
#define DYLD_FEATURE_MACH_PORT_NOTIFICATIONS		1
#define DYLD_FEATURE_LEGACY_MACH_PORT_NOTIFICATIONS	1

// A host dyld's help for a simulator program's dyld (dyld_sim):
// dyldMain.cpp's prepareSim(), built for TARGET_OS_OSX, calls
// ExternallyViewableState::addDyldSimInfo(), which exists only with it.
// The notifications dyld_sim itself sends are dyld_sim's (Minkar builds
// no dyld_sim).
#define DYLD_FEATURE_SIMULATOR_NOTIFICATION_HOST_SUPPORT	TARGET_OS_OSX
#define DYLD_FEATURE_SIMULATOR_NOTIFICATIONS		TARGET_OS_SIMULATOR

// Accounting of the shared cache's patched __DATA_CONST pages
// (DyldRuntimeState): Minkar has no dyld shared cache.
#define DYLD_FEATURE_MEMORY_ACCOUNTING		0

/*
 * What this dyld supports (SUPPORT_*: base.xcconfig builds with
 * -Wundef-prefix=SUPPORT_, so each one is defined).
 */

// Images are examined as dyld mapped them (VM layout), not as files: what
// dyld and libdyld do; the shared cache builder's tools are the others.
#if BUILDING_DYLD || BUILDING_LIBDYLD
#define SUPPORT_VM_LAYOUT			1
#else
#define SUPPORT_VM_LAYOUT			0
#endif

// dyld4's PrebuiltLoaders from a dyld shared cache. Measured: the
// reference logs "PrebuiltLoaders not being used because there is no dyld
// shared cache" (DYLD_PRINT_LOADERS), which only this code path prints.
#define SUPPORT_PREBUILTLOADERS			1

// PrebuiltLoaderSets saved on disk for an app. Measured off: with
// DYLD_JUST_BUILD_CLOSURE=1 the reference still runs main.
#define SUPPORT_ON_DISK_PREBUILTLOADERS		0

// PremappedLoaders: images an ExclaveKit host mapped beforehand.
#define SUPPORT_CREATING_PREMAPPEDLOADERS	0

// dlclose() unmaps an image no one uses any more. Measured: on the
// reference system an image is gone after its last dlclose().
#define SUPPORT_IMAGE_UNLOADING			1

// Translated (Rosetta) x86-64 processes on arm64: not on Minkar's
// hardware.
#define SUPPORT_ROSETTA				0

// libignition (DyldProcessConfig.cpp): not in Minkar.
#define SUPPORT_IGNITION			0

// x86-64 binaries from before compressed LINKEDIT: local and external
// relocations instead of rebase and bind opcodes (MachOAnalyzer.cpp
// includes <mach-o/x86_64/reloc.h> for them), and lazy pointers to private
// externs the static linker left in (MachOLayout.cpp, Loader.cpp).
#if __x86_64__
#define SUPPORT_CLASSIC_RELOCS			1
#define SUPPORT_PRIVATE_EXTERNS_WORKAROUND	1
#else
#define SUPPORT_CLASSIC_RELOCS			0
#define SUPPORT_PRIVATE_EXTERNS_WORKAROUND	0
#endif

// x86-64 main executables without LC_MAIN (an LC_UNIXTHREAD entry point
// and crt1.o's start): dyldStartup.s has gotoAppStart for them on x86-64
// only. (The name's spelling is the callers'.)
#if __x86_64__
#define SUPPPORT_PRE_LC_MAIN			1
#else
#define SUPPPORT_PRE_LC_MAIN			0
#endif

/*
 * Messages for crash reports (CRSetCrashLogMessage, which common/Array.h
 * calls and lsl/Allocator.h declares through <CrashReporterClient.h> with
 * this set): dyld links libCrashReporterClient.a and libdyld
 * -lCrashReporterClient (Makefile).
 */
#define ENABLE_CRASH_REPORTER			1

/*
 * dyld keeps the state debuggers and introspection read
 * (ExternallyViewableState: dyld_all_image_infos and what it points to).
 */
#define HAS_EXTERNAL_STATE			1

#endif /* DYLD_Defines_h */
