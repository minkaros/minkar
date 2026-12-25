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
#import <CoreData/NSManagedObject.h>
#import <CoreData/NSEntityDescription.h>
#import <CoreData/NSRelationshipDescription.h>
#import <CoreData/NSFetchRequest.h>
#import <Foundation/Foundation.h>

@implementation NSPersistentDocument

/* Minkar: the context is made when it is first asked for, on
   [self managedObjectModel], so a subclass that overrides that method
   (as its documentation says it may) gets its own model; the default is
   the main bundle's models merged, an empty one when the app has none.
   init asked NSManagedObjectModel for an initWithName: it does not have,
   and later made the merged model whatever the subclass said. */
- (id) init {
    return [super init];
}


/* Minkar: a new document's objects are kept in memory until its first
   save writes them to its file (writeToURL:...). */
- (id) initWithType: (NSString *) typeName error: (NSError **) outError {
    self = [super initWithType: typeName error: outError];
    NSPersistentStoreCoordinator *coordinator = [[self managedObjectContext] persistentStoreCoordinator];
    if (self != nil && [[coordinator persistentStores] count] == 0)
        [coordinator addPersistentStoreWithType: NSInMemoryStoreType configuration: nil
                                            URL: nil options: nil error: NULL];
    return self;
}


- (void) dealloc {
    [_context release];
    [super dealloc];
}


- (NSManagedObjectContext *) managedObjectContext {
    if (_context == nil) {
        NSManagedObjectModel *model = [self managedObjectModel];
        NSPersistentStoreCoordinator *coordinator
            = [[NSPersistentStoreCoordinator alloc] initWithManagedObjectModel: model];
        _context = [[NSManagedObjectContext alloc] init];
        [_context setPersistentStoreCoordinator: coordinator];
        [coordinator release];
    }
    return _context;
}


- (NSManagedObjectModel *) managedObjectModel {
    if (_context != nil)
        return [[_context persistentStoreCoordinator] managedObjectModel];
    NSManagedObjectModel *model = [NSManagedObjectModel mergedModelFromBundles: nil];
    return model != nil ? model : [[[NSManagedObjectModel alloc] init] autorelease];
}


- (void) setManagedObjectContext: (NSManagedObjectContext *) managedObjectContext {
    NSUnimplementedMethod();
}


/* Minkar: as the documentation says, a store of the type the file type
   names (persistentStoreTypeForFileType:) at the URL, with the model's
   configuration and the options, is added to the context's coordinator. */
- (BOOL) configurePersistentStoreCoordinatorForURL: (NSURL *) url
                                            ofType: (NSString *) fileType
                                modelConfiguration: (NSString *) configuration
                                      storeOptions: (NSDictionary *) storeOptions
                                             error: (NSError **) error
{
    NSPersistentStoreCoordinator *coordinator = [[self managedObjectContext] persistentStoreCoordinator];
    NSString *storeType = [self persistentStoreTypeForFileType: fileType];

    return [coordinator addPersistentStoreWithType: storeType configuration: configuration
                                               URL: url options: storeOptions error: error] != nil;
}


/* Minkar: the store type of the document type in the application's
   Info.plist (its CFBundleDocumentTypes entry named, or listing as a
   content type, the file type: NSPersistentStoreTypeKey, from the
   Information Property List Key Reference); else the file type itself when
   it names a store type; else the XML store, Minkar's choice (the
   documentation read does not say which). */
- (NSString *) persistentStoreTypeForFileType: (NSString *) fileType {
    NSArray *types = [[NSBundle mainBundle] objectForInfoDictionaryKey: @"CFBundleDocumentTypes"];

    if ([types isKindOfClass: [NSArray class]])
        for (NSDictionary *type in types) {
            NSString *storeType;

            if (![type isKindOfClass: [NSDictionary class]])
                continue;
            storeType = [type objectForKey: @"NSPersistentStoreTypeKey"];
            if (![storeType isKindOfClass: [NSString class]])
                continue;
            if ([[type objectForKey: @"CFBundleTypeName"] isEqual: fileType] ||
                ([[type objectForKey: @"LSItemContentTypes"] isKindOfClass: [NSArray class]] &&
                 [[type objectForKey: @"LSItemContentTypes"] containsObject: fileType]))
                return storeType;
        }
    if (fileType != nil && [[NSPersistentStoreCoordinator registeredStoreTypes] objectForKey: fileType] != nil)
        return fileType;
    return NSXMLStoreType;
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
    return [[self managedObjectContext] hasChanges];
}


