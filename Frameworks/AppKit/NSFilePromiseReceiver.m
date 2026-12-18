/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * NSFilePromiseReceiver. It reads the promise NSFilePromiseProvider puts on
 * a drag's pasteboard (the same two types, from NSFilePromiseProvider.m):
 * the promised file's type. Receiving the file needs the provider to write
 * it into the destination, which Minkar's pasteboard does not carry yet:
 * receivePromisedFilesAtDestination:... is a noisy stub that gives each
 * promised file to the reader with an error (NSFeatureUnsupportedError),
 * so a caller is never left waiting.
 */

#import <AppKit/NSFilePromiseReceiver.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSError.h>
#import <Foundation/NSFileManager.h>
#import <Foundation/NSOperation.h>
#import <Foundation/NSString.h>
#import <Foundation/NSURL.h>
#import <Foundation/NSRaise.h>

/* The pasteboard types of a file promise, as NSFilePromiseProvider.m
   writes them. */
static NSString *const filePromiseType = @"com.apple.pasteboard.promised-file-url";
static NSString *const filePromiseContentType = @"com.apple.pasteboard.promised-file-content-type";

@implementation NSFilePromiseReceiver

+(NSArray *)readableDraggedTypes {
   return [NSArray arrayWithObjects:filePromiseType,filePromiseContentType,nil];
}

+(NSArray *)readableTypesForPasteboard:(NSPasteboard *)pasteboard {
   return [NSArray arrayWithObject:filePromiseContentType];
}

+(NSPasteboardReadingOptions)readingOptionsForType:(NSString *)type pasteboard:(NSPasteboard *)pasteboard {
   return NSPasteboardReadingAsPropertyList;
}

-(instancetype)initWithPasteboardPropertyList:(id)propertyList ofType:(NSString *)type {
   if((self=[super init])==nil)
    return nil;
   if([propertyList isKindOfClass:[NSArray class]])
    _fileTypes=[propertyList copy];
   else if([propertyList isKindOfClass:[NSString class]])
    _fileTypes=[[NSArray alloc] initWithObjects:propertyList,nil];
   else
    _fileTypes=[[NSArray alloc] init];
   _fileNames=[[NSArray alloc] init];
   return self;
}

-(void)dealloc {
   [_fileTypes release];
   [_fileNames release];
   [super dealloc];
}

-(NSArray *)fileTypes {
   return (_fileTypes!=nil)?[[_fileTypes copy] autorelease]:[NSArray array];
}

/* Known once the files are received; none is. */
-(NSArray *)fileNames {
   return (_fileNames!=nil)?[[_fileNames copy] autorelease]:[NSArray array];
}

-(void)receivePromisedFilesAtDestination:(NSURL *)destinationDir options:(NSDictionary *)options operationQueue:(NSOperationQueue *)operationQueue reader:(void (^)(NSURL *fileURL,NSError *errorOrNil))reader {
   NSUInteger i,count=[_fileTypes count];

   NSUnimplementedMethod();
   if(reader==nil)
    return;
   for(i=0;i<count;i++){
    NSError *error=[NSError errorWithDomain:NSCocoaErrorDomain code:NSFeatureUnsupportedError userInfo:nil];
    NSURL   *url=destinationDir;
    void   (^call)(void)=^{ reader(url,error); };

    if(operationQueue!=nil)
     [operationQueue addOperationWithBlock:call];
    else
     call();
   }
}

@end
