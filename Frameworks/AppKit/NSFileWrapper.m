/* Copyright (c) 2007 Dirk Theisen

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

// 01/08/2007 original - Dirk Theisen


#import "NSFileWrapper.h"
#import <Foundation/NSDebug.h>
#import <Foundation/Foundation.h>
#include <errno.h>
#include <fcntl.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <unistd.h>


@interface NSFileWrapperFile : NSFileWrapper {
	NSData* contentData;
}

@end

@interface NSFileWrapperDirectory : NSFileWrapper {
	NSMutableDictionary* contentDictionary;
}

@end

@interface NSFileWrapperLink : NSFileWrapper {	
	NSString* linkDestination;
}

@end

@implementation NSFileWrapper

+ (id) alloc
{
	static NSFileWrapper* sharedInstance = nil;
	if (!sharedInstance) sharedInstance = [super alloc];
	return sharedInstance;
}

- (BOOL) updateFromPath: (NSString*) path attributes: (NSDictionary*) attrs
{
    [_path release];
    _path = [path copy];
	_fileAttributes = [attrs retain];
	return attrs != nil;
}

- (BOOL) updateFromPath: (NSString*) path
{
	if ([self needsToBeUpdatedFromPath: path]) {
		[_fileAttributes release]; _fileAttributes = nil;
		NSDictionary* attrs = [[NSFileManager defaultManager] fileAttributesAtPath: path traverseLink: NO];
		return [self updateFromPath: path attributes: attrs];
	}
	return NO;
}

/**
 * Init an instance from the file, directory, or symbolic link at the given absolute path.<br /> 
 */
- (id) initWithPath: (NSString*)path
{
	NSAutoreleasePool* pool = [[NSAutoreleasePool alloc] init];
	NSFileManager* fm = [NSFileManager defaultManager];
	
	if (NSDebugEnabled) NSLog(@"NSFileWrapper", @"initWithPath: %@", path);
	NSDictionary* attrs = [[fm fileAttributesAtPath: path traverseLink: NO] retain];
	
	NSString* fileType = [attrs fileType];
	if ([fileType isEqualToString: NSFileTypeDirectory]) {
		self = [self initDirectoryWithFileWrappers: nil];
    } else if ([fileType isEqualToString: NSFileTypeRegular]) {
		self = [self initRegularFileWithContents: nil];
    } else if ([fileType isEqualToString: NSFileTypeSymbolicLink]) {
		self = [self initSymbolicLinkWithDestination: 
			nil];
    } else {
		self = nil; // should never happen
	}
	[self updateFromPath: path attributes: attrs];

	// Store the full path in filename, the specification is unclear in this point
	[self setFilename: [path lastPathComponent]];
	[self setPreferredFilename: [self filename]];
	
	[pool release];
	return self;
}

- (NSData*) regularFileContents
{
	[NSException raise: NSInternalInconsistencyException format: @"Try to access regular file content of something not regular file."];
	return nil;
}

- (NSString*) symbolicLinkDestination
{
	[NSException raise: NSInternalInconsistencyException format: @"Try to access symbolic link destination of something not a link wrapper."];
	return nil;
}


// Init and return an instance for a regular file type
- (id) initRegularFileWithContents: (NSData*) data
{
	return [[NSFileWrapperFile alloc] initRegularFileWithContents: data];
}

// Init and return an instance for a directory type
- (id) initDirectoryWithFileWrappers: (NSDictionary*) docs;
{	
	return [[NSFileWrapperDirectory alloc] initDirectoryWithFileWrappers: docs];
}

// Init and return an instance for a symbolic link type
- (id) initSymbolicLinkWithDestination: (NSString*) path
{
	return [[NSFileWrapperLink alloc] initSymbolicLinkWithDestination: path];
}

- (NSString *)filename
{
	return _filename;
}

- (void) setFilename: (NSString*) filename 
{
	if ([filename length]) {
		if (filename != _filename) {
			[_filename autorelease];
			_filename = [filename retain];
		}
		return;
	}	
	[NSException raise: NSInternalInconsistencyException format: @"-[NSFileWrapper setFilename:] filename may not be nil or empty."];
}

- (void) setIcon: (NSImage*) anImage
{
	// Do we need it at all?
}

- (NSImage*) icon
{
	return nil; // Do we need it at all?
}

- (NSString*) preferredFilename
{
	return _preferredFilename;
}


