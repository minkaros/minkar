MK_WERROR = no
SUBDIR =

# Don't try to link System or Foundation to this
MK_OBJC_RUNTIME = no
LIB = objc.A
OBJC = ${CC} -ObjC
OBJCXX = ${CC} -ObjC++
SRCS =	runtime/hashtable2.mm \
	runtime/maptable.mm \
	runtime/objc-auto.mm \
	runtime/objc-cache.mm \
	runtime/objc-class.mm \
	runtime/objc-errors.mm \
	runtime/objc-exception.mm \
	runtime/objc-file.mm \
	runtime/objc-initialize.mm \
	runtime/objc-layout.mm \
	runtime/objc-load.mm \
	runtime/objc-loadmethod.mm \
	runtime/objc-lockdebug.mm \
	runtime/objc-runtime-new.mm \
	runtime/objc-runtime.mm \
	runtime/objc-sel.mm \
	runtime/objc-sync.mm \
	runtime/objc-typeencoding.mm \
	runtime/Object.mm \
	runtime/Protocol.mm \
	runtime/Messengers.subproj/objc-msg-x86_64.s \
	runtime/objc-magicsel.m \
	runtime/objc-accessors.mm \
	runtime/objc-references.mm \
	runtime/objc-os.mm \
	runtime/objc-block-trampolines.mm \
	runtime/objc-sel-table.s \
	runtime/objc-weak.mm \
	runtime/NSObject.mm \
	runtime/objc-opt.mm \
	runtime/objc-zalloc.mm

# objc-os.h includes objc-probes.h, which dtrace -h makes from objc-probes.d.
# Minkar has no dtrace -h on the build host: each probe is an empty macro
# (as the runtime's own -O0 builds without dtrace would have it).
CLEANFILES += objc-probes.h
objc-probes.h: ${.CURDIR}/runtime/objc-probes.d
	awk '/^[ \t]*probe / { n = $$0; sub(/^[ \t]*probe[ \t]+/, "", n); \
	    sub(/\(.*/, "", n); gsub(/__/, "_", n); n = "OBJC_RUNTIME_" toupper(n); \
	    printf "#define %s(...) do { } while (0)\n#define %s_ENABLED() (0)\n", n, n }' \
	    ${.ALLSRC} > ${.TARGET}.tmp && mv ${.TARGET}.tmp ${.TARGET}

# objc-runtime-new.mm includes libdarwin's <os/bsd.h>, which reaches the
# SDK only when Libsystem (built after objc4) installs libsystem_darwin's
# headers: here it is a link to the source, found after everything else.
LIBDARWIN_H = ${.CURDIR}/../Libsystem/libsystem_c/libdarwin/h
libdarwin/os/bsd.h: ${LIBDARWIN_H}/bsd.h
	mkdir -p ${.TARGET:H}
	ln -sf ${.ALLSRC} ${.TARGET}

CFLAGS.objc-auto.o = -fexceptions
CFLAGS.objc-exception.o = -fexceptions
CFLAGS.objc-lockdebug.o = -Os

# Optimised: the runtime was built without any -O (every message send's
# slow path, retain and release, class loading).
COMMONFLAGS = -Os --sysroot=${MINKAR_SDKROOT} \
		-mmacos-version-min=${MACOS_VERSION_MIN} \
		-momit-leaf-frame-pointer \
		-fdollars-in-identifiers \
		-fobjc-legacy-dispatch \
		-fno-objc-convert-messages-to-runtime-calls \
		-fblocks \
		-Wno-deprecated-declarations \
		-I${.CURDIR}/runtime -I${.OBJDIR} -I${.CURDIR}/minkar/include \
		-idirafter${XNU_USERLAND}/bsd \
		-I${.CURDIR}/../Libsystem/libsystem_blocks \
		-I${MINKAR_SDKROOT}/usr/local/include \
		-I${MINKAR_SDKROOT}/usr/local/include/kernel \
		-idirafter${MINKAR_SDKROOT}/System/Library/Frameworks/System.framework/Versions/B/PrivateHeaders \
		-I${ROOT_BINARY_DIR}/${CpuArch} \
		-idirafter${.CURDIR}/../Libsystem/libsystem_c \
		-idirafter${.OBJDIR}/libdarwin \
		${CFLAGS.${.TARGET:T}}

# As objc.xcodeproj builds it: objc-config.h picks the features
# (SUPPORT_PREOPT, SUPPORT_NONPOINTER_ISA...) for the target; only what
# OBJC_EXPORT marks is exported.
COMMONFLAGS += -D_LIBC_NO_FEATURE_VERIFICATION -DOS_OBJECT_USE_OBJC=0 \
	      -DOBJC_USE_ROSETTA=0 \
	      -DNDEBUG=1 -fvisibility=hidden

