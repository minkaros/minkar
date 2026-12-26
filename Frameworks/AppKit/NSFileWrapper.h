/* Copyright (c) 2007 Dirk Theisen

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <Foundation/Foundation.h>

@class NSImage, NSURL, NSError;

/* Minkar: how a wrapper reads and writes its file (API 10.6). One bit
   each, in the order the documentation lists them.
   MINKAR-INTERFACE-UNSOURCED: the documentation read for this (from memory,
   the clean room has no network) gives the names, not checked against
   their numbers. */
typedef NS_OPTIONS(NSUInteger, NSFileWrapperReadingOptions) {
    NSFileWrapperReadingImmediate = 1 << 0,
    NSFileWrapperReadingWithoutMapping = 1 << 1,
};

typedef NS_OPTIONS(NSUInteger, NSFileWrapperWritingOptions) {
    NSFileWrapperWritingAtomic = 1 << 0,
    NSFileWrapperWritingWithNameUpdating = 1 << 1,
};

@interface NSFileWrapper : NSObject {
  @protected
    NSString *_path;
    NSMutableDictionary *_fileAttributes;
    NSString *_filename;
    NSString *_preferredFilename;
    NSImage *_icon;
}

- (id)initDirectoryWithFileWrappers:(NSDictionary *)docs;
// Designated initializer. Inits new directory type instances.

- (id)initRegularFileWithContents:(NSData *)data;
// Designated initializer. Inits new regular file type instances.

- (id)initSymbolicLinkWithDestination:(NSString *)path;
// Designated initializer. Inits new symbolic link type instances.

- (id)initWithPath:(NSString *)path;
// Designated initializer.

/* Minkar: the file, directory or symbolic link at a file URL; nil, and
   an error, when there is nothing there to read or url is nil. */
- (instancetype)initWithURL:(NSURL *)url options:(NSFileWrapperReadingOptions)options error:(NSError **)outError;

@property (readonly, strong) NSDictionary *fileWrappers;
- (NSString *)addFileWrapper:(NSFileWrapper *)wrapper;
/* A regular file wrapper of data, named fileName, added to this one, which
   must be a directory wrapper (any other raises
   NSInternalInconsistencyException); returns its key among the wrappers. */
- (NSString *)addRegularFileWithContents:(NSData *)data preferredFilename:(NSString *)fileName;

@property (copy) NSString *filename;
- (void)setFilename:(NSString *)filename;

@property (copy) NSString *preferredFilename;
- (void)setPreferredFilename:(NSString *)filename;

- (void)setFileAttributes:(NSDictionary *)attributes;
@property (strong) NSDictionary *fileAttributes;

@property (readonly, getter=isRegularFile) BOOL regularFile;
@property (readonly, getter=isDirectory) BOOL directory;
@property (readonly, getter=isSymbolicLink) BOOL symbolicLink;

@property (readonly, strong) NSData *regularFileContents;
@property (readonly, strong) NSString *symbolicLinkDestination;

@property (strong) NSImage *icon;
- (void)setIcon:(NSImage *)anImage;

// Write instace to disk at path. if directory type, this method is recursive
// if flag is YES, the wrapper will be updated with the name used in writing the file
- (BOOL)writeToFile:(NSString *)path
         atomically:(BOOL)atomicFlag
    updateFilenames:(BOOL)updateFilenamesFlag;

/* Minkar: writes the wrapper, and a directory's wrappers inside it, at a
   file URL; NO and an error when it cannot. Whatever was at url is
   replaced only once the new contents are written. */
- (BOOL)writeToURL:(NSURL *)url options:(NSFileWrapperWritingOptions)options originalContentsURL:(NSURL *)originalContentsURL error:(NSError **)outError;

- (BOOL)needsToBeUpdatedFromPath:(NSString *)path;
- (BOOL)updateFromPath:(NSString *)path;

@end