- (void) setPreferredFilename: (NSString*) preferredFilename 
{
	if ([preferredFilename length]) {
		if (preferredFilename != _preferredFilename) {
			[_preferredFilename autorelease];
			_preferredFilename = [preferredFilename retain];
		}
		return;
	}
	[NSException raise: NSInternalInconsistencyException format: @"-[NSFileWrapper setPreferredFilename:] preferredFilename may not be nil or empty."];
}

- (void) setFileAttributes: (NSDictionary*) attributes
{
	if (! _fileAttributes) {
		_fileAttributes = [[NSMutableDictionary alloc] init];
    }
	
	[_fileAttributes addEntriesFromDictionary: attributes];
}

- (NSDictionary*) fileAttributes
{
	return _fileAttributes;
}

- (BOOL) isRegularFile
{
	return NO;
}

- (BOOL) isDirectory
{
	return NO;
}

- (BOOL) isSymbolicLink
{
	return NO;
}

- (void)removeFileWrapper: (NSFileWrapper *)wrapper
{
	[NSException raise: NSInternalInconsistencyException format: @"-[NSFileWrapper %@] sent to a non directory file wrapper.", NSStringFromSelector(_cmd)];
}


- (NSString*) addFileWrapper: (NSFileWrapper*) wrapper
{
	[NSException raise: NSInternalInconsistencyException format: @"-[NSFileWrapper %@] sent to a non directory file wrapper.", NSStringFromSelector(_cmd)];
	return nil;
}

/* Minkar: made and added as the documentation describes, through
   addFileWrapper: (which raises for a wrapper that is not a directory, and
   finds a key when the name is taken). */
- (NSString *)addRegularFileWithContents:(NSData *)data preferredFilename:(NSString *)fileName
{
	NSFileWrapper *wrapper;
	NSString *key;

	if (![self isDirectory])
		[NSException raise: NSInternalInconsistencyException format: @"-[NSFileWrapper %@] sent to a non directory file wrapper.", NSStringFromSelector(_cmd)];
	wrapper = [[NSFileWrapper alloc] initRegularFileWithContents: data];
	[wrapper setPreferredFilename: fileName];
	key = [self addFileWrapper: wrapper];
	[wrapper release];
	return key;
}

- (NSDictionary*) fileWrappers
{
	[NSException raise: NSInternalInconsistencyException format: @"-[NSFileWrapper %@] sent to a non directory file wrapper.", NSStringFromSelector(_cmd)];
	return nil;
}

- (BOOL) writeToFile: (NSString*) path
         atomically: (BOOL) atomicFlag
    updateFilenames: (BOOL) updateFilenamesFlag
{
	NSAssert(NO, @"Implemented in concrete subclasses.");
	return NO;
}


- (BOOL) needsToBeUpdatedFromPath: (NSString*) path
{
	NSDate* changeDateSelf = [[self fileAttributes] fileModificationDate];
	NSDate* changeDatePath = [[[NSFileManager defaultManager] fileAttributesAtPath: path 
																	  traverseLink: NO] fileModificationDate];
	return [changeDatePath compare: changeDateSelf] > 0;
}


/*
 * Minkar: reading and writing by URL (API 10.6), written from the class's
 * documentation and the use Skim makes of them (the card of group
 * cr/appkit-selectors-4): a package, notes as RTFD and text templates
 * written with options 0 and no original contents, a lone RTFD file with
 * NSFileWrapperWritingAtomic, the BOOL and the NSError checked; a wrapper
 * made from an image's URL in its package; nil, not an exception, for a
 * nil URL.
 */

