MK_WERROR = no
MK_OBJC_RUNTIME = no
CXXSTD = gnu++14

FRAMEWORK = Foundation
FMWK_VERSION = C
INFO_PLIST = Info.plist
RESOURCES_DIRS = English.lproj
RESOURCES_FILES != cd ${.CURDIR}; echo NSCharacterSet/*.bitmap NSScript/Suites/*.plist
_ALL_HEADERS != cd ${.CURDIR}; echo Headers/Foundation/* Headers/*.h \
	platform_posix/NSSocket_bsd.h
# Not part of the public API: under PrivateHeaders, where <Foundation/...> finds
# them inside the tree and the published SDK does not have them.
PRIVATE_HEADERS = \
	Headers/Foundation/CFSSLHandler.h \
	Headers/Foundation/CFUID.h \
	Headers/Foundation/NSAtomicCompareAndSwap.h \
	Headers/Foundation/NSAutoreleasePool-private.h \
	Headers/Foundation/NSCFTypeID.h \
	Headers/Foundation/NSConcreteDirectoryEnumerator.h \
	Headers/Foundation/NSConstObject.h \
	Headers/Foundation/NSDate_timeInterval.h \
	Headers/Foundation/NSDelayedPerform.h \
	Headers/Foundation/NSDictionary_mapTable.h \
	Headers/Foundation/NSEnumerator_dictionaryKeys.h \
	Headers/Foundation/NSEnumerator_dictionaryObjects.h \
	Headers/Foundation/NSEnumerator_set.h \
	Headers/Foundation/NSInlineSetTable.h \
	Headers/Foundation/NSInputSource.h \
	Headers/Foundation/NSInputStream_data.h \
	Headers/Foundation/NSInputStream_file.h \
	Headers/Foundation/NSMessagePort.h \
	Headers/Foundation/NSMutableDictionary_mapTable.h \
	Headers/Foundation/NSMutableSet_concrete.h \
	Headers/Foundation/NSMutableString_proxyToMutableAttributedString.h \
	Headers/Foundation/NSNotificationAndModes.h \
	Headers/Foundation/NSNotificationObserver.h \
	Headers/Foundation/NSNotificationQueue-Private.h \
	Headers/Foundation/NSNotification_concrete.h \
	Headers/Foundation/NSObjectToObservers.h \
	Headers/Foundation/NSOrderedPerform.h \
	Headers/Foundation/NSOutputStream_buffer.h \
	Headers/Foundation/NSOutputStream_data.h \
	Headers/Foundation/NSOutputStream_file.h \
	Headers/Foundation/NSPersistantDomain.h \
	Headers/Foundation/NSPlatform.h \
	Headers/Foundation/NSPlatform_darwin.h \
	Headers/Foundation/NSPlatform_posix.h \
	Headers/Foundation/NSPropertyListReader.h \
	Headers/Foundation/NSRaise.h \
	Headers/Foundation/NSRaiseException.h \
	Headers/Foundation/NSRunLoop-InputSource.h \
	Headers/Foundation/NSScanner_concrete.h \
	Headers/Foundation/NSSelectInputSource.h \
	Headers/Foundation/NSSelectSet.h \
	Headers/Foundation/NSSet_concrete.h \
	Headers/Foundation/NSSet_placeholder.h \
	Headers/Foundation/NSSocket.h \
	platform_posix/NSSocket_bsd.h \
	Headers/Foundation/NSSpellEngine.h \
	Headers/Foundation/NSStringFileIO.h \
	Headers/Foundation/NSStringFormatter.h \
	Headers/Foundation/NSStringHashing.h \
	Headers/Foundation/NSStringSymbol.h \
	Headers/Foundation/NSStringUTF8.h \
	Headers/Foundation/NSStringsFileParser.h \
	Headers/Foundation/NSSynchronization.h \
	Headers/Foundation/NSThread-Private.h \
	Headers/Foundation/NSTimeZoneTransition.h \
	Headers/Foundation/NSTimeZoneType.h \
	Headers/Foundation/NSTimeZone_absolute.h \
	Headers/Foundation/NSTimer_block.h \
	Headers/Foundation/NSTimer_concrete.h \
	Headers/Foundation/NSTimer_invocation.h \
	Headers/Foundation/NSTimer_targetAction.h \
	Headers/Foundation/NSUndoGroup.h \
	Headers/Foundation/NSUnicodeCaseMapping.h \
	Headers/Foundation/NSZombieObject.h \
	Headers/bonjour.h \
	Headers/Foundation/debugHelpers.h \
	Headers/forwarding.h \
	Headers/objc_forward_ffi.h
HEADERS := ${_ALL_HEADERS}
.for hdr in ${PRIVATE_HEADERS}
HEADERS := ${HEADERS:N${hdr}}
.endfor
SLF = /System/Library/Frameworks
INSTALL_NAME_DIR = ${SLF}/${FRAMEWORK}.framework/Versions/${FMWK_VERSION}

SRCS = 	NSFormatter.m \
	NSModernFormatters.m \
	NSObject/NSInvocationCall-x86_64.s \
	NSDictionary/NSEnumerator_dictionaryObjects.m \
	NSDictionary/NSMutableDictionary.m \
	NSDictionary/NSEnumerator_dictionaryKeys.m \
	NSDictionary/NSDictionary.m \
	NSDictionary/NSMutableDictionary_mapTable.m \
	NSDictionary/NSDictionary_mapTable.m \
	NSArchiver.m \
	NSAssertionHandler.m \
	NSTimeZone/NSTimeZone.m \
	NSTimeZone/NSTimeZone_absolute.m \
	NSTimeZone/NSTimeZoneTransition.m \
	NSTimeZone/NSTimeZoneType.m \
	NSStream/NSOutputStream_socket.m \
	NSStream/NSFileHandle_stream.m \
	NSStream/NSFileHandle.m \
	NSStream/NSSocket.m \
	NSStream/CFSSLHandler.m \
	NSStream/NSInputStream.m \
	NSStream/NSOutputStream_buffer.m \
	NSStream/NSOutputStream_data.m \
	NSStream/NSOutputStream_file.m \
	NSStream/NSSelectSet.m \
	NSStream/NSOutputStream.m \
	NSStream/NSStream.m \
	NSStream/NSInputStream_socket.m \
	NSStream/NSInputStream_file.m \
	NSStream/NSSelectInputSource.m \
	NSStream/NSInputStream_data.m \
	NSGarbageCollector.m \
	NSScanner/NSScanner.m \
	NSAppleEvent/NSAppleEventDescriptor.m \
	NSAppleEvent/NSAppleEventManager.m \
	NSAppleEvent/NSAppleScript.m \
	NSAppleEvent/NSScriptCommand.m \
	NSScanner/NSScanner_concrete.m \
	NSNotificationCenter/NSNotificationCenter.m \
	NSNotificationCenter/NSObjectToObservers.m \
	NSNotificationCenter/NSNotificationObserver.m \
	NSInvocation.m \
	NSIndexPath.m \
	NSScript/NSScriptWhoseTests.m \
	NSScript/NSScriptClassDescription.m \
	NSScript/NSScriptCommandDescription.m \
	NSScript/NSScriptSuiteRegistry.m \
	NSScript/NSScriptDefinitionReader.m \
	NSScript/NSScriptCoercionHandler.m \
	NSScript/NSScriptKeyValueCoding.m \
	NSScript/NSScriptObjectSpecifiers.m \
	NSScript/NSScriptStandardSuiteCommands.m \
	NSEnumerator.m \
	NSException/debugHelpers.m \
	NSException/NSException.m \
	NSException/NSRaise.m \
	NSStringsFileFormat/NSStringsFileParser.m \
	NSNetService/bonjour.m \
	NSNetService/NSNetServices.m \
	NSDebug.m \
	NSSortDescriptor.m \
	NSRange.m \
	NSConcreteDirectoryEnumerator.m \
	NSPointerArray.m \
	NSUndoManager/NSUndoManager.m \
	NSUndoManager/NSUndoGroup.m \
	NSError.m \
	NSKeyedArchiving/NSKeyedUnarchiver.m \
	NSKeyedArchiving/NSKeyedArchiver.m \
	NSSpellServer.m \
	NSPipe.m \
	NSByteOrder.m \
	NSNumberFormatter.m \
	NSHashTable.m \
	NSUUID.m \
	NSSubscripting.m \
	NSCollectionBlocks.m \
	NSRegularExpression.m \
	NSDataDetector.m \
	NSJSONSerialization.m \
	NSCache.m \
	NSConstantLiterals.m \
	NSSecureCodingSupport.m \
	NSProgress.m \
	NSDirectoryEnumerator.m \
	NSProcessInfo.m \
	NSBackgroundActivityScheduler.m \
	NSUserActivity.m \
	NSURL/NSURLFileTypeMappings.m \
	NSData/NSData.m \
	NSData/NSDataBase64.m \
	NSData/NSData_mapped.m \
	NSData/NSData_concrete.m \
	NSData/NSMutableData.m \
	NSData/NSMutableData_concrete.m \
	NSUnarchiver.m \
	NSURL/NSURLCredential.m \
	NSURL/NSHTTPURLResponse.m \
	NSURL/NSURLAuthenticationChallenge.m \
	NSURL/NSMutableURLRequest.m \
	NSURL/NSURLCredentialStorage.m \
	NSURL/NSURLDownload.m \
	NSURL/NSURLError.m \
	NSURL/NSURL.m \
	NSURL/NSURLEncodingInvalidCharacters.m \
	NSURL/NSURLResources.m \
	NSURL/NSURLComponents.m \
	NSURL/NSURLRequest.m \
	NSURL/NSURLSession.m \
	NSExtensionMain.m \
	NSXPCConnection/NSXPCConnection.m \
	NSURL/NSURLHandle.m \
	NSURL/NSURLProtectionSpace.m \
	NSURL/NSURLConnectionState.m \
	NSURL/NSURLConnection.m \
	NSURL/NSURLResponse.m \
	NSURL/NSURLCache.m \
	NSURL/NSURLProtocol_http.m \
	NSURL/NSURLProtocol_session.m \
	NSURL/NSCachedURLResponse.m \
	NSURL/NSURLProtocol.m \
	xml/NSXMLDocument.m \
	xml/NSXMLParser.m \
	xml/NSXMLNode.m \
	xml/NSXMLDTD.m \
	xml/NSXMLDTDNode.m \
	xml/NSXMLElement.m \
	NSKeyValueCoding/NSDictionary+KVC.m \
	NSKeyValueCoding/NSKVCMutableArray.m \
	NSKeyValueCoding/NSKVCCollectionProxy.m \
	NSKeyValueCoding/NSKVOInfoPerObject.m \
	NSKeyValueCoding/NSString+KVCAdditions.m \
	NSKeyValueCoding/NSKeyValueCoding.m \
	NSKeyValueCoding/NSKeyValueObserving.m \
	NSKeyValueCoding/NSKeyObserver.m \
	NSKeyValueCoding/NSArray+KVC.m \
	NSKeyValueCoding/NSSet+KVC.m \
	NSKeyValueCoding/NSKeyPathObserver.m \
	NSPointerFunctions.m \
	NSOrthography.m \
	NSString/NSCFString.m \
	NSString/NSStringCFBridging.m \
	NSCFCharacterSet.m \
	NSCFCollections.m \
	NSCFData.m \
	NSCFNumber.m \
	NSCFType.m \
	NSCFError.m \
	NSCFURL.m \
	NSString/NSDarwinString.m \
	NSString/NSStringUTF8.m \
	NSString/NSString_placeholder.m \
	NSString/NSMutableString.m \
	NSString/NSString_unicode.m \
	NSString/NSPathUtilities.m \
	NSString/NSString_nextstep.m \
	NSString/unibuffer.m \
	NSString/NSString_win1252.m \
	NSString/NSString_nextstepCString.m \
	NSString/NSUnicodeCaseMapping.m \
	NSString/NSString.m \
	NSString/NSStringSymbol.m \
	NSString/NSStringFormatter.m \
	NSString/NSConstantString-Impl.m \
	NSString/NSConstantString_tiny-Impl.m \
	NSString/NSMutableString_unicodePtr.m \
	NSString/NSString_isoLatin1.m \
	NSString/NSString_macOSRoman.m \
	NSString/NSString_unicodePtr.m \
	NSString/NSString_cString.m \
	NSString/NSStringFileIO.m \
	NSString/NSStringEncoder.m \
	NSString/NSStringUnicodeEncodings.m \
	NSString/NSStringModern.m \
	NSString/NSString_isoLatin2.m \
	NSSpellEngine.m \
	NSConnection/NSConnection.m \
	NSConnection/NSDistantObject.m \
	NSConnection/NSSocketPort.m \
	NSConnection/NSPortCoder.m \
	NSConnection/NSProtocolChecker.m \
	NSConnection/NSPortMessage.m \
	NSConnection/NSMessagePort.m \
	NSConnection/NSPort.m \
	NSConnection/NSMachPort.m \
	NSNull.m \
	NSHTTPCookie/NSHTTPCookieStorage.m \
	NSHTTPCookie/NSHTTPCookie.m \
	NSLocale.m \
	NSNotificationQueue/NSNotificationQueue.m \
	NSNotificationQueue/NSNotificationAndModes.m \
	NSMapTable.m \
	NSAutoreleasePool/NSAutoreleasePool.m \
	NSValueTransformer/NSValueTransformer_IsNotNil.m \
	NSValueTransformer/NSValueTransformer.m \
	NSValueTransformer/NSValueTransformer_IsNil.m \
	NSValueTransformer/NSValueTransformer_KeyedUnarchiveFromData.m \
	NSValueTransformer/NSValueTransformer_UnarchiveFromData.m \
	NSValueTransformer/NSValueTransformer_NegateBoolean.m \
	NSArray/NSArray_placeholder.m \
	NSArray/NSEnumerator_array.m \
	NSArray/NSMutableArray_concrete.m \
	NSArray/NSArray_concrete.m \
	NSArray/NSMutableArray.m \
	NSArray/NSEnumerator_arrayReverse.m \
	NSArray/NSArray.m \
	NSThread/NSThread.m \
	NSOperation/NSOperationQueue.m \
	NSOperation/NSOperation.m \
	NSObjCRuntime.m \
	NSDistributedNotificationCenter.m \
	NSMethodSignature.m \
	NSPredicate/NSExpression_variable.m \
	NSPredicate/NSCompoundPredicate.m \
	NSPredicate/NSExpression_operator.m \
	NSPredicate/NSExpression_constant.m \
	NSPredicate/NSExpression_array.m \
	NSPredicate/NSPredicate_BOOL.m \
	NSPredicate/NSExpression_keypath.m \
	NSPredicate/NSExpression_assignment.m \
	NSPredicate/NSExpression_function.m \
	NSPredicate/NSPredicate.m \
	NSPredicate/NSPredicateArchiving.m \
	NSPredicate/NSComparisonPredicate.m \
	NSPredicate/NSExpression.m \
	NSPredicate/NSExpression_self.m \
	NSCoder.m \
	NSUserDefaults/NSUserDefaults.m \
	NSUserDefaults/NSPersistantDomain.m \
	NSIndexSet/NSMutableIndexSet.m \
	NSIndexSet/NSIndexSet.m \
	NSCharacterSet/NSMutableCharacterSet_bitmap.m \
	NSCharacterSet/NSCharacterSet_range.m \
	NSCharacterSet/NSCharacterSet_string.m \
	NSCharacterSet/NSCharacterSet_bitmap.m \
	NSCharacterSet/NSCharacterSet_rangeInverted.m \
	NSCharacterSet/NSCharacterSet.m \
	NSCharacterSet/NSMutableCharacterSet.m \
	NSProxy.m \
	NSGeometry.m \
	NSLock/NSRecursiveLock.m \
	NSLock/NSConditionLock.m \
	NSLock/NSCondition.m \
	NSLock/NSLock.m \
	NSLock/NSSynchronization.m \
	NSTextCheckingResult.m \
	NSValue/NSValue.m \
	NSValue/NSValue_placeholder.m \
	NSValue/NSValue_nonRetainedObject.m \
	NSValue/NSValue_concrete.m \
	NSValue/NSValue_pointer.m \
	NSPortNameServer/NSMessagePortNameServer.m \
	NSPortNameServer/NSPortNameServer.m \
	NSPortNameServer/NSMachBootstrapServer.m \
	NSPortNameServer/NSSocketPortNameServer.m \
	NSDecimal/NSDecimal.m \
	NSDecimal/NSDecimalNumber.m \
	NSDecimal/NSDecimalNumberPlaceholder.m \
	NSNumber/NSNumber_unsignedInt.m \
	NSNumber/NSNumber_unsignedShort.m \
	NSNumber/NSNumber_unsignedLong.m \
	NSNumber/NSNumber_char.m \
	NSNumber/NSNumber_longLong.m \
	NSNumber/NSNumber_int.m \
	NSNumber/NSNumber_CF.m \
	NSNumber/NSNumber.m \
	NSNumber/NSNumber_float.m \
	NSNumber/NSNumber_short.m \
	NSNumber/NSNumber_unsignedLongLong.m \
	NSNumber/NSNumber_placeholder.m \
	NSNumber/NSNumber_BOOL.m \
	NSNumber/NSNumber_double.m \
	NSNumber/NSNumber_unsignedChar.m \
	NSNumber/NSNumber_long.m \
	NSTimer/NSTimer_targetAction.m \
	NSTimer/NSTimer_concrete.m \
	NSTimer/NSTimer_invocation.m \
	NSTimer/NSTimer.m \
	NSTimer/NSTimer_block.m \
	NSClassDescription.m \
	NSTask.m \
	NSUserScriptTask.m \
	NSFileHandleErrors.m \
	NSSet/NSSet_placeholder.m \
	NSSet/NSMutableSet_concrete.m \
	NSSet/NSSet_concrete.m \
	NSSet/NSEnumerator_set.m \
	NSSet/NSCountedSet.m \
	NSSet/NSInlineSetTable.m \
	NSSet/NSMutableSet.m \
	NSSet/NSSet.m \
	NSAttributedString/NSRangeEntries.m \
	NSAttributedString/NSAttributedString_manyAttributes.m \
	NSAttributedString/NSMutableAttributedString_concrete.m \
	NSAttributedString/NSAttributedString_nilAttributes.m \
	NSAttributedString/NSAttributedString.m \
	NSAttributedString/NSAttributedString_placeholder.m \
	NSAttributedString/NSAttributedString_oneAttribute.m \
	NSAttributedString/NSMutableString_proxyToMutableAttributedString.m \
	NSAttributedString/NSMutableAttributedString.m \
	NSAttributedString/NSAttributedString_markdown.m \
	NSObject/NSObject.m \
	NSObject/NSObject+SwiftBridging.m \
	NSObject/objc_size_alignment.m \
	NSObject/NSZombieObject.m \
	NSDistributedLock.m \
	NSMetadata/NSMetadata.m \
	NSUserNotification/NSUserNotification.m \
	NotificationCenterUser.c \
	NSUserNotification/NCPermission.c \
	DistributedNotificationsUser.c \
	NSPlatform.m \
	NSPropertyList/NSOldXMLAttribute.m \
	NSPropertyList/NSOldXMLElement.m \
	NSPropertyList/NSPropertyListReader_binary1.m \
	NSPropertyList/NSOldXMLReader.m \
	NSPropertyList/CFUID.m \
	NSPropertyList/NSPropertyListWriter_xml1.m \
	NSPropertyList/NSPropertyListWriter_binary1.m \
	NSPropertyList/NSPropertyList.m \
	NSPropertyList/NSPropertyListWriter_vintage.m \
	NSPropertyList/NSOldXMLDocument.m \
	NSPropertyList/NSPropertyListReader.m \
	NSPropertyList/NSPropertyListReader_xml1.m \
	NSPropertyList/NSPropertyListReader_vintage.m \
	NSHost.m \
	NSBundle.m \
	NSRunLoop/NSRunLoop.m \
	NSRunLoop/NSInputSource.m \
	NSRunLoop/NSOrderedPerform.m \
	NSRunLoop/NSDelayedPerform.m \
	NSFileManager.m \
	NSFileVersion.m \
	NSFileCoordinator.m \
	NSAffineTransform.m \
	NSNotification/NSNotification_concrete.m \
	NSNotification/NSNotification.m \
	NSZone/NSVirtualMemory.m \
	NSZone/NSZone.m \
	NSDate/NSCalendar.m \
	NSDate/NSDate_timeInterval.m \
	NSDate/NSCalendarDate.m \
	NSDate/NSDate.m \
	NSDate/NSDateComponents.m \
	NSDate/NSDateFormatter.m \
	NSDate/NSDateInterval.m \
	NSOrderedSet.m \
	NSOrderedCollectionDifference.m \
	NSUnit.m \
	NSMeasurement.m \
	NSPersonNameComponents.m \
	NSLinguisticTagger.m \
	NSISO8601DateFormatter.m \
	NSItemProvider.m \
	NSMeasurementFormatter.m \
	platform_darwin/DarwinMemoryFunctions.m \
	platform_darwin/NSPlatform_darwin.m \
	platform_darwin/NSString_defaultEncoding_darwin.m \
	platform_darwin/libmain.m \
	platform_posix/NSCondition_posix.m \
	platform_posix/NSConditionLock_posix.m \
	platform_posix/NSConstantString.m \
	platform_posix/NSFileHandle_posix.m \
	platform_posix/NSFileManager_posix.m \
	platform_posix/NSLocale_posix.m \
	platform_posix/NSLock_posix.m \
	platform_posix/NSMemoryFunctions_posix.m \
	platform_posix/NSPersistantDomain_posix.m \
	platform_posix/NSPipe_posix.m \
	platform_posix/NSPlatform_posix.m \
	platform_posix/NSRecursiveLock_posix.m \
	platform_posix/NSSelectSet_bsd.m \
	platform_posix/NSSocket_bsd.m \
	platform_posix/NSSocketPort_posix.m \
	platform_posix/NSTask_posix.m \
	platform_posix/NSTimeZone_posix.m \
	NSObject/forwarding.m

# FIXME: we should build with HAVE_FFI=1
CFLAGS = -O2 -DAPPLE_RUNTIME_4 -DDARWIN -DNULL=0 -DTARGET_OS_IOSMAC=0 \
	-DPLATFORM_IS_POSIX -DPLATFORM_USES_BSD_SOCKETS -DNSBUILDINGFOUNDATION \
        -DTOLL_FREE_BRIDGING \
	--sysroot=${MINKAR_SDKROOT} -Wno-implicit-function-declaration \
	-Wno-nullability-completeness \
	-I${MINKAR_SDKROOT}/usr/local/include/kernel -I${.CURDIR}/Headers \
	-I${.CURDIR:H} -I${ROOT_SOURCE_DIR}/Libraries/objc4 \
	-I${ROOT_SOURCE_DIR}/Libraries/Libsystem/libsystem_info/lookup.subproj \
        -I${ROOT_SOURCE_DIR}/Libraries/Libsystem/liblaunch

CXXFLAGS = -DTARGET_OS_BRIDGE=0 ${CFLAGS:N*-std=*}
ACFLAGS = -mmacos-version-min=${MACOS_VERSION_MIN}

# We need to link this manually to avoid chicken & egg issue with ld wanting
# to link against Foundation and libobjc :)
# Foundation re-exports libobjc and CoreFoundation, as the reference
# system's does: a program linked with Foundation alone finds CF's
# symbols (@"..." needs __CFConstantStringClassReference).
# And libswiftFoundation (libswiftFoundation.tbd): binaries built against
# a later SDK look up Foundation's Swift API in Foundation.
# Cocotron's NSNumber and NSStream define CoreFoundation's constants for
# themselves (NSNumber objects for kCFNumberNaN...). Foundation uses its
# own inside, but must not export them: those names belong to
# CoreFoundation. (The booleans are CF's own: __NSCFBoolean.)
CF_CONSTANTS_KEPT_PRIVATE = _kCFNumberNaN \
	_kCFNumberPositiveInfinity _kCFNumberNegativeInfinity \
	_kCFStreamPropertySSLSettings

# Classes that moved down to CoreServices (reexported-symbols.txt): a
# binary built against a later SDK binds NSUserActivity to CoreServices,
# an earlier one (Firefox) to Foundation, so Foundation re-exports it.
LDFLAGS = --sysroot=${MINKAR_SDKROOT} -Wl,-current_version,1677.104.0 \
	-Wl,-compatibility_version,300.0.0 -Xlinker -reexport-lobjc \
	-F${MINKAR_SDKROOT}/System/Library/Frameworks \
	-Wl,-reexport_framework,CoreFoundation -framework CoreServices \
	-Wl,-reexport_library,${.CURDIR}/libswiftFoundation.tbd \
	-Wl,-reexported_symbols_list,${.CURDIR}/reexported-symbols.txt \
	-lSystem -licucore -lcompression \
	${CF_CONSTANTS_KEPT_PRIVATE:S/^/-Wl,-unexported_symbol,/}

.for file in NSProcessInfo NSStringsFileParser NSData NSNumberFormatter
CFLAGS.${file}.o = -I${.CURDIR}/NSString
.endfor
CFLAGS.NSAutoreleasePool.o = -I${ROOT_SOURCE_DIR}/Libraries/objc4
# New classes are written with ARC; the rest of Foundation is not.
CFLAGS.NSUUID.m = -fobjc-arc
CFLAGS.NSPredicateArchiving.m = -fobjc-arc
CFLAGS.NSScriptClassDescription.m = -fobjc-arc
CFLAGS.NSScriptCommandDescription.m = -fobjc-arc
CFLAGS.NSScriptSuiteRegistry.m = -fobjc-arc
CFLAGS.NSScriptDefinitionReader.m = -fobjc-arc
CFLAGS.NSScriptCoercionHandler.m = -fobjc-arc
CFLAGS.NSScriptObjectSpecifiers.m = -fobjc-arc
CFLAGS.NSScriptStandardSuiteCommands.m = -fobjc-arc
CFLAGS.NSFileCoordinator.m = -fobjc-arc
CFLAGS.NSUserActivity.m = -fobjc-arc
CFLAGS.NSURLFileTypeMappings.m = -fobjc-arc
CFLAGS.NSMachPort.m = -fobjc-arc
CFLAGS.NSMachBootstrapServer.m = -fobjc-arc
CFLAGS.NSPortCoder.m = -fobjc-arc
CFLAGS.NSDistantObject.m = -fobjc-arc
CFLAGS.NSConnection.m = -fobjc-arc
CFLAGS.NSSubscripting.m = -fobjc-arc
CFLAGS.NSCollectionBlocks.m = -fobjc-arc
CFLAGS.NSUserNotification.m = -fobjc-arc -I${.OBJDIR} -I${.CURDIR}/NSUserNotification \
	-I${ROOT_SOURCE_DIR}/CoreServices/permissionsd
CFLAGS.NSJSONSerialization.m = -fobjc-arc
CFLAGS.NSCache.m = -fobjc-arc
CFLAGS.NSProgress.m = -fobjc-arc
CFLAGS.NSOperation.m = -fobjc-arc
CFLAGS.NSDataBase64.m = -fobjc-arc
CFLAGS.NSFileHandleErrors.m = -fobjc-arc
CFLAGS.NSURLResources.m = -fobjc-arc
CFLAGS.NSURLComponents.m = -fobjc-arc
# ICU's IDNA conversion (uidna_nameToASCII), by its plain name as
# libicucore exports it.
CFLAGS.NSURLEncodingInvalidCharacters.m = -DU_DISABLE_RENAMING=1 \
	-I${ROOT_SOURCE_DIR}/Libraries/ICU/source/common \
	-I${ROOT_SOURCE_DIR}/Libraries/ICU/source/i18n
CFLAGS.NSDateInterval.m = -fobjc-arc
CFLAGS.NSOrderedSet.m = -fobjc-arc
CFLAGS.NSOrderedCollectionDifference.m = -fobjc-arc
CFLAGS.NSUnit.m = -fobjc-arc
CFLAGS.NSMeasurement.m = -fobjc-arc
CFLAGS.NSPersonNameComponents.m = -fobjc-arc
CFLAGS.NSLinguisticTagger.m = -fobjc-arc
CFLAGS.NSISO8601DateFormatter.m = -fobjc-arc
CFLAGS.NSItemProvider.m = -fobjc-arc
CFLAGS.NSMeasurementFormatter.m = -fobjc-arc
CFLAGS.NSModernFormatters.m = -fobjc-arc -DU_DISABLE_RENAMING=1 \
	-I${ROOT_SOURCE_DIR}/Libraries/ICU/source/common \
	-I${ROOT_SOURCE_DIR}/Libraries/ICU/source/i18n
CFLAGS.NSHTTPCookie.m = -fobjc-arc
CFLAGS.NSHTTPCookieStorage.m = -fobjc-arc
CFLAGS.NSXPCConnection.m = -fobjc-arc -DOS_OBJECT_USE_OBJC=0
CFLAGS.NSURLSession.m = -fobjc-arc -I${ROOT_SOURCE_DIR}/BSD/usr.bin/curl/include
CFLAGS.NSOperationQueue.m = -fobjc-arc
CFLAGS.NSStringModern.m = -fobjc-arc -DU_DISABLE_RENAMING=1 \
	-I${ROOT_SOURCE_DIR}/Libraries/ICU/source/common \
	-I${ROOT_SOURCE_DIR}/Libraries/ICU/source/i18n
# ICU's time zone data version (+[NSTimeZone timeZoneDataVersion]).
CFLAGS.NSTimeZone.m = -DU_DISABLE_RENAMING=1 \
	-I${ROOT_SOURCE_DIR}/Libraries/ICU/source/common \
	-I${ROOT_SOURCE_DIR}/Libraries/ICU/source/i18n
# ICU's regular expressions, by their plain names as libicucore exports them.
CFLAGS.NSDataDetector.m = -fobjc-arc
CFLAGS.NSRegularExpression.m = -fobjc-arc -DU_DISABLE_RENAMING=1 \
	-I${ROOT_SOURCE_DIR}/Libraries/ICU/source/common \
	-I${ROOT_SOURCE_DIR}/Libraries/ICU/source/i18n
CFLAGS.forwarding.o = -I${ROOT_SOURCE_DIR}/Libraries/objc4 \
	-I${MINKAR_SDKROOT}${SLF}/System.framework/Versions/B/PrivateHeaders \
        -include${.CURDIR:H}/CoreFoundation/ForFoundationOnly.h
SUBDIR =

# The client side of notificationd's MIG interface (NSUserNotificationCenter).
CLEANFILES += NotificationCenterUser.c NotificationCenterUser.h
NotificationCenterUser.c NotificationCenterUser.h: ${.CURDIR}/NSUserNotification/NotificationCenter.defs
	${MIG} -cc ${CC} -novouchers -mmacos-version-min=${MACOS_VERSION_MIN} \
	    -isysroot ${MINKAR_SDKROOT} -I${.CURDIR}/NSUserNotification \
	    -user NotificationCenterUser.c -header NotificationCenterUser.h \
	    -server /dev/null -sheader /dev/null ${.ALLSRC}
NSUserNotification.o NotificationCenterUser.o: NotificationCenterUser.h
CFLAGS.NotificationCenterUser.c = -I${.CURDIR}/NSUserNotification -fvisibility=hidden
# Asking permissionsd (ADR 0010): its messages are CoreServices'.
CFLAGS.NCPermission.c = -I${ROOT_SOURCE_DIR}/CoreServices/permissionsd -fvisibility=hidden

# The client side of distnoted's MIG interface (NSDistributedNotificationCenter).
CLEANFILES += DistributedNotificationsUser.c DistributedNotificationsUser.h
DistributedNotificationsUser.c DistributedNotificationsUser.h: ${.CURDIR}/NSNotificationCenter/DistributedNotifications.defs
	${MIG} -cc ${CC} -novouchers -mmacos-version-min=${MACOS_VERSION_MIN} \
	    -isysroot ${MINKAR_SDKROOT} -I${.CURDIR}/NSNotificationCenter \
	    -user DistributedNotificationsUser.c -header DistributedNotificationsUser.h \
	    -server /dev/null -sheader /dev/null ${.ALLSRC}
NSDistributedNotificationCenter.o DistributedNotificationsUser.o: DistributedNotificationsUser.h
CFLAGS.DistributedNotificationsUser.c = -I${.CURDIR}/NSNotificationCenter -fvisibility=hidden
CFLAGS.NSDistributedNotificationCenter.m = -fobjc-arc -I${.OBJDIR} -I${.CURDIR}/NSNotificationCenter

fmwk-install-hook:
.for dir in ${MINKAR_SDKROOT}/System/Library/Frameworks/ ${SYSROOT_DIR}/System/Library/Frameworks/
	mkdir -p ${dir}
	rsync -rlc ${.OBJDIR}/${FRAMEWORK}.framework ${dir}
.endfor
	if [ ! -e ${MINKAR_SDKROOT}/usr/lib/swift/libswiftFoundation.dylib ]; then \
		mkdir -p ${MINKAR_SDKROOT}/usr/lib/swift && \
		install -C -m 0644 ${.CURDIR}/libswiftFoundation.tbd ${MINKAR_SDKROOT}/usr/lib/swift/; \
	fi

.include <minkar.framework.mk>
