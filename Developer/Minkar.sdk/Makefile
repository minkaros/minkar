.include <bsd.own.mk>

PLATFORM_DIR = ${ROOT_BINARY_DIR}/Developer/Platforms/Minkar.platform
FPATH = /System/Library/Frameworks/System.framework
libc_path = ${ROOT_SOURCE_DIR}/Libraries/Libsystem/libsystem_c
objc_path = ${ROOT_SOURCE_DIR}/Libraries/objc4
# D25_HEADERS: the headers of libplatform, libpthread, libmalloc,
# libdispatch and libsyscall's os/, Darwin 25's, as their builds see them.
.include "${ROOT_SOURCE_DIR}/Libraries/Libsystem/darwin25.mk"

all: ${PLATFORM_DIR} ${TOOLS}/unifdef .EXEC
	mkdir -p ${MINKAR_SDKROOT}${FPATH}/Versions/B
	mkdir -p ${MINKAR_SDKROOT}/usr/local/include
	mkdir -p ${MINKAR_SDKROOT}/usr/local/lib
	mkdir -p ${MINKAR_SDKROOT}/usr/local/bin
	mkdir -p ${MINKAR_SDKROOT}/usr/include
	mkdir -p ${MINKAR_SDKROOT}/usr/lib
	mkdir -p ${MINKAR_SDKROOT}/usr/bin
	rsync -cL ${.CURDIR}/SDKSettings.plist ${.CURDIR}/SDKSettings.json \
		${.CURDIR}/Entitlements.plist ${MINKAR_SDKROOT}/
	# -n: links to directories are replaced, not made again inside the
	# directory (which changed its date in every build, and dyld, which
	# depends on it, was compiled again).
	ln -sfn Versions/Current/PrivateHeaders ${MINKAR_SDKROOT}${FPATH}/PrivateHeaders
	# The SPI_ availability macros Darwin 25's private headers use, from
	# AvailabilityVersions' template (Kernel/AvailabilityVersions/expand.py).
	python3 ${ROOT_SOURCE_DIR}/Kernel/AvailabilityVersions/expand.py \
	    ${ROOT_SOURCE_DIR}/Kernel/AvailabilityVersions/templates/AvailabilityInternalPrivate.h \
	    ${MINKAR_SDKROOT}/usr/local/include/AvailabilityInternalPrivate.h
	ln -sfn Versions/Current/Resources ${MINKAR_SDKROOT}${FPATH}/Resources
	ln -sfn B ${MINKAR_SDKROOT}${FPATH}/Versions/Current
	ln -sf Versions/Current/System ${MINKAR_SDKROOT}${FPATH}/System
	ln -sf ../../../../../../usr/lib/libSystem.B.dylib ${MINKAR_SDKROOT}${FPATH}/Versions/B/System
	ln -sf libSystem.B.dylib ${MINKAR_SDKROOT}/usr/lib/libSystem.dylib
	mkdir -p ${MINKAR_SDKROOT}/System/Library/Frameworks/Kernel.framework/Versions/A
	ln -sfn Versions/A/Headers ${MINKAR_SDKROOT}/System/Library/Frameworks/Kernel.framework/Headers
	ln -sfn Versions/A/PrivateHeaders ${MINKAR_SDKROOT}/System/Library/Frameworks/Kernel.framework/PrivateHeaders
	# xnu installs IOReturn.h & co. in IOKit.framework/Versions/A, and
	# Libsystem includes them as <IOKit/...> before IOKitUser is built.
	mkdir -p ${MINKAR_SDKROOT}/System/Library/Frameworks/IOKit.framework/Versions/A/Headers \
		${MINKAR_SDKROOT}/System/Library/Frameworks/IOKit.framework/Versions/A/PrivateHeaders
	ln -sfn Versions/A/Headers ${MINKAR_SDKROOT}/System/Library/Frameworks/IOKit.framework/Headers
	ln -sfn Versions/A/PrivateHeaders ${MINKAR_SDKROOT}/System/Library/Frameworks/IOKit.framework/PrivateHeaders
	# Compatibility symlinks
	ln -sfn Minkar.platform ${ROOT_BINARY_DIR}/Developer/Platforms/MacOSX.platform
	ln -sfn Minkar.sdk ${ROOT_BINARY_DIR}/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk
	# Libc's headers are installed and then edited in place (unifdef):
	# that is done in a stage here, and the result copied by content.
	rm -rf ${.OBJDIR}/libc-headers && mkdir -p ${.OBJDIR}/libc-headers
	env SRCROOT=${libc_path} DSTROOT=${.OBJDIR}/libc-headers \
		SDK_INSTALL_HEADERS_ROOT=. "PATH=${TOOLS}:${PATH}" ARCHS="${CpuArch} " \
		VARIANT_PLATFORM_NAME=macosx bash ${libc_path}/xcodescripts/headers.sh
	# libdarwin's os_variant SPI, which headers.sh does not install (asl,
	# Libnotify, Security and mDNSResponder include it).
	rsync -c ${libc_path}/os/variant_private.h \
	    ${.OBJDIR}/libc-headers/usr/local/include/os/
	# The other Darwin 25 components' headers (D25_HEADERS), staged too.
	rm -rf ${.OBJDIR}/d25-headers && mkdir -p ${.OBJDIR}/d25-headers