/* A Cocoa error for errno err about path (writing or reading). */
static NSError *fileError(int err, NSString *path, NSURL *url, BOOL writing) {
    NSInteger code;

    switch (err) {
    case EACCES:
    case EPERM:
        code = writing ? NSFileWriteNoPermissionError : NSFileReadNoPermissionError;
        break;
    case ENOENT:
    case ENOTDIR:
        code = writing ? NSFileNoSuchFileError : NSFileReadNoSuchFileError;
        break;
    case EROFS:
        code = writing ? NSFileWriteVolumeReadOnlyError : NSFileReadUnknownError;
        break;
    case ENOSPC:
    case EDQUOT:
        code = writing ? NSFileWriteOutOfSpaceError : NSFileReadUnknownError;
        break;
    case EEXIST:
        code = writing ? NSFileWriteFileExistsError : NSFileReadUnknownError;
        break;
    case ENAMETOOLONG:
    case EINVAL:
        code = writing ? NSFileWriteInvalidFileNameError : NSFileReadInvalidFileNameError;
        break;
    default:
        code = writing ? NSFileWriteUnknownError : NSFileReadUnknownError;
        break;
    }

    NSMutableDictionary *info = [NSMutableDictionary dictionary];
    if (path != nil)
        [info setObject:path forKey:NSFilePathErrorKey];
    if (url != nil)
        [info setObject:url forKey:NSURLErrorKey];
    if (err != 0)
        [info setObject:[NSError errorWithDomain:NSPOSIXErrorDomain code:err userInfo:nil] forKey:NSUnderlyingErrorKey];
    return [NSError errorWithDomain:NSCocoaErrorDomain code:code userInfo:info];
}

/* Reads every regular file's contents now (NSFileWrapperReadingImmediate):
   NO, with errno set, when one cannot be read. */
static BOOL readAllContents(NSFileWrapper *wrapper) {
    if ([wrapper isRegularFile]) {
        errno = 0;
        if ([wrapper regularFileContents] == nil) {
            if (errno == 0)
                errno = EIO;
            return NO;
        }
        return YES;
    }
    if ([wrapper isDirectory]) {
        for (NSFileWrapper *child in [[wrapper fileWrappers] allValues])
            if (!readAllContents(child))
                return NO;
    }
    return YES;
}

/* The attributes a written item keeps: its permissions and its
   modification date. */
static void applyAttributes(NSFileWrapper *wrapper, const char *path) {
    NSDictionary *attributes = [wrapper fileAttributes];
    NSNumber *permissions = [attributes objectForKey:NSFilePosixPermissions];
    NSDate *modified = [attributes objectForKey:NSFileModificationDate];

    if ([wrapper isSymbolicLink])
        return;
    if (permissions != nil)
        chmod(path, (mode_t)([permissions unsignedIntValue] & 07777));
    if (modified != nil) {
        NSTimeInterval seconds = [modified timeIntervalSince1970];
        struct timeval times[2];

        times[0].tv_sec = times[1].tv_sec = (time_t)seconds;
        times[0].tv_usec = times[1].tv_usec = (suseconds_t)((seconds - (double)(time_t)seconds) * 1e6);
        utimes(path, times);
    }
}

/* Writes wrapper at path (which must not exist yet), a directory's
   wrappers inside it, each under its key. NO, with errno set and *failed
   the path that failed, when something cannot be written. */
static BOOL writeWrapper(NSFileWrapper *wrapper, NSString *path, NSString **failed) {
    const char *cpath = [path fileSystemRepresentation];

    if ([wrapper isDirectory]) {
        NSDictionary *children = [wrapper fileWrappers];

        if (mkdir(cpath, 0777) != 0) {
            *failed = path;
            return NO;
        }
        for (NSString *key in children)
            if (!writeWrapper([children objectForKey:key], [path stringByAppendingPathComponent:key], failed))
                return NO;
    } else if ([wrapper isSymbolicLink]) {
        NSString *destination = [wrapper symbolicLinkDestination];

        if (destination == nil || symlink([destination fileSystemRepresentation], cpath) != 0) {
            if (destination == nil)
                errno = EINVAL;
            *failed = path;
            return NO;
        }
    } else if ([wrapper isRegularFile]) {
        NSData *contents = [wrapper regularFileContents];
        const char *bytes = [contents bytes];
        size_t left = [contents length];
        int fd = open(cpath, O_WRONLY | O_CREAT | O_EXCL, 0666);

        if (fd < 0) {
            *failed = path;
            return NO;
        }
        while (left > 0) {
            ssize_t done = write(fd, bytes, left);

            if (done < 0) {
                int saved = errno;

                if (saved == EINTR)
                    continue;
                close(fd);
                errno = saved;
                *failed = path;
                return NO;
            }
            bytes += done;
            left -= (size_t)done;
        }
        if (close(fd) != 0) {
            *failed = path;
            return NO;
        }
    } else {
        errno = EINVAL;
        *failed = path;
        return NO;
    }
    applyAttributes(wrapper, cpath);
    return YES;
}

/* The filenames of a wrapper written as name, and of its wrappers, set to
   the names they were written with (NSFileWrapperWritingWithNameUpdating). */
