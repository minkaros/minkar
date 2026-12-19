MK_OBJC_RUNTIME = no
MK_WERROR = no
FRAMEWORK = CoreServices
FMWK_VERSION = A
FMWK_COMPAT_VERSION = 1.0.0
SRCS = CoreServices.c Debugging.c MacMemory.c Files.c fp.c Aliases.c Folders.c KeyTranslate.c Resources.c Gestalt.c IconsCore.c MDItem.c LSItemInfo.c \
	UnicodeUtilities.c DateTimeUtils.c BackupCore.c TextEncodingConverter.c NSUserActivity.m
HEADERS = CoreServices.h Debugging.h Metadata.h MacErrors.h MacMemory.h Files.h Aliases.h Folders.h Resources.h Gestalt.h IconsCore.h Finder.h LSItemInfo.h \
	UnicodeUtilities.h DateTimeUtils.h BackupCore.h TextEncodingConverter.h

RESOURCES=Info.plist English.lproj

CFLAGS = -I${.CURDIR:H} -F${MINKAR_SDKROOT}/System/Library/Frameworks/CoreServices.framework/Frameworks
SUBDIR =
# LaunchServices, FSEvents and AE (built before this one, in Frameworks/Makefile)
# live in this framework's Frameworks directory; CoreServices re-exports them.
LS_DYLIB = ${MINKAR_SDKROOT}/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/LaunchServices
FSE_DYLIB = ${MINKAR_SDKROOT}/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/FSEvents.framework/Versions/A/FSEvents
AE_DYLIB = ${MINKAR_SDKROOT}/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/AE.framework/Versions/A/AE
LDFLAGS += -F${MINKAR_SDKROOT}/System/Library/Frameworks -Wl,-reexport_framework,CFNetwork -Wl,-reexport_library,${LS_DYLIB} -Wl,-reexport_library,${FSE_DYLIB} -Wl,-reexport_library,${AE_DYLIB}
LDFLAGS += -framework CoreFoundation
# Unicode collation (UnicodeUtilities.c) on the system's ICU, whose names
# carry no version suffix.
CFLAGS.UnicodeUtilities.c = -DU_DISABLE_RENAMING=1
# Gestalt's version when SystemVersion.plist cannot be read.
CFLAGS.Gestalt.c = -DMINKAR_COMPAT_VERSION=\"${PROD_COMPAT_VERSION}\"
LDFLAGS += -licucore
# NSUserActivity (NSUserActivity.m) is declared in Foundation's header,
# which is not installed yet when this framework is built.
CFLAGS.NSUserActivity.m = -I${.CURDIR:H}/Foundation/Headers -fobjc-arc -fblocks
LDFLAGS += -lobjc

fmwk-install-hook:
	mkdir -p ${MINKAR_SDKROOT}/System/Library/Frameworks \
	  ${SYSROOT_DIR}/System/Library/Frameworks
	rsync -rlc ${.OBJDIR}/${FRAMEWORK}.framework ${MINKAR_SDKROOT}/System/Library/Frameworks
	rsync -rlc ${.OBJDIR}/${FRAMEWORK}.framework ${SYSROOT_DIR}/System/Library/Frameworks

.include <minkar.framework.mk>
# Optimised: it was built without any -O.
CFLAGS += -O2
.include <bsd.subdir.mk>
