/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Two members of Virtualization's Swift API that UTM imports from the
 * framework itself (~/iina-utm-libs-importados.tsv), written in
 * Objective-C with Swift's calling convention (clang's swiftcall: self or
 * the metatype in the swift_context register, a thrown error in the
 * swift_error_result one) under their Swift symbol names:
 *
 * - VZEFIVariableStore.isSecureBootEnabled, a Bool getter. The store's
 *   file is the virtual machine's firmware's, which no machine here ever
 *   writes: a noisy stub that answers false.
 * - VZDiskImageStorageDeviceAttachment.init(diskImage:cachingMode:
 *   synchronizationMode:) throws, which takes a DiskImageKit.DiskImage.
 *   DiskImageKit is not part of this group: a noisy stub that throws
 *   Foundation's NSFeatureUnsupportedError (an NSError is a Swift Error
 *   box on this platform). The initializer's arguments are owned: the
 *   disk image is released.
 */

#import <Virtualization/Virtualization.h>
#import <Foundation/NSRaise.h>

__attribute__((visibility("hidden"))) extern NSError *_VZUnsupportedError(NSString *what);

__attribute__((swiftcall)) BOOL
_VZEFIVariableStoreIsSecureBootEnabled(__attribute__((swift_context)) void *store)
    __asm__("_$sSo18VZEFIVariableStoreC14VirtualizationE19isSecureBootEnabledSbvg");

__attribute__((swiftcall)) BOOL
_VZEFIVariableStoreIsSecureBootEnabled(__attribute__((swift_context)) void *store) {
    (void)store;
    NSUnimplementedFunction();
    return NO;
}

__attribute__((swiftcall)) void *
_VZDiskImageStorageDeviceAttachmentInitDiskImage(__attribute__((ns_consumed)) id diskImage,
                                                 NSInteger cachingMode, NSInteger synchronizationMode,
                                                 __attribute__((swift_context)) void *metatype,
                                                 __attribute__((swift_error_result)) void **error)
    __asm__("_$sSo34VZDiskImageStorageDeviceAttachmentC14VirtualizationE04diskB011cachingMode015synchronizationI0AB04DiskB3Kit0kB0C_So0ab7CachingI0VSo0ab15SynchronizationI0VtKcfC");

__attribute__((swiftcall)) void *
_VZDiskImageStorageDeviceAttachmentInitDiskImage(__attribute__((ns_consumed)) id diskImage,
                                                 NSInteger cachingMode, NSInteger synchronizationMode,
                                                 __attribute__((swift_context)) void *metatype,
                                                 __attribute__((swift_error_result)) void **error) {
    (void)diskImage; (void)cachingMode; (void)synchronizationMode; (void)metatype;
    NSUnimplementedFunction();
    *error = (__bridge_retained void *)_VZUnsupportedError(@"A disk image attachment from a DiskImageKit image");
    return NULL;
}