static void updateNames(NSFileWrapper *wrapper, NSString *name) {
    [wrapper setFilename:name];
    if ([wrapper isDirectory]) {
        NSDictionary *children = [wrapper fileWrappers];

        for (NSString *key in children)
            updateNames([children objectForKey:key], key);
    }
}

/* A name next to path that nothing uses, for writing before the swap. */
static NSString *siblingPath(NSString *path, NSString *purpose) {
    NSString *parent = [path stringByDeletingLastPathComponent];
    NSString *name = [path lastPathComponent];
    struct stat st;
    int tries;

    for (tries = 0; tries < 100; tries++) {
        NSString *candidate = [parent stringByAppendingPathComponent:
            [NSString stringWithFormat:@".%@.%@-%08x", name, purpose, arc4random()]];

        if (lstat([candidate fileSystemRepresentation], &st) != 0 && errno == ENOENT)
            return candidate;
    }
    return nil;
}

- (instancetype)initWithURL:(NSURL *)url options:(NSFileWrapperReadingOptions)options error:(NSError **)outError
{
    NSString *path = [url isFileURL] ? [url path] : nil;
    struct stat st;
    NSFileWrapper *result;

    /* No file URL: nil and an error, not an exception (the wrapper this
       was sent to is the shared placeholder +alloc gives, not freed). */
    if (path == nil || [path length] == 0) {
        if (outError != NULL)
            *outError = [NSError errorWithDomain:NSCocoaErrorDomain
                code:(url != nil && ![url isFileURL]) ? NSFileReadUnsupportedSchemeError : NSFileReadInvalidFileNameError
                userInfo:url != nil ? [NSDictionary dictionaryWithObject:url forKey:NSURLErrorKey] : nil];
        return nil;
    }
    if (lstat([path fileSystemRepresentation], &st) != 0) {
        if (outError != NULL)
            *outError = fileError(errno, path, url, NO);
        return nil;
    }
    if (!S_ISDIR(st.st_mode) && !S_ISREG(st.st_mode) && !S_ISLNK(st.st_mode)) {
        if (outError != NULL)
            *outError = fileError(EINVAL, path, url, NO);
        return nil;
    }
    if (access([path fileSystemRepresentation], R_OK) != 0 && !S_ISLNK(st.st_mode)) {
        if (outError != NULL)
            *outError = fileError(errno, path, url, NO);
        return nil;
    }
    result = [self initWithPath:path];
    if (result == nil) {
        if (outError != NULL)
            *outError = fileError(EIO, path, url, NO);
        return nil;
    }
    /* Read now, not when first asked for: a file that cannot be read is
       an error here. Without the option a file's contents are read when
       first asked for, as before. */
    if ((options & NSFileWrapperReadingImmediate) && !readAllContents(result)) {
        int err = errno;

        [result release];
        if (outError != NULL)
            *outError = fileError(err, path, url, NO);
        return nil;
    }
    return result;
}

- (BOOL)writeToURL:(NSURL *)url options:(NSFileWrapperWritingOptions)options originalContentsURL:(NSURL *)originalContentsURL error:(NSError **)outError
{
    NSString *path = [url isFileURL] ? [[url path] stringByStandardizingPath] : nil;
    NSString *temporary, *backup = nil, *failed = nil;
    NSFileManager *manager = [NSFileManager defaultManager];
    struct stat st;
    int err;

    /* originalContentsURL only lets the reference avoid copying what did
       not change; every wrapper here is written out in full. */
    (void)originalContentsURL;
    if (path == nil || [path length] == 0 || [[path lastPathComponent] isEqualToString:@"/"]) {
        if (outError != NULL)
            *outError = [NSError errorWithDomain:NSCocoaErrorDomain
                code:(url != nil && ![url isFileURL]) ? NSFileWriteUnsupportedSchemeError : NSFileWriteInvalidFileNameError
                userInfo:url != nil ? [NSDictionary dictionaryWithObject:url forKey:NSURLErrorKey] : nil];
        return NO;
    }

    /* Written next to its place first, then put in place: what was at
       url is replaced only by a complete copy, with or without
       NSFileWrapperWritingAtomic (stricter than asked, never less safe). */
    temporary = siblingPath(path, @"write");
    if (temporary == nil) {
        if (outError != NULL)
            *outError = fileError(errno, path, url, YES);
        return NO;
    }
    if (!writeWrapper(self, temporary, &failed)) {
        err = errno;
        [manager removeItemAtPath:temporary error:NULL];
        if (outError != NULL)
            *outError = fileError(err, [failed isEqualToString:temporary] ? path : failed, url, YES);
        return NO;
    }

    if (lstat([path fileSystemRepresentation], &st) == 0 &&
        (S_ISDIR(st.st_mode) || [self isDirectory])) {
        /* rename() replaces a file, not a directory: the old one is moved
           aside, and put back if the new one cannot take its place. */
        backup = siblingPath(path, @"old");
        if (backup == nil || rename([path fileSystemRepresentation], [backup fileSystemRepresentation]) != 0) {
            err = (backup == nil) ? EEXIST : errno;
            [manager removeItemAtPath:temporary error:NULL];
            if (outError != NULL)
                *outError = fileError(err, path, url, YES);
            return NO;
        }
    }
    if (rename([temporary fileSystemRepresentation], [path fileSystemRepresentation]) != 0) {
        err = errno;
        if (backup != nil)
            rename([backup fileSystemRepresentation], [path fileSystemRepresentation]);
        [manager removeItemAtPath:temporary error:NULL];
        if (outError != NULL)
            *outError = fileError(err, path, url, YES);
        return NO;
    }
    if (backup != nil)
        [manager removeItemAtPath:backup error:NULL];

    if (options & NSFileWrapperWritingWithNameUpdating)
        updateNames(self, [path lastPathComponent]);
    return YES;
}

