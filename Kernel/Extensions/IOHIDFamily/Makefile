# Modifications Copyright (c) 2026 The Minkar contributors
MK_WERROR = no
SUBDIR =
KEXT = IOHIDFamily
BUNDLE_IDENTIFIER = com.apple.iokit.IOHIDFamily
BUNDLE_VERSION = 1.5.2
INFO_PLIST = IOHIDFamily/Info-IOHIDFamily.plist
KERNEL_PRIVATE = yes

SRCS = \
        IOHIDSystem/IOHIDevice.cpp \
        IOHIDSystem/IOHIKeyboard.cpp \
        IOHIDSystem/IOHIKeyboardMapper.cpp \
        IOHIDSystem/IOHIPointing.cpp \
        IOHIDSystem/IOBSDConsole.cpp \
        IOHIDSystem/IOFixed64.cpp \
        IOHIDSystem/IOFixedPoint64.cpp \
        IOHIDSystem/IOHIDPrivate.cpp \
        IOHIDSystem/IOHIDSystem.cpp \
        IOHIDSystem/IOHIDSystemCursorHelper.cpp \
        IOHIDSystem/IOHIDUserClient.cpp \
        IOHIDSystem/IOHIDWorkLoop.cpp \
        \
        IOHIDFamily/IOHIDEvent.cpp \
        IOHIDFamily/IOHIDFamilyPrivate.cpp \
        IOHIDFamily/IOHIDResource.cpp

CSTD = none
CXXSTD = none

SLF = /System/Library/Frameworks
CFLAGS = -Wno-implicit-int-conversion -Wno-sign-conversion \
        -Wno-elaborated-enum-base -Wno-nullability-completeness \
	-DAVAILABLE_MAC_OS_X_VERSION_10_13_AND_LATER="" -DPRIVATE \
        -DOMITPENDINGKEYCAPS \
	-I${.CURDIR}/IOHIDSystem -I${.CURDIR} -I${.CURDIR}/IOHIDFamily \
	-I${.CURDIR}/IOHIDSystem/IOKit/hidsystem \
        -I${MINKAR_SDKROOT}/usr/local/include/kernel \
	-I${ROOT_BINARY_DIR}${ROOT_SOURCE_DIR}/Kernel/xnu/EXPORT_HDRS/iokit \
	-I${ROOT_BINARY_DIR}${ROOT_SOURCE_DIR}/Kernel/xnu/EXPORT_HDRS/bsd \
	-I${ROOT_BINARY_DIR}${ROOT_SOURCE_DIR}/Kernel/xnu/EXPORT_HDRS/libkern \
	-I${ROOT_BINARY_DIR}${ROOT_SOURCE_DIR}/Kernel/xnu/EXPORT_HDRS/osfmk \
	-I${ROOT_BINARY_DIR}${ROOT_SOURCE_DIR}/Kernel/xnu/EXPORT_HDRS/san \
	-I${ROOT_BINARY_DIR}${ROOT_SOURCE_DIR}/Kernel/xnu/EXPORT_HDRS/security \
	-I${ROOT_SOURCE_DIR}/Kernel/xnu/osfmk \
	-include${MINKAR_SDKROOT}/usr/include/i386/endian.h \
	-include${MINKAR_SDKROOT}/usr/include/os/object.h \
	${CFLAGS.${.TARGET}}

LDFLAGS = -mmacos-version-min=${MACOS_VERSION_MIN} --sysroot=${MINKAR_SDKROOT} \
	-fuse-ld=${LD}

CFLAGS.IOHIDSystem.o = -include${.CURDIR}/IOHIDFamily/IOHIDElement.h
CFLAGS.IOHIDDevice.o = -include${.CURDIR}/IOHIDFamily/IOHIDDevice.h

all: copyheaders

copyheaders:
	rsync -cL ${.CURDIR}/IOHIDFamily/IOHIDInterface.h \
	    ${MINKAR_SDKROOT}${SLF}/IOKit.framework/Headers/hid/
	mkdir -p ${MINKAR_SDKROOT}${SLF}/IOKit.framework/Headers/usb
	# Empty, made once: touched in every build, what includes it was
	# compiled again each time.
	test -e ${MINKAR_SDKROOT}${SLF}/IOKit.framework/Headers/usb/IOUSBHostFamily.h || \
	    touch ${MINKAR_SDKROOT}${SLF}/IOKit.framework/Headers/usb/IOUSBHostFamily.h
	mkdir -p ${MINKAR_SDKROOT}${SLF}/IOKit.framework/Headers/hidsystem
	rsync -cL ${.CURDIR}/IOHIDFamily/IOHIDUsageTables.h \
	    ${MINKAR_SDKROOT}${SLF}/IOKit.framework/Headers/hidsystem
	rsync -cL ${.CURDIR}/IOHIDFamily/IOHIDUsageTables.h \
	    ${MINKAR_SDKROOT}${SLF}/IOKit.framework/Headers/hid/

SUBDIR = IOHIDSystem
#SUBDIR += HID

.include <bsd.subdir.mk>
.include <minkar.kext.mk>


