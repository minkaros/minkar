MK_WERROR = no

FRAMEWORK = CoreFoundation
FMWK_VERSION = A
INFO_PLIST = Info.plist

HEADERS = CFArray.h CFAttributedString.h CFBag.h CFFileDescriptor.h CFBase.h CFBinaryHeap.h CFBitVector.h CFBundle.h \
	CFByteOrder.h CFCalendar.h CFCharacterSet.h CFData.h CFDate.h \
	CFDateFormatter.h CFDictionary.h CFError.h CFLocale.h CFMessagePort.h \
	CFMachPort.h CFNumber.h CFNumberFormatter.h CFPlugIn.h CFPlugInCOM.h \
	CFPreferences.h CFPropertyList.h CFRunLoop.h CFSet.h CFSocket.h \
	CFStream.h CFString.h CFStringEncodingExt.h CFStringTokenizer.h CFTimeZone.h CFTree.h CFNotificationCenter.h \
	CFURL.h CFURLAccess.h CFURLEnumerator.h CFUUID.h CFUserNotification.h \
	CFXMLNode.h CFXMLParser.h CFXPCBridge.h CFAvailability.h CFUtilities.h \
	CFFileSecurity.h \
	CoreFoundation.h

PRIVATE_HEADERS = CFBundlePriv.h CFCharacterSetPriv.h CFError_Private.h \
	CFLogUtilities.h CFPriv.h CFRuntime.h CFStorage.h CFStreamAbstract.h \
	CFStreamPriv.h CFStreamInternal.h CFStringDefaultEncoding.h \
	CFStringEncodingConverter.h CFStringEncodingConverterExt.h \
	CFUniChar.h CFUnicodeDecomposition.h CFUnicodePrecomposition.h \
	ForFoundationOnly.h CFBurstTrie.h CFICULogging.h CFBridging.h CFBridgingPriv.h

SLF = /System/Library/Frameworks
INSTALL_NAME_DIR = ${SLF}/${FRAMEWORK}.framework/Versions/${FMWK_VERSION}

.include "MakefileVersion"

SRCS = CFApplicationPreferences.c \
	CFObjCClasses.c \
	CFArray.c \
	CFBag.c \
	CFBase.c \
	CFBasicHash.c \
	CFBigNumber.c \
	CFBinaryHeap.c \
	CFBinaryPList.c \
	CFBitVector.c \
	CFBridging.c \
	CFBuiltinConverters.c \
	CFBundle.c \
	CFBundle_Binary.c \
	CFBundle_Grok.c \
	CFBundle_InfoPlist.c \
	CFBundle_Locale.c \
	CFBundle_Resources.c \
	CFBundle_Strings.c \
	CFBurstTrie.c \
	CFCalendar.c \
	CFCharacterSet.c \
	CFConcreteStreams.c \
	CFData.c \
	CFDate.c \
	CFDateFormatter.c \
	CFDictionary.c \
	CFError.c \
	CFFileUtilities.c \
	CFICUConverters.c \
	CFLocale.c \
	CFLocaleIdentifier.c \
	CFLocaleKeys.c \
	CFMachPort.c \
	CFMessagePort.c \
	CFNumber.c \
	CFNumberFormatter.c \
	CFOldStylePList.c \
	CFPlatform.c \
	CFPlatformConverters.c \
	CFPlugIn.c \
	CFPlugIn_Factory.c \
	CFPlugIn_Instance.c \
	CFPlugIn_PlugIn.c \
	CFPreferences.c \
	CFPropertyList.c \
	CFRunLoop.c \
	CFRuntime.c \
	CFSet.c \
	CFSocket.c \
	CFSocketStream.c \
	CFSortFunctions.c \
	CFStorage.c \
	CFStream.c \
	CFString.c \
	CFStringEncodingConverter.c \
	CFStringEncodingDatabase.c \
	CFStringEncodings.c \
	CFStringScanner.c \
	CFStringUtilities.c \
	CFSystemDirectories.c \
	CFTimeZone.c \
	CFTree.c \
	CFURL.c \
	CFURLAccess.c \
	CFURLEnumerator.c \
	CFURLResources.c \
	CFStringTransform.c \
	CFStringTokenizer.c \
	CFAttributedString.c \
	CFFileDescriptor.c \
	CFFileSecurity.c \
	CFStringHyphenation.c \
	CFUUID.c \
	CFUniChar.c \
	CFUnicodeDecomposition.c \
	CFUnicodePrecomposition.c \
	CFUserNotification.c CFNotificationCenter.c \
	CFUtilities.c \
	CFVersion.c \
	CFWindowsUtilities.c \
	CFXMLInputStream.c \
	CFXMLNode.c \
	CFXMLParser.c \
	CFXMLPreferencesDomain.c \
	CFXMLTree.c \
	CFXPCBridge.c