- (void) dealloc
{
    [_path release];
	[_fileAttributes release];
	[_preferredFilename release];
	[_filename release];
	[super dealloc];
}


@end

@implementation NSFileWrapperFile

+ (id) alloc
{
	return NSAllocateObject(self, 0, NULL);
}

// Init instance of regular file type
- (id) initRegularFileWithContents: (NSData*) data
{	
	if ((self = [self init])!=nil) {
		contentData = [data copy];
	} 
	return self;
}


- (BOOL) updateFromPath: (NSString*) path attributes: (NSDictionary*) attrs
{
	if ([super updateFromPath: path attributes: attrs]) {
		[contentData release];
        contentData = nil;
		
		return YES;
	}
	return NO;
}

- (BOOL) isRegularFile
{
	return YES;
}

- (NSData*) regularFileContents
{
    if (contentData == nil) {
        unsigned long long length = [[self fileAttributes] fileSize];
        contentData = length < 8192*160 ? [[NSData alloc] initWithContentsOfFile: _path] : [[NSData alloc] initWithContentsOfMappedFile: _path]; // use some treshhold to not thrash for big files - can we run out of file handles here?
    }
	return contentData;
}

- (BOOL) writeToFile: (NSString*) path
		  atomically: (BOOL) atomicFlag
	 updateFilenames: (BOOL) updateFilenamesFlag
{
	BOOL result = [[self regularFileContents] writeToFile: path 
											   atomically: atomicFlag];
	if ([self fileAttributes]) {
		[[NSFileManager defaultManager] changeFileAttributes: [self fileAttributes]
													  atPath: path];
	}
	if (updateFilenamesFlag) {
		[self setFilename: [path lastPathComponent]];
	}
	return result;
}


- (void) dealloc
{
	[contentData release];
	[super dealloc];
}

@end

@implementation NSFileWrapperDirectory

- (id) initDirectoryWithFileWrappers: (NSDictionary*) docs;
{
	if ((self = [self init])!=nil) {
		contentDictionary = [docs mutableCopy];
		
		NSEnumerator* ke = [contentDictionary keyEnumerator];
		NSString* name;
		while ((name = [ke nextObject])!=nil) {
			NSFileWrapper* wrapper = [contentDictionary objectForKey: name];
			if ([[wrapper preferredFilename] length] == 0) {
				[wrapper setPreferredFilename: name];
			}
		}
	}	
	return self;
}

- (BOOL) isDirectory
{
	return YES;
}

- (NSDictionary*) fileWrappers
{
		return contentDictionary;
}

- (NSString*) addFileWrapper: (NSFileWrapper*) wrapper
{
	if (!contentDictionary) {
		contentDictionary = [[NSMutableDictionary alloc] init]; 
	}
	NSParameterAssert([[wrapper preferredFilename] length]>0);
	NSString* name = [wrapper preferredFilename];
	while ([contentDictionary objectForKey: name]) {
		// append random number to prefered name:
		name = [NSString stringWithFormat: @"%@-%x", [wrapper preferredFilename], rand()];
	}
	[contentDictionary setObject: wrapper forKey: name];
	return name;
}