.for pair in ${D25_HEADERS}
	mkdir -p ${.OBJDIR}/d25-headers/${pair:C/^[^:]*://}
	rsync -rc --include='*/' --include='*.h' --exclude='*' \
	    ${pair:C/:.*$//}/ ${.OBJDIR}/d25-headers/${pair:C/^[^:]*://}/
.endfor
	# Libsystem's <os/alloc_once_private.h> (D25_ALLOC_ONCE).
	mkdir -p ${.OBJDIR}/d25-headers/usr/local/include/os
	rsync -c ${D25_ALLOC_ONCE} ${.OBJDIR}/d25-headers/usr/local/include/os/
	# Darwin 25's <mach-o/loader.h> and <mach-o/stab.h> (xnu's), which
	# dyld-1378's headers need (visionOS's platform numbers).
	mkdir -p ${.OBJDIR}/d25-headers/usr/include/mach-o
	rsync -c ${XNU_SOURCE_DIR}/EXTERNAL_HEADERS/mach-o/loader.h \
	    ${XNU_SOURCE_DIR}/EXTERNAL_HEADERS/mach-o/stab.h \
	    ${.OBJDIR}/d25-headers/usr/include/mach-o/
	# dyld-1378's headers (<mach-o/dyld.h>, <mach-o/dyld_priv.h>, <dlfcn.h>
	# and the rest of its include/), with the version constants
	# <mach-o/dyld_priv.h> includes, from AvailabilityVersions' template.
	rsync -rc --include='*/' --include='*.h' --exclude='*' \
	    ${ROOT_SOURCE_DIR}/Libraries/dyld/include/ ${.OBJDIR}/d25-headers/usr/include/
	python3 ${ROOT_SOURCE_DIR}/Kernel/AvailabilityVersions/expand.py \
	    ${ROOT_SOURCE_DIR}/Kernel/AvailabilityVersions/templates/dyld_version_defines.h \
	    ${.OBJDIR}/d25-headers/usr/include/mach-o/dyld_version_defines.h
	# <mach-o/dyld.h> marks some functions with DYLD_EXCLAVEKIT_UNAVAILABLE,
	# which no header defines (a platform this SDK does not have): gone.
	sed -i 's/ DYLD_EXCLAVEKIT_UNAVAILABLE//' \
	    ${.OBJDIR}/d25-headers/usr/include/mach-o/dyld.h
	# The userland log's private headers libsystem_trace (Minkar's own) is
	# written against, and Libc's os/assumes.h uses (os_log_pack_t).
	rsync -rc ${ROOT_SOURCE_DIR}/Libraries/Libsystem/libsystem_trace/xnu-6153/os/ \
	    ${.OBJDIR}/d25-headers/usr/local/include/os/
	# The SDK's own files here, but not the headers Libc and the others
	# install (their older copies here would replace them, and each pass
	# would write them again).
	cd ${.OBJDIR}/libc-headers && find . -type f | sed 's|^\.||' > ${.OBJDIR}/libc-headers.list
	cd ${.OBJDIR}/d25-headers && find . -type f | sed 's|^\.||' >> ${.OBJDIR}/libc-headers.list
	rsync -rlc --exclude-from=${.OBJDIR}/libc-headers.list ${.CURDIR}/usr ${.CURDIR}/System ${MINKAR_SDKROOT}/
	# The private headers that those components keep beside the public ones
	# go to usr/local/include, which the compiler searches first: the tree
	# finds them there, and usr/include is only the public interface.
	rsync -rlc --exclude='/usr/include/**_private.h' --exclude='/usr/include/*_private.h' \
	    --exclude=/usr/include/mach-o/dyld_priv.h --exclude=/usr/include/mach-o/utils_priv.h \
	    ${.OBJDIR}/d25-headers/ ${MINKAR_SDKROOT}/
	rsync -rlcm --include='*/' --include='*_private.h' --include=/mach-o/dyld_priv.h \
	    --include=/mach-o/utils_priv.h --exclude='*' \
	    ${.OBJDIR}/d25-headers/usr/include/ ${MINKAR_SDKROOT}/usr/local/include/
	rsync -rlc ${.OBJDIR}/libc-headers/ ${MINKAR_SDKROOT}/
	# Generated files are made here and copied by content, so unchanged
	# ones keep their dates (what includes them is not built again).
	${XNU_USERLAND}/bsd/sys/make_symbol_aliasing.sh \
		${MINKAR_SDKROOT} ${.OBJDIR}/_symbol_aliasing.h
	rsync -c ${.OBJDIR}/_symbol_aliasing.h ${MINKAR_SDKROOT}/usr/include/sys/_symbol_aliasing.h
	mkdir -p ${MINKAR_SDKROOT}/usr/include/objc
	rsync -cL ${objc_path}/runtime/runtime.h ${objc_path}/runtime/objc.h \
		${objc_path}/runtime/objc-sync.h ${objc_path}/runtime/objc-exception.h \
		${objc_path}/runtime/objc-auto.h ${objc_path}/runtime/objc-api.h \
		${objc_path}/runtime/message.h ${objc_path}/runtime/NSObject.h \
		${objc_path}/runtime/NSObjCRuntime.h ${objc_path}/runtime/objc-runtime.h \
		${objc_path}/runtime/Object.h ${objc_path}/runtime/Protocol.h \
		${MINKAR_SDKROOT}/usr/include/objc/
	mkdir -p ${MINKAR_SDKROOT}/usr/local/include/objc
	rsync -cL ${objc_path}/runtime/maptable.h ${objc_path}/runtime/NSObject-internal.h \
		${objc_path}/runtime/objc-abi.h ${objc_path}/runtime/objc-block-trampolines.h \
		${objc_path}/runtime/objc-gdb.h ${objc_path}/runtime/objc-internal.h \
		${objc_path}/runtime/objc-ptrauth.h ${objc_path}/runtime/hashtable.h \
		${objc_path}/runtime/hashtable2.h ${objc_path}/runtime/objc-class.h \
		${MINKAR_SDKROOT}/usr/local/include/objc/
	# Clang modules, for Swift's imports: the C library (Darwin, ours),
	# ObjectiveC (objc4's, as objc4's own build makes it), Dispatch
	# (libdispatch's for Darwin) and os.
	rsync -cL ${.CURDIR}/modules/Darwin.modulemap ${MINKAR_SDKROOT}/usr/include/module.modulemap
	# objc4 installs its map as usr/include/ObjectiveC.modulemap, its
	# paths under objc/; here it is objc/module.modulemap, paths and all.
	${TOOLS}/unifdef -k -DBUILD_FOR_OSX ${objc_path}/runtime/Module/ObjectiveC.modulemap | \
		sed -e 's#umbrella "objc"#umbrella "."#' -e 's#header "objc/#header "#' \
		> ${.OBJDIR}/objc.modulemap
	rsync -c ${.OBJDIR}/objc.modulemap ${MINKAR_SDKROOT}/usr/include/objc/module.modulemap
	rsync -cL ${objc_path}/runtime/Module/ObjectiveC.apinotes ${MINKAR_SDKROOT}/usr/include/objc/
	mkdir -p ${MINKAR_SDKROOT}/usr/include/dispatch ${MINKAR_SDKROOT}/usr/include/os
	rsync -cL ${.CURDIR}/usr/include/dispatch/darwin/module.modulemap \
		${MINKAR_SDKROOT}/usr/include/dispatch/module.modulemap
	rsync -cL ${.CURDIR}/modules/os.modulemap ${MINKAR_SDKROOT}/usr/include/os/module.modulemap
	# XPC's API notes for Swift (the frameworks install their own:
	# apinotes/README.md).
	mkdir -p ${MINKAR_SDKROOT}/usr/include/xpc
	rsync -cL ${.CURDIR}/apinotes/XPC.apinotes ${MINKAR_SDKROOT}/usr/include/xpc/
	# XPC's public headers are libxpc's own (one copy, kept with its code).
	rsync -cL ${ROOT_SOURCE_DIR}/Libraries/Libsystem/libxpc/xpc/*.h \
		${MINKAR_SDKROOT}/usr/include/xpc/
	# copyfile's headers are its own as well, here and not in its build:
	# libc++ (Kernel's stage, before Libsystem) includes copyfile.h.
	cd ${ROOT_SOURCE_DIR}/Libraries/Libsystem/copyfile && rsync -c copyfile.h \
		xattr_flags.h xattr_properties.h ${MINKAR_SDKROOT}/usr/include/ && \
		rsync -c copyfile_private.h ${MINKAR_SDKROOT}/usr/local/include/
	# The resolver's public headers are libresolv's, as it installs them:
	# <nameser.h>, with <arpa/nameser.h> a link to it, <resolv.h>, <dns.h>
	# and <dns_util.h>. They must match the library's struct __res_state.
	cd ${ROOT_SOURCE_DIR}/Libraries/Libsystem/libresolv && rsync -c resolv.h \
		nameser.h dns.h dns_util.h ${MINKAR_SDKROOT}/usr/include/
	ln -sfn ../nameser.h ${MINKAR_SDKROOT}/usr/include/arpa/nameser.h

SUBDIR = rpcsvc

.include <bsd.subdir.mk>

