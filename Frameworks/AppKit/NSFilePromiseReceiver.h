/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * NSFilePromiseReceiver, after AppKit's documentation of the class: the
 * receiving side of a file promise (NSFilePromiseProvider), read from a
 * drag's pasteboard.
 */

#import <Foundation/NSObject.h>
#import <AppKit/NSPasteboard.h>

#import <Foundation/NSArray.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSString.h>

@class NSError, NSOperationQueue, NSURL;

NS_ASSUME_NONNULL_BEGIN

@interface NSFilePromiseReceiver : NSObject <NSPasteboardReading> {
    NSArray *_fileTypes;
    NSArray *_fileNames;
}

@property (class, readonly, copy) NSArray<NSString *> *readableDraggedTypes;
@property (readonly, copy) NSArray<NSString *> *fileTypes;
@property (readonly, copy) NSArray<NSString *> *fileNames;

- (void)receivePromisedFilesAtDestination:(NSURL *)destinationDir options:(NSDictionary *)options operationQueue:(NSOperationQueue *)operationQueue reader:(void (^)(NSURL *fileURL, NSError *_Nullable errorOrNil))reader;

@end

NS_ASSUME_NONNULL_END
