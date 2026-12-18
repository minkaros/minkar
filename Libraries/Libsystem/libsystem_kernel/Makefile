# Modifications Copyright (c) 2026 The Minkar contributors
SUBDIR =
SLF = /System/Library/Frameworks
SYSPRIVHDR = System.framework/Versions/B/PrivateHeaders
# Darwin 25's libsyscall, from the kernel's own xnu (stage 3, block 1, step 1):
# its mach_msg() is mach_msg2, which the kernel asks of every task.
XNU = ${XNU_SOURCE_DIR}
# Its headers as the kernel's build installs them (KERNEL_SDKROOT), found
# before the SDK's, which are still Darwin 19's.
# Before xnu's sources (bsd/sys/cdefs.h there is every platform's; the
# installed one is the Mac's). Private ones first, as in the SDK; and the
# assembler macros of its
# EXTERNAL_HEADERS/architecture (UNWIND_EPILOGUE), newer than the SDK's.
XNU_HDRS = -I${.OBJDIR}/xnu-external -I${KERNEL_SDKROOT}${SLF}/${SYSPRIVHDR} \
	-I${KERNEL_SDKROOT}/usr/local/include -I${KERNEL_SDKROOT}/usr/include
MACH_DEFS != echo ${XNU}/osfmk/mach/*.defs

.PATH: ${XNU}/libsyscall
.PATH: ${XNU}/libsyscall/wrappers
.PATH: ${XNU}/libsyscall/custom
.PATH: ${XNU}/libsyscall/os
.PATH: ${XNU}/libsyscall/mach

MK_WERROR = no

LIB = system_kernel

CFLAGS.os_packet.o = -fno-builtin
CFLAGS.os_channel.o = -fno-builtin
CFLAGS.os_nexus.o = -fno-builtin
# seems to be a version at Kernel/xnu/bsd/netinet/cpu_in_cksum_gen.c
CFLAGS.cpu_copy_in_cksum_gen.o = -fno-builtin
CFLAGS.cpu_in_cksum_gen.o = -fno-builtin
CFLAGS.os_channel_event.o = -fno-builtin
# sys/os_log_coprocessor.h wants <os/log.h> (os_log_type_t), which the SDK
# has only once libsystem_trace is built: xnu's, when it is missing.
CFLAGS.os_log_coprocessor.o = -idirafter ${XNU}/libkern

CFLAGS = -Os -fno-builtin \
	--sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-Wno-implicit-int -Wno-implicit-function-declaration \
	-Wno-int-conversion -Wno-incompatible-sysroot \
	-Wno-nullability-completeness -no-cpp-precomp -nostdlib \
	-fdollars-in-identifiers -fno-common -fno-stack-protector \
	-fno-stack-check -momit-leaf-frame-pointer \
	-D__DARWIN_VERS_1050 -DLIBSYSCALL_INTERFACE -DSYSCALL_PRE1050 \
	-DNO_SYSCALL_LEGACY -DCF_OPEN_SOURCE -DCF_EXCLUDE_CSTD_HEADERS \
	-DDEBUG -D_FORTIFY_SOURCE=0 -DDARWIN_C_SOURCE=DARWIN_C_FULL \
	-DPRIVATE -DTARGET_OS_BRIDGE=0 -D__DARWIN_UNIX03 \
	${XNU_HDRS} \
	-I${XNU}/bsd -I${XNU}/libsyscall/mach -I${.OBJDIR} \
	-I${XNU}/libsyscall/os \
	-I${XNU}/libsyscall/wrappers/spawn \
	-I${ROOT_SOURCE_DIR}/Frameworks \
	-I${XNU}/libsyscall/wrappers \
	-I${XNU}/libsyscall/wrappers/string \
	-I${XNU}/libsyscall/wrappers/libproc \
	-I${XNU}/libsyscall \
	-I${XNU}/libsyscall/mach \
	-I${ROOT_BINARY_DIR}/${CpuArch} \
	-I${MINKAR_SDKROOT}/usr/local/include \
	-I${MINKAR_SDKROOT}/usr/local/include/kernel \
	-I${MINKAR_SDKROOT}${SLF}/${SYSPRIVHDR} \
	-I${.OBJDIR}/internal_hdr/include \
	-I${.OBJDIR}/internal_hdr/include/mach \
	-I${.OBJDIR}/${CpuArch} \
	-I${.OBJDIR}/mig_hdr/include/mach \
	-I${.OBJDIR}/mig_hdr/include \
	-I${.OBJDIR}/mig_hdr/include/servers \
	-I${XNU}/osfmk ${CFLAGS.${.TARGET:T}}

ACFLAGS = -x assembler-with-cpp ${CFLAGS}

# legacy syscalls
SRCS = \
	legacy/accept.c \
	legacy/bind.c \
	legacy/getattrlist.c \
	legacy/getpeername.c \
	legacy/getsockname.c \
	legacy/lchown.c \
	legacy/listen.c \
	legacy/recvfrom.c \
	legacy/recvmsg.c \
	legacy/sendmsg.c \
	legacy/sendto.c \
	legacy/setattrlist.c \
	legacy/socketpair.c \
	legacy/connect.c \
	legacy/mprotect.c \
	legacy/msync.c \
	legacy/select-pre1050.c \
	legacy/select.c \
	legacy/getaudit.c

# unix03 syscalls
SRCS += \
	unix03/chmod.c \
	unix03/fchmod.c \
	unix03/getrlimit.c \
	unix03/mmap.c \
	unix03/munmap.c \
	unix03/setrlimit.c

# cancelable syscalls
SRCS += \
	cancelable/pselect-darwinext-cancel.c \
	cancelable/pselect-darwinext.c \
	cancelable/fcntl.c \
	cancelable/fcntl-cancel.c \
	cancelable/select.c \
	cancelable/select-cancel.c \
	cancelable/sigsuspend.c \
	cancelable/sigsuspend-cancel.c \
	cancelable/open.c \
	open-base.c

# custom syscall wrappers
SRCS += \
	custom/errno.c

# Public names for system calls generated only with two underscores
SRCS += \
	sigaltstack.c

# Work interval instances, which libdispatch's workgroups use and the
# published libsyscall leaves out (Minkar's own)
SRCS += \
	work_interval_instance.c

# These Skywalk sources are all empty in the public xnu
SRCS += \
	skywalk/os_packet.c \
	skywalk/cpu_in_cksum.s \
	skywalk/os_channel.c \
	skywalk/os_nexus.c \
	skywalk/os_channel_event.c \
	skywalk/cpu_copy_in_cksum.s \
	skywalk/cpu_copy_in_cksum_gen.c \
	skywalk/cpu_in_cksum_gen.c

# General wrappers
SRCS += \
	mach_approximate_time.c \
	mach_continuous_time.c \
	mach_absolute_time.s \
	mach_timebase_info.c \
	mach_bridge_remote_time.c \
	mach_get_times.c \
	mach_boottime.c \
	libproc/libproc.c \
	libproc/proc_listpidspath.c \
	proc.c \
	spawn/posix_spawn.c \
	terminate_with_reason.c \
	kill.c \
	ioctl.c \
	rename.c \
	clonefile.c \
	unlinkat.c \
	renameat.c \
	renamex.c \
	unlink.c \
	rmdir.c \
	carbon_delete.c \
	utimensat.c \
	setpriority.c \
	guarded_open_dprotected_np.c \
	quota_obsolete.c \
	getiopolicy_np.c \
	gethostuuid.c \
	thread_register_state.c \
	stackshot.c \
	sfi.c \
	posix_sem_obsolete.c \
	pid_shutdown_networking.c \
	coalition.c \
	fs_snapshot.c \
	work_interval.c \
	remove-counter.c \
	open_dprotected_np.c \
	varargs_wrappers.s \
	persona.c \
	guarded_open_np.c \
	kdebug_trace.c \
	reboot.c \
	csr.c \
	init_cpu_capabilities.c \
	__commpage_gettimeofday.c \
	__get_cpu_capabilities.s \
	_libkernel_init.c \
	string/strlen.c \
	string/index.c \
	string/strcmp.c \
	string/memset.c \
	string/memcpy.c \
	string/strsep.c \
	string/strcpy.c \
	string/strlcpy.c \
	alloc_once.c \
	log_data.c \
	event_wrappers.c \
	exclaves.c \
	kern_debug.c \
	nfsclnt.c \
	spawn/posix_spawn_filtering.c \
	statfs_ext.c \
	system-version-compat.c \
	system-version-compat-support.c \
	os_log_coprocessor.c

# mach traps
SRCS += \
	port_descriptions.c \
	clock_sleep.c \
	error_codes.c \
	exc_catcher_state_identity.c \
	exc_catcher_state.c \
	exc_catcher.c \
	fprintf_stderr.c \
	host.c \
	mach_error_string.c \
	mach_error.c \
	mach_init.c \
	mach_msg.c \
	mach_traps.s \
	mig_allocate.c \
	mig_deallocate.c \
	mig_reply_setup.c \
	mig_reply_port.c \
	mig_strncpy.c \
	ms_thread_switch.c \
	panic.c \
	port_obj.c \
	semaphore.c \
	slot_name.c \
	string.c \
	mach_legacy.c \
	mach_right.c \
	thread_act.c \
	mach_port.c \
	mach_vm.c \
	mach_eventlink.c \
	task.c \
	vm_reclaim.c
#OBJS = ${SRCS:S/.c$/.o/:S/.s$/.o/}

LDFLAGS = \
	-umbrella System -mmacos-version-min=${MACOS_VERSION_MIN} \
	-L${MINKAR_SDKROOT}/usr/lib/system \
	-Wl,-install_name,/usr/lib/system/libsystem_kernel.dylib \
	-Wl,-current_version,12377.121.6 -Wl,-compatibility_version,1.0.0

MIG_FLAGS = -novouchers -arch ${CpuArch} -cc ${MIGCC} ${XNU_HDRS} \
	-I${MINKAR_SDKROOT}/usr/include -I${MINKAR_SDKROOT}/usr/local/include \
	-mmacos-version-min=${MACOS_VERSION_MIN} -fno-stack-check \
	-fno-stack-protector

all: lib${LIB}.dylib
lib${LIB}.dylib: ${.OBJDIR}/lib${LIB}.dylib

# A file, not a target that is never there: as one, it made the syscall
# stubs below out of date in every build (generated and assembled again,
# and libsystem_kernel, libkernel.a and dyld linked again).
${.OBJDIR}/copy_defs.stamp: ${MACH_DEFS}
	mkdir -p ${MINKAR_SDKROOT}${SLF}/${SYSPRIVHDR}/mach
	rsync -cL ${MACH_DEFS} ${MINKAR_SDKROOT}${SLF}/${SYSPRIVHDR}/mach/
	touch ${.TARGET}

${.OBJDIR}/xnu-external/architecture: ${XNU}/EXTERNAL_HEADERS/architecture
	mkdir -p ${.OBJDIR}/xnu-external
	ln -sfn ${.ALLSRC} ${.TARGET}

# Generate syscall stubs - 24614EF311E7C98600E78584 libsyscalls.a
# Made again when the syscall table, the scripts, the hand-written stubs
# and their headers (custom/), the platform's list or this Makefile change.
SYSCALL_INPUTS != find ${XNU}/libsyscall/custom ${XNU}/libsyscall/Platforms -print
${.OBJDIR}/libsyscalls.a: ${XNU}/bsd/kern/syscalls.master ${.OBJDIR}/copy_defs.stamp \
	${.OBJDIR}/xnu-external/architecture ${SYSCALL_INPUTS} \
	${XNU}/libsyscall/xcodescripts/create-syscalls.pl \
	${XNU}/libsyscall/xcodescripts/compile-syscalls.pl ${.CURDIR}/Makefile
	mkdir -p ${.OBJDIR}/sys
	env SDKROOT=${MINKAR_SDKROOT} BUILT_PRODUCTS_DIR=${.OBJDIR} \
	DEVELOPER_DIR=${ROOT_BINARY_DIR}/Developer \
	PATH=${TOOLS}:${PATH} ARCHS=${CpuArch} SRCROOT=${XNU}/libsyscall \
	OBJROOT=${.OBJDIR} \
	${XNU}/libsyscall/xcodescripts/create-syscalls.pl \
	  ${XNU}/bsd/kern/syscalls.master ${XNU}/libsyscall/custom \
	  ${XNU}/libsyscall/Platforms MacOSX ${.OBJDIR}/sys
	# No ___vfork: the kernel has no vfork(2) (trap 66 is nosys without
	# CONFIG_VFORK), and Libc's vfork() is fork() (__fork). The script takes
	# every #if of syscalls.master as true, so it would make the stub.
	sed -i -e '/\/___vfork\.s$$/d' ${.OBJDIR}/sys/stubs.list
	env SDKROOT=${MINKAR_SDKROOT} SDK_INSTALL_HEADERS_ROOT=. \
	OTHER_CFLAGS="${XNU_HDRS}" MACOS_VERSION_MIN=${MACOS_VERSION_MIN} \
	BUILT_PRODUCTS_DIR=${.OBJDIR} \
	DEVELOPER_DIR=${ROOT_BINARY_DIR}/Developer PATH=${TOOLS}:${PATH} \
	ARCHS=${CpuArch} SRCROOT=${XNU}/libsyscall OBJROOT=${.OBJDIR} \
	${XNU}/libsyscall/xcodescripts/compile-syscalls.pl \
	  ${.OBJDIR}/sys/stubs.list ${.TARGET}

# The MIG interfaces libsystem_kernel implements the client side of (the
# MIGS list of libsyscall's mach_install_mig.sh, plus netname).
MACH_USER_DEFS = clock.defs clock_priv.defs clock_reply.defs exc.defs \
	host_priv.defs host_security.defs mach_eventlink.defs mach_host.defs \
	mach_port.defs mach_voucher.defs memory_entry.defs processor.defs \
	processor_set.defs restartable.defs task.defs thread_act.defs \
	vm_map.defs mach_vm.defs servers/netname.defs

# bash runs the script: it uses [[ ]], and /bin/sh is dash on Debian and
# Ubuntu (the CI runners).
${.OBJDIR}/libmach.a: ${MACH_DEFS} ${.OBJDIR}/xnu-external/architecture
	mkdir -p ${.OBJDIR}/obj/mig_hdr/include/mach \
	  ${.OBJDIR}/obj/mig_hdr/include/servers \
	  ${.OBJDIR}/obj/internal_hdr/include/mach \
	  ${.OBJDIR}/${CpuArch}
	SDKROOT=${MINKAR_SDKROOT} PLATFORM_NAME=MacOSX ARCHS=${CpuArch} \
	SRCROOT=${XNU}/libsyscall OBJROOT=${.OBJDIR}/obj \
	BUILT_PRODUCTS_DIR=${.OBJDIR} \
	DEVELOPER_DIR=${ROOT_BINARY_DIR}/Developer PATH=${TOOLS}:${PATH} \
	CFLAGS="${CFLAGS}" bash -xe ${XNU}/libsyscall/xcodescripts/mach_install_mig.sh
	# The script generates headers with "-arch i386", as Apple's does, and
	# leaves i386 user stubs behind as a side effect. The library needs
	# x86_64 ones: with __LP64__, libsyscall's vm_map.defs becomes the
	# mach_vm interface, and pointer-sized types have the kernel's size.
	rm -rf ${.OBJDIR}/obj64 && mkdir -p ${.OBJDIR}/obj64
	set -e; cd ${.OBJDIR}/obj64; \
	for d in ${MACH_USER_DEFS:S|^|${XNU}/libsyscall/mach/|}; do \
	    ${MIG} ${MIG_FLAGS} -server /dev/null $$d; \
	done
	# exc_server too, as Libsyscall has it: libsyscall's exc.defs makes it
	# call internal_catch_exception_raise and the like (exc_catcher*.c),
	# which find the program's catch_exception_raise (Breakpad's).
	set -e; cd ${.OBJDIR}/obj64; \
	    ${MIG} ${MIG_FLAGS} -user /dev/null -header /dev/null -server excServer.c \
	    ${XNU}/libsyscall/mach/exc.defs
	set -e; for f in ${.OBJDIR}/obj64/*User.c ${.OBJDIR}/obj64/excServer.c; \
	do \
	    ${CC} -I${.OBJDIR}/obj64 ${CFLAGS} -o $$f.o -c $$f; \
	done
	${AR} rcs ${.TARGET} ${.OBJDIR}/obj64/*.o

# The *_internal.h headers come from mach_install_mig.sh (internal_hdr),
# which makes them, as libsyscall needs, for a 32-bit architecture.

# The MIG interfaces' user headers (mach/task.h, mach/mach_host.h...) into
# the SDK, as Darwin 25's Libsyscall installs them (its xnu no longer does):
# before anything else of the userland builds (Kernel's installhdrs_userland).
mig-headers: .PHONY ${.OBJDIR}/libmach.a
	mkdir -p ${MINKAR_SDKROOT}/usr/include ${MINKAR_SDKROOT}/usr/local/include
	# The public <mach/mach.h> without its PRIVATE part (the aux data of
	# mach_msg2, whose types only the private <mach/message.h> has), as
	# Libsyscall installs it.
	${UNIFDEF} -UPRIVATE -o ${.OBJDIR}/mig_hdr/include/mach/mach.h.public \
	    ${.OBJDIR}/mig_hdr/include/mach/mach.h || [ $$? -eq 1 ]
	rsync -rc --exclude=mach/mach.h ${.OBJDIR}/mig_hdr/include/ ${MINKAR_SDKROOT}/usr/include/
	rsync -c ${.OBJDIR}/mig_hdr/include/mach/mach.h.public ${MINKAR_SDKROOT}/usr/include/mach/mach.h
	rsync -rc ${.OBJDIR}/mig_hdr/local/include/ ${MINKAR_SDKROOT}/usr/local/include/

lib${LIB}.a: ${.OBJDIR}/libmach.a ${.OBJDIR}/libsyscalls.a
# Every object includes MIG's headers (mig_hdr), which libmach.a's rule
# generates: also with -j, and from a clean object directory.
${SRCS:R:S/$/.o/}: ${.OBJDIR}/libmach.a

${.OBJDIR}/_libc_funcptr.o: ${XNU}/libsyscall/wrappers/_libc_funcptr.c ${.OBJDIR}/libmach.a
	${CC} -c ${XNU}/libsyscall/wrappers/_libc_funcptr.c -o ${.TARGET} ${CFLAGS}

# dyld's static libkernel.a also carries the weak stand-ins of
# _libc_weak_funcptr.c (malloc, the voucher calls), as Darwin 25's
# Libsyscall_static does; the dylib must not, or they would hide the real ones.
${.OBJDIR}/_libc_weak_funcptr.o: ${XNU}/libsyscall/wrappers/_libc_weak_funcptr.c ${.OBJDIR}/libmach.a
	${CC} -c ${XNU}/libsyscall/wrappers/_libc_weak_funcptr.c -o ${.TARGET} ${CFLAGS}

${.OBJDIR}/lib${LIB}.dylib: ${.OBJDIR}/_libc_funcptr.o ${.OBJDIR}/_libc_weak_funcptr.o lib${LIB}.a
	mkdir -p ${MINKAR_SDKROOT}/usr/local/lib/kernel
	${TOOLS}/llvm-libtool-darwin -static -no_warning_for_no_symbols \
	  -o ${.OBJDIR}/libkernel.a ${.OBJDIR}/lib${LIB}.a \
		${.OBJDIR}/libmach.a ${.OBJDIR}/libsyscalls.a
	${CC} -shared -dylib -fuse-ld=${LD} -nostdlib -o ${.TARGET} ${LDFLAGS} \
	  -Wl,-force_load,${.OBJDIR}/libkernel.a \
	  -Wl,-force_load,${.OBJDIR}/_libc_funcptr.o \
	  -Wl,-install_name,/usr/lib/system/libsystem_kernel.dylib \
	  -Wl,-current_version,12377.121.6 \
	  -Wl,-compatibility_version,1.0.0 \
	  -L${MINKAR_SDKROOT}/usr/lib/system -lsystem_c -ldyld
	rsync -cL ${.TARGET} ${MINKAR_SDKROOT}/usr/lib/system/
	rsync -cL ${.TARGET} ${SYSROOT_DIR}/usr/lib/system/
	# Headers laid out as in the macOS SDK: public ones without their
	# PRIVATE parts in /usr/include, private ones in /usr/local/include.
	# unifdef exits 1 when it removed something.
	mkdir -p ${MINKAR_SDKROOT}/usr/local/include
	# Copied by content: unchanged headers keep their dates (what includes
	# them, WebKit's precompiled headers, is not built again).
	${TOOLS}/unifdef -UPRIVATE -o ${.OBJDIR}/libproc.h \
	  ${XNU}/libsyscall/wrappers/libproc/libproc.h || test $$? -eq 1
	rsync -c ${.OBJDIR}/libproc.h ${XNU}/libsyscall/wrappers/spawn/spawn.h ${MINKAR_SDKROOT}/usr/include/
	rsync -c ${XNU}/libsyscall/wrappers/libproc/libproc_internal.h \
	  ${XNU}/libsyscall/wrappers/libproc/libproc_private.h \
	  ${XNU}/libsyscall/wrappers/spawn/spawn_private.h \
	  ${MINKAR_SDKROOT}/usr/local/include/
	${TOOLS}/llvm-libtool-darwin -static -no_warning_for_no_symbols \
	  -o ${.OBJDIR}/libkernel_static.a ${.OBJDIR}/libkernel.a \
	  ${.OBJDIR}/_libc_weak_funcptr.o
	rsync -cL ${.OBJDIR}/libkernel_static.a \
	  ${MINKAR_SDKROOT}/usr/local/lib/kernel/libkernel.a

.include <bsd.lib.mk>