CFLAGS = ${COMMONFLAGS} -std=gnu17
OBJCFLAGS = ${COMMONFLAGS} -std=gnu17 \
	    -fno-objc-convert-messages-to-runtime-calls
OBJCXXFLAGS = -fno-exceptions -fno-rtti ${COMMONFLAGS} -std=gnu++20 \
	      -D_LIBCPP_VISIBLE="" -fno-objc-convert-messages-to-runtime-calls
# The .m and .mm rules do not use CFLAGS: their header dependencies
# (bsd.dep.mk's DEPEND_CFLAGS) are added here, or a changed header (such
# as NSObject.h) leaves stale objects behind.
OBJCFLAGS += ${${DEPEND_CFLAGS_CONDITION}:?${DEPEND_CFLAGS}:}
OBJCXXFLAGS += ${${DEPEND_CFLAGS_CONDITION}:?${DEPEND_CFLAGS}:}
CXXFLAGS = -fno-exceptions -fno-rtti ${COMMONFLAGS} -std=gnu++20 -D_LIBCPP_VISIBLE=""
ACFLAGS = ${COMMONFLAGS}

LDFLAGS = --sysroot=${MINKAR_SDKROOT} -L${MINKAR_SDKROOT}/usr/lib \
	-mmacos-version-min=${MACOS_VERSION_MIN} \
	-Wl,-install_name,/usr/lib/libobjc.A.dylib -Wl,-current_version,228 \
	-Wl,-compatibility_version,1  \
	-Wl,-sectalign,__DATA,__objc_data,0x1000 -lc++ \
	-Wl,-unexported_symbols_list,${.CURDIR}/unexported_symbols \
	-lobjc-trampolines -lSystem

all: ${.OBJDIR}/libobjc-trampolines.dylib ${.OBJDIR}/libobjc.A.dylib

# No compatibility version (0.0.0), as in objc4's published project: its
# objc-trampolines target sets only DYLIB_CURRENT_VERSION = 228
# (objc.xcodeproj); no designated app links it (libobjc loads it).
${.OBJDIR}/libobjc-trampolines.dylib: ${.CURDIR}/runtime/objc-blocktramps-x86_64.s
	${CC} --target=${CpuArch}-apple-darwin -x assembler-with-cpp \
	  -mmacos-version-min=${MACOS_VERSION_MIN} \
	  --sysroot=${MINKAR_SDKROOT} -fpic -shared -Wl,-dylib \
	  -fuse-ld=${LD} -o ${.OBJDIR}/libobjc-trampolines.dylib \
	  -Wl,-install_name,/usr/lib/libobjc-trampolines.dylib \
	  -Wl,-current_version,228 -lSystem \
	  ${.ALLSRC}
	mkdir -p ${SYSROOT_DIR}/usr/lib ${MINKAR_SDKROOT}/usr/lib
	rsync -cL ${.OBJDIR}/libobjc-trampolines.dylib ${MINKAR_SDKROOT}/usr/lib/
	rsync -cL ${.OBJDIR}/libobjc-trampolines.dylib ${SYSROOT_DIR}/usr/lib/

${.OBJDIR}/libobjc.A.dylib: lib${LIB}.a ${.OBJDIR}/libobjc-trampolines.dylib
	${CC} -fuse-ld=${LD} -shared -o ${.TARGET} ${OBJS} ${LDFLAGS} \
		-L${MINKAR_SDKROOT}/usr/lib -lobjc-trampolines
	mkdir -p ${MINKAR_SDKROOT}/usr/lib ${SYSROOT_DIR}/usr/lib
	rsync -cL ${.TARGET} ${MINKAR_SDKROOT}/usr/lib/
	rsync -cL ${.TARGET} ${SYSROOT_DIR}/usr/lib/
	ln -sf libobjc.A.dylib ${MINKAR_SDKROOT}/usr/lib/libobjc.dylib
	ln -sf libobjc.A.dylib ${SYSROOT_DIR}/usr/lib/libobjc.dylib

#add_executable(objcdt STATIC
#	./runtime/objc-cache.mm
#	./objcdt/json.mm
#	./objcdt/objcdt.mm
#	./runtime/objc-probes.d
#)

.include <bsd.lib.mk>

# After bsd.lib.mk, which makes OBJS.
${OBJS}: objc-probes.h libdarwin/os/bsd.h