- (BOOL) writeToFile: (NSString*) path
		  atomically: (BOOL) atomicFlag
	 updateFilenames: (BOOL) updateFilenamesFlag
{
	NSFileManager* fm = [NSFileManager defaultManager];
	NSDictionary* wrappers = [self fileWrappers];
	NSEnumerator* enumerator = [wrappers keyEnumerator];
	NSString* key;
	BOOL result = YES;
	
	[fm createDirectoryAtPath: path attributes: [self fileAttributes]];
	if ([self fileAttributes]) {
		[[NSFileManager defaultManager] changeFileAttributes: [self fileAttributes]
													  atPath: path];
	}
	while ((key = [enumerator nextObject])) {
		NSString* newPath = [path stringByAppendingPathComponent: key];
		result &= [[wrappers objectForKey: key] writeToFile: newPath
												 atomically: atomicFlag
											updateFilenames: updateFilenamesFlag];
	}
	
	if (updateFilenamesFlag) {
		[self setFilename: [path lastPathComponent]];
	}
	return result;
}


- (void) removeFileWrapper: (NSFileWrapper*) wrapper
{
	NSArray* keys = [contentDictionary allKeysForObject: wrapper];
	if ([keys count]) {
		[contentDictionary removeObjectsForKeys: keys];
	}
}

- (BOOL) updateFromPath: (NSString*) path attributes: (NSDictionary*) attrs
{	
	if ([super updateFromPath: path attributes: attrs]) {
		
		NSMutableDictionary* newContentDictionary = [[NSMutableDictionary alloc] init];
		NSDirectoryEnumerator* enumerator = [[NSFileManager defaultManager] enumeratorAtPath: path];
		NSString* filename;
		
		while ((filename = [enumerator nextObject]) != nil) {
			[enumerator skipDescendents];
			NSString* absolutePath = [path stringByAppendingPathComponent: filename];
			// Try to recycle an old wrapper (and data!)
			NSFileWrapper* wrapper = [contentDictionary objectForKey: filename];
			if (wrapper) {
				// Update recycled wrapper (Minkar: retained, as a new one
				// is, for the release below):
				[wrapper retain];
				[wrapper updateFromPath: absolutePath];
			} else {
				// Create new one:
				wrapper = [[[NSFileWrapper class] alloc] initWithPath: absolutePath];
			}
			[newContentDictionary setObject: wrapper forKey: filename]; 
			[wrapper release];
		}	
		
		[contentDictionary release];
		contentDictionary = newContentDictionary;
		return YES;
	}
	return NO;
}

+ (id) alloc
{
	return NSAllocateObject(self, 0, NULL);
}

- (void) dealloc
{
	[contentDictionary release];
	[super dealloc];
}


@end

@implementation NSFileWrapperLink

- (id) initSymbolicLinkWithDestination: (NSString*) path
{	
	if ((self = [self init])!=nil) {
		linkDestination = [path copy];
	}	
	return self;
}

- (BOOL) isSymbolicLink
{
	return YES;
}

- (NSString*) symbolicLinkDestination
{
	return linkDestination;
}

- (BOOL) writeToFile: (NSString*) path
		  atomically: (BOOL) atomicFlag
	 updateFilenames: (BOOL) updateFilenamesFlag
{
	BOOL result = [[NSFileManager defaultManager] createSymbolicLinkAtPath: path 
															   pathContent: [self symbolicLinkDestination]];
	if ([self fileAttributes]) {
		[[NSFileManager defaultManager] changeFileAttributes: [self fileAttributes]
													  atPath: path];
	}
	if (updateFilenamesFlag) {
		[self setFilename: [path lastPathComponent]];
	}
	return result;
}

- (BOOL) updateFromPath: (NSString*) path attributes: (NSDictionary*) attrs
{	
	if ([super updateFromPath: path attributes: attrs]) {
		[linkDestination release];
		linkDestination = [[[NSFileManager defaultManager] pathContentOfSymbolicLinkAtPath: path] copy];
		return YES;
	}
	return NO;
}

+ (id) alloc
{
	return NSAllocateObject(self, 0, NULL);
}

- (void) dealloc
{
	[linkDestination release];
	[super dealloc];
}


@end