/* Minkar: as the documentation says, reading sets the coordinator up with
   the document's store (configurePersistentStoreCoordinatorForURL:...);
   a store the document had before goes first. */
- (BOOL) readFromURL: (NSURL *) absoluteURL
              ofType: (NSString *) typeName
               error: (NSError **) outError
{
    NSPersistentStoreCoordinator *coordinator = [[self managedObjectContext] persistentStoreCoordinator];

    for (NSPersistentStore *store in [[[coordinator persistentStores] copy] autorelease])
        [coordinator removePersistentStore: store error: NULL];
    return [self configurePersistentStoreCoordinatorForURL: absoluteURL ofType: typeName
                                        modelConfiguration: nil storeOptions: nil error: outError];
}


/* Minkar: as the documentation says, a revert first clears the managed
   object context (reset, its changes dropped) and takes the coordinator's
   stores away, and then reads the document again as NSDocument does
   (readFromURL:ofType:error:, which configures a new store). */
- (BOOL) revertToContentsOfURL: (NSURL *) inAbsoluteURL
                        ofType: (NSString *) inTypeName
                         error: (NSError **) outError
{
    NSPersistentStoreCoordinator *coordinator = [[self managedObjectContext] persistentStoreCoordinator];

    [[self managedObjectContext] reset];
    for (NSPersistentStore *store in [[[coordinator persistentStores] copy] autorelease])
        [coordinator removePersistentStore: store error: NULL];
    return [super revertToContentsOfURL: inAbsoluteURL ofType: inTypeName error: outError];
}


/* The document's objects as its context has them (its changes not saved
   too) copied into a new store of the type at the URL, through a
   coordinator of its own; NO, and nothing left at the URL, when the copy
   is not saved. */
