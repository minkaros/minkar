/* Copyright (c) 2008 Dan Knapp
 
 Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
 
 The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
 
 THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#import <AppKit/NSDocument.h>
#import <AppKit/NSNib.h>
#import <Foundation/NSRaise.h>
#import "NSPersistentDocument.h"
#import <CoreData/NSManagedObjectContext.h>
#import <CoreData/NSPersistentStoreCoordinator.h>
#import <CoreData/NSPersistentStore.h>
#import <CoreData/NSManagedObjectModel.h>

@implementation NSPersistentDocument

- (id) init {
    self = [super init];
    if(self) {
        /* Minkar: the model is the main bundle's models merged, as the
           documentation of managedObjectModel says (an empty one when the
           app has none); it asked NSManagedObjectModel for an initWithName:
           it does not have, so every new document raised. */
        _context = [[NSManagedObjectContext alloc] init];
        NSManagedObjectModel *model = [NSManagedObjectModel mergedModelFromBundles: nil];
        if (model == nil)
            model = [[[NSManagedObjectModel alloc] init] autorelease];
        NSPersistentStoreCoordinator *coordinator
	    = [[NSPersistentStoreCoordinator alloc] initWithManagedObjectModel: model];
        [_context setPersistentStoreCoordinator: coordinator];
        [coordinator release];
    }
    return self;
}


- (void) dealloc {
    [_context release];
    [super dealloc];
}


- (NSManagedObjectContext *) managedObjectContext {
    return _context;
}


- (NSManagedObjectModel *) managedObjectModel {
    return [[_context persistentStoreCoordinator] managedObjectModel];
}


- (void) setManagedObjectContext: (NSManagedObjectContext *) managedObjectContext {
    NSUnimplementedMethod();
}


- (BOOL) configurePersistentStoreCoordinatorForURL: (NSURL *) url
                                            ofType: (NSString *) fileType
                                modelConfiguration: (NSString *) configuration
                                      storeOptions: (NSDictionary *) storeOptions
                                             error: (NSError **) error
{
    NSUnimplementedMethod();
    return NO;
}


- (NSString *) persistentStoreTypeForFileType: (NSString *) fileType {
    NSUnimplementedMethod();
    return nil;
}


- (BOOL) hasUndoManager {
    return YES;
}


- (void) setHasUndoManager: (BOOL) flag {
    /* Ignored.  Always has an undo manager. */
}


- (void) setUndoManager: (NSUndoManager *) undoManager {
    /* Ignored.  Always uses the undo manager of its persistent context. */
}


/* Minkar: as the documentation says, the document is edited while its
   managed object context has changes not saved. */
- (BOOL)isDocumentEdited {
    return [_context hasChanges];
}


- (BOOL) readFromURL: (NSURL *) absoluteURL
              ofType: (NSString *) typeName
               error: (NSError **) outError
{
    NSUnimplementedMethod();
    return NO;
}


/* Minkar: as the documentation says, a revert first clears the managed
   object context (reset, its changes dropped) and takes the coordinator's
   stores away, and then reads the document again as NSDocument does
   (readFromURL:ofType:error:, which configures a new store). */
- (BOOL) revertToContentsOfURL: (NSURL *) inAbsoluteURL
                        ofType: (NSString *) inTypeName
                         error: (NSError **) outError
{
    NSPersistentStoreCoordinator *coordinator = [_context persistentStoreCoordinator];

    [_context reset];
    for (NSPersistentStore *store in [[[coordinator persistentStores] copy] autorelease])
        [coordinator removePersistentStore: store error: NULL];
    return [super revertToContentsOfURL: inAbsoluteURL ofType: inTypeName error: outError];
}


- (BOOL) writeToURL: (NSURL *) absoluteURL
             ofType: (NSString *) typeName
   forSaveOperation: (NSSaveOperationType) saveOperation
originalContentsURL: (NSURL *) absoluteOriginalContentsURL
              error: (NSError **) error
{
    NSUnimplementedMethod();
    return NO;
}

@end