#add_executable(plconvert RESOURCES plconvert.c)
#add_dependencies(plconvert CoreFoundation)

# Apple used "x86" as shorthand for "little endian" here, so extend as needed
.if "${CpuArch}" == "x86_64"
unicode_data_file_name = CFUnicodeData-L.mapping
.else
unicode_data_file_name = CFUnicodeData-B.mapping
.endif

CFLAGS = -O2 -ObjC -DCF_BUILDING_CF -DU_SHOW_CPLUSPLUS_API -DU_SHOW_DRAFT_API \
	-DDEPLOYMENT_TARGET_MACOSX -D"MAC_OS_X_VERSION_MAX_ALLOWED=0x0D0100" \
	-DVERSION=${VERSION} -DTARGET_OS_BRIDGE=0 -fconstant-cfstrings \
        -DINCLUDE_OBJC -DUSE_STRING_ROM -DTARGET_OS_IOSMAC=0 \
        -fexceptions -fconstant-cfstrings \
        -Wno-implicit-function-declaration -Wno-return-type \
	-idirafter${XNU_USERLAND}/bsd \
	-idirafter${XNU_USERLAND}/osfmk \
	-I${.OBJDIR} -I${ROOT_SOURCE_DIR}/Frameworks \
	-I${ROOT_SOURCE_DIR}/Libraries/Libsystem/liblaunch \
	-I${ROOT_SOURCE_DIR}/Libraries/Libsystem/libdispatch-1173/private \
	-I${ROOT_SOURCE_DIR}/Libraries/openbsm \
	-DU_DISABLE_RENAMING=1 \
	-I${ROOT_SOURCE_DIR}/Libraries/ICU/source/i18n \
	-I${ROOT_SOURCE_DIR}/Libraries/ICU/source/common \
	-I${ROOT_SOURCE_DIR}/Libraries/Libsystem/removefile \
	-I${ROOT_SOURCE_DIR}/Libraries/Libsystem/libsystem_blocks \
	-I${MINKAR_SDKROOT}/usr/local/include/kernel ${CFLAGS.${.TARGET:T}} \
	-I${MINKAR_SDKROOT}/System/Library/Frameworks/System.framework/Versions/B/PrivateHeaders \
        -I${.CURDIR:H}/Foundation/Headers \
	-include${XNU_USERLAND}/osfmk/mach/error.h \
	-include${XNU_USERLAND}/libsyscall/mach/mach/mach.h \
	-include${.CURDIR}/CoreFoundation_Prefix.h

LDFLAGS = -Wl,-dylib -fexceptions -Wl,-init,___CFInitialize \
	-Wl,-compatibility_version,150 -Wl,-current_version,${VERSION} \
	-Wl,-alias_list,${.CURDIR}/SymbolAliases \
	-Wl,-sectcreate,__UNICODE,__csbitmaps,${.CURDIR}/CFCharacterSetBitmaps.bitmap \
	-Wl,-sectcreate,__UNICODE,__properties,${.CURDIR}/CFUniCharPropertyDatabase.data \
	-Wl,-sectcreate,__UNICODE,__data,${.CURDIR}/${unicode_data_file_name} \
	-Wl,-segprot,__UNICODE,r,r \
	-lSystem -L${MINKAR_SDKROOT}/usr/lib -licucore -lobjc
SUBDIR =

${.OBJDIR}/mach-o/arch.h:
	mkdir -p ${.OBJDIR}/mach-o
	rsync -cL ${TOOLCHAIN_SRC}/include/mach-o/arch.h ${.TARGET}

${FRAMEWORK}: ${.OBJDIR}/mach-o/arch.h

FRAMEWORK_LIB = ${.OBJDIR}/${FRAMEWORK}.framework/Versions/${FMWK_VERSION}/${FRAMEWORK}
${FRAMEWORK}.framework.dSYM: ${FRAMEWORK}
	${DSYMUTIL} ${FRAMEWORK_LIB} -o ${.TARGET}
	rsync -rlc ${.OBJDIR}/${.TARGET} ${MINKAR_SDKROOT}/System/Library/Frameworks/

fmwk-install-hook:
	mkdir -p ${MINKAR_SDKROOT}/System/Library/Frameworks \
	  ${SYSROOT_DIR}/System/Library/Frameworks
	rsync -rlc ${.OBJDIR}/${FRAMEWORK}.framework ${MINKAR_SDKROOT}/System/Library/Frameworks
	rsync -rlc ${.OBJDIR}/${FRAMEWORK}.framework ${SYSROOT_DIR}/System/Library/Frameworks

.include <minkar.framework.mk>