static BOOL copyDocumentObjects(NSManagedObjectContext *context, NSURL *url, NSString *storeType,
                                NSDictionary *options, NSError **error)
{
    NSManagedObjectModel *model = [[context persistentStoreCoordinator] managedObjectModel];
    NSPersistentStoreCoordinator *coordinator = [[[NSPersistentStoreCoordinator alloc] initWithManagedObjectModel: model] autorelease];
    NSManagedObjectContext *copyContext = [[[NSManagedObjectContext alloc] init] autorelease];
    NSMutableDictionary *copies = [NSMutableDictionary dictionary];
    NSMutableArray *originals = [NSMutableArray array];
    BOOL saved = NO;

    if ([coordinator addPersistentStoreWithType: storeType configuration: nil URL: url options: options error: error] == nil)
        return NO;
    [copyContext setPersistentStoreCoordinator: coordinator];
    @try {
        for (NSEntityDescription *entity in [model entities]) {
            NSFetchRequest *request;
            NSArray *objects;

            if ([entity superentity] != nil)
                continue;
            request = [[[NSFetchRequest alloc] init] autorelease];
            [request setEntity: entity];
            [request setIncludesSubentities: YES];
            objects = [context executeFetchRequest: request error: error];
            if (objects == nil)
                return NO;
            for (NSManagedObject *object in objects) {
                NSEntityDescription *own = [object entity];
                Class class = NSClassFromString([own managedObjectClassName]) ?: [NSManagedObject class];
                NSManagedObject *copy;

                if ([copies objectForKey: [object objectID]] != nil)
                    continue;
                copy = [[[class alloc] initWithEntity: own insertIntoManagedObjectContext: copyContext] autorelease];
                for (NSString *key in [own attributesByName])
                    [copy setValue: [object valueForKey: key] forKey: key];
                [copies setObject: copy forKey: [object objectID]];
                [originals addObject: object];
            }
        }
        for (NSManagedObject *object in originals) {
            NSManagedObject *copy = [copies objectForKey: [object objectID]];
            NSDictionary *relationships = [[object entity] relationshipsByName];

            for (NSString *key in relationships) {
                id value = [object valueForKey: key];

                if ([[relationships objectForKey: key] isToMany]) {
                    NSMutableSet *mapped = [NSMutableSet set];

                    for (NSManagedObject *member in value)
                        if ([copies objectForKey: [member objectID]] != nil)
                            [mapped addObject: [copies objectForKey: [member objectID]]];
                    [copy setValue: mapped forKey: key];
                } else if (value != nil)
                    [copy setValue: [copies objectForKey: [value objectID]] forKey: key];
            }
        }
        saved = [copyContext save: error];
    }
    @catch (NSException *exception) {
        if (error != NULL)
            *error = [NSError errorWithDomain: NSCocoaErrorDomain code: NSFileWriteUnknownError
                                     userInfo: [NSDictionary dictionaryWithObject: [exception reason] ?: @""
                                                                           forKey: NSLocalizedFailureReasonErrorKey]];
        saved = NO;
    }
    [copyContext reset];
    for (NSPersistentStore *store in [[[coordinator persistentStores] copy] autorelease])
        [coordinator removePersistentStore: store error: NULL];
    if (!saved && [url isFileURL]) {
        NSString *path = [url path];

        [[NSFileManager defaultManager] removeItemAtPath: path error: NULL];
        [[NSFileManager defaultManager] removeItemAtPath: [path stringByAppendingString: @"-wal"] error: NULL];
        [[NSFileManager defaultManager] removeItemAtPath: [path stringByAppendingString: @"-shm"] error: NULL];
    }
    return saved;
}


/* Minkar: as the documentation says, saving saves the managed object
   context into the document's store. A save to another file (the first
   save of a new document, whose objects are in memory until then, Save As,
   Save To, an autosave elsewhere) writes the document as its context has
   it into a new store there, leaving the store it had untouched. Save To
   and an autosave elsewhere only make that copy; after a first save or
   Save As the document reads its new store (its context is reset: objects
   fetched before are fetched again). */
- (BOOL) writeToURL: (NSURL *) absoluteURL
             ofType: (NSString *) typeName
   forSaveOperation: (NSSaveOperationType) saveOperation
originalContentsURL: (NSURL *) absoluteOriginalContentsURL
              error: (NSError **) error
{
    NSPersistentStoreCoordinator *coordinator = [[self managedObjectContext] persistentStoreCoordinator];
    NSPersistentStore *store = [[coordinator persistentStores] lastObject];
    NSString *storeType = [self persistentStoreTypeForFileType: typeName];
    NSURL *storeURL = [store URL];

    if (absoluteURL == nil) {
        if (error != NULL)
            *error = [NSError errorWithDomain: NSCocoaErrorDomain code: NSFileWriteInvalidFileNameError userInfo: nil];
        return NO;
    }
    if (store != nil && storeURL != nil && [storeURL isFileURL] &&
        [[[storeURL URLByStandardizingPath] path] isEqualToString: [[absoluteURL URLByStandardizingPath] path]] &&
        [[store type] isEqualToString: storeType])
        return [[self managedObjectContext] save: error];

    if (!copyDocumentObjects([self managedObjectContext], absoluteURL, storeType, nil, error))
        return NO;
    if (saveOperation == NSSaveToOperation || saveOperation == NSAutosaveElsewhereOperation)
        return YES;
    [[self managedObjectContext] reset];
    for (NSPersistentStore *old in [[[coordinator persistentStores] copy] autorelease])
        [coordinator removePersistentStore: old error: NULL];
    return [self configurePersistentStoreCoordinatorForURL: absoluteURL ofType: typeName
                                        modelConfiguration: nil storeOptions: nil error: error];
}

@end
