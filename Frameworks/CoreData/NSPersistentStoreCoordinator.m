/* Copyright (c)2008 Dan Knapp
Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#import <CoreData/NSPersistentStoreCoordinator.h>
#import "NSManagedObjectModel-Private.h"
#import "NSManagedObject-Private.h"
#import <CoreData/NSManagedObject.h>
#import <CoreData/NSEntityDescription.h>
#import "NSXMLPersistentStore.h"
#import "NSSQLitePersistentStore.h"
#import <CoreData/CoreDataErrors.h>
#import "NSManagedObjectModel.h"
#import "NSManagedObject.h"
#import "NSInMemoryPersistentStore.h"
#import "NSManagedObjectID-Private.h"
#import <Foundation/NSRaise.h>
#import <CoreData/NSManagedObjectContext.h>
#import <CoreData/NSFetchRequest.h>
#import <CoreData/NSRelationshipDescription.h>
#import "NSEntityDescription-Private.h"
#include <unistd.h>

// Minkar: the reference's values (a store's metadata is read by them).
NSString * const NSStoreTypeKey=@"NSStoreType";
NSString * const NSStoreUUIDKey=@"NSStoreUUID";
NSString * const NSStoreModelVersionHashesKey=@"NSStoreModelVersionHashes";
NSString * const NSStoreModelVersionIdentifiersKey=@"NSStoreModelVersionIdentifiers";

NSString * const NSSQLiteStoreType=@"SQLite";
NSString * const NSXMLStoreType=@"XML";
NSString * const NSBinaryStoreType=@"Binary";
NSString * const NSInMemoryStoreType=@"InMemory";
NSString * const NSMigratePersistentStoresAutomaticallyOption=@"NSMigratePersistentStoresAutomaticallyOption";
NSString * const NSInferMappingModelAutomaticallyOption=@"NSInferMappingModelAutomaticallyOption";
NSString * const NSReadOnlyPersistentStoreOption=@"NSReadOnlyPersistentStoreOption";
NSString * const NSSQLitePragmasOption=@"NSSQLitePragmasOption";
/* MINKAR-INTERFACE-UNSOURCED-WAITING: the string; the documentation gives the
   name, not the string. It holds its own name (decided 16 Dec 2026).
   Searched for in group cr/unsourced-11 (21 Dec 2026) without a source; not
   searched again (Docs/Licensing.md). */
NSString * const NSSQLiteManualVacuumOption=@"NSSQLiteManualVacuumOption";

NSString * const NSPersistentStoreCoordinatorStoresDidChangeNotification=@"NSPersistentStoreCoordinatorStoresDidChangeNotification";
NSString * const NSAddedPersistentStoresKey=@"NSAddedPersistentStoresKey";
NSString * const NSRemovedPersistentStoresKey=@"NSRemovedPersistentStoresKey";
NSString * const NSUUIDChangedPersistentStoresKey=@"NSUUIDChangedPersistentStoresKey";

@implementation NSPersistentStoreCoordinator

static NSMutableDictionary *_storeTypes=nil;

+(void)initialize {
   if(self==[NSPersistentStoreCoordinator class]){
    _storeTypes=[NSMutableDictionary new];
    [_storeTypes setObject:[NSInMemoryPersistentStore class] forKey:NSInMemoryStoreType];
    [_storeTypes setObject:[NSXMLPersistentStore class] forKey:NSXMLStoreType];
    [_storeTypes setObject:[NSSQLitePersistentStore class] forKey:NSSQLiteStoreType];
   }
}

+(NSDictionary *)registeredStoreTypes {
    return _storeTypes;
}

+(void)registerStoreClass:(Class)storeClass forStoreType:(NSString *)storeType {
   [_storeTypes setObject:storeClass forKey:storeType];
}

// The model can't change once a coordinator uses it; its classes get the
// accessors of their entities' properties.
-initWithManagedObjectModel:(NSManagedObjectModel *)model {
   _lock=[[NSLock alloc] init];
   _model=[model retain];
   [_model _setImmutable];
   for(NSEntityDescription *entity in [_model entities])
    [NSManagedObject _registerEntity:entity];
   _stores=[[NSMutableArray alloc] init];
   return self;
}

-(void)dealloc {
   [_lock release];
   [_model release];
   [_stores release];
   [super dealloc];
}

-(NSManagedObjectModel *)managedObjectModel {
   return _model;
}

-(NSPersistentStore *)addPersistentStoreWithType:(NSString *)storeType configuration:(NSString *)configuration URL:(NSURL *)storeURL options:(NSDictionary *)options error:(NSError **)error {
/* It appears that this method will determine the store type if it is nil */
   if(storeType==nil){
   
    for(Class class in [_storeTypes allValues]){
     NSDictionary *metadata=[class metadataForPersistentStoreWithURL:storeURL error:nil];
     if((storeType=[metadata objectForKey:NSStoreTypeKey])!=nil)
      break;
    }
   }
   
   Class          class=[[[self class] registeredStoreTypes] objectForKey:storeType];

   /* A type no store class is registered for, as on the reference. */
   if(class==Nil){
    if(error!=NULL)
     *error=[NSError errorWithDomain:NSCocoaErrorDomain code:NSPersistentStoreInvalidTypeError
       userInfo:[NSDictionary dictionaryWithObject:[NSString stringWithFormat:@"Unsupported store type %@",storeType] forKey:NSLocalizedDescriptionKey]];
    return nil;
   }

   NSAtomicStore *store=[[[class alloc] initWithPersistentStoreCoordinator:self configurationName:configuration URL:storeURL options:options] autorelease];

   if(store==nil || ![store load:error])
    return nil;

   [_stores addObject:store];

   return store;
}

-(BOOL)setURL:(NSURL *)url forPersistentStore:(NSPersistentStore *)store {
   [store setURL:url];
   return YES;
}

- (BOOL)removePersistentStore:(NSPersistentStore *)store error:(NSError **)error {
   NSArray      *remove=[NSArray arrayWithObject:store];
   NSDictionary *userInfo=[NSDictionary dictionaryWithObject:remove forKey:NSRemovedPersistentStoresKey];

   [store willRemoveFromPersistentStoreCoordinator:self];

   [[NSNotificationCenter defaultCenter] postNotificationName:NSPersistentStoreCoordinatorStoresDidChangeNotification object:self userInfo:userInfo];
   
   [_stores removeObjectIdenticalTo:store];
   
   return YES;
}

/* Minkar: migration, as the documentation of
   migratePersistentStore:toURL:options:withType:error: says: a new store of
   the type at the URL gets a copy of every object of the store (its
   attributes and its relationships among them), the store is taken away
   from the coordinator and the new one is returned in its place. The store
   given is only read: when anything fails, it stays in the coordinator as
   it was, its file untouched, nothing is left at the URL (a file that was
   there is put back) and nil is returned with the error. */
static NSError *migrationError(NSInteger code,NSString *reason,NSError *underlying) {
   NSMutableDictionary *userInfo=[NSMutableDictionary dictionary];

   if(reason!=nil)
    [userInfo setObject:reason forKey:NSLocalizedDescriptionKey];
   if(underlying!=nil)
    [userInfo setObject:underlying forKey:NSUnderlyingErrorKey];
   return [NSError errorWithDomain:NSCocoaErrorDomain code:code userInfo:userInfo];
}

/* The files a store of the type keeps at the URL: SQLite's journal too. */
static NSArray *storeFilePaths(NSURL *URL) {
   NSString *path=[URL path];

   return [NSArray arrayWithObjects:path,[path stringByAppendingString:@"-wal"],[path stringByAppendingString:@"-shm"],nil];
}

/* Every object of the store copied into the other, in a context of its own;
   NO with the error when the copy is not saved. */
-(BOOL)_copyObjectsOfStore:(NSPersistentStore *)store intoStore:(NSPersistentStore *)added error:(NSError **)error {
   NSManagedObjectContext *context=[[[NSManagedObjectContext alloc] init] autorelease];
   NSFetchRequest         *request=[[[NSFetchRequest alloc] init] autorelease];
   NSMutableDictionary    *copies=[NSMutableDictionary dictionary];
   NSMutableArray         *originals=[NSMutableArray array];
   BOOL                    saved=NO;

   [context setPersistentStoreCoordinator:self];
   @try {
    [request setAffectedStores:[NSArray arrayWithObject:store]];
    [request setIncludesSubentities:YES];
    for(NSEntityDescription *entity in [_model entities]){
     NSArray *objects;

     if([entity superentity]!=nil)
      continue;
     [request setEntity:entity];
     objects=[context executeFetchRequest:request error:error];
     if(objects==nil)
      return NO;
     for(NSManagedObject *object in objects){
      NSManagedObject *copy;

      if([copies objectForKey:[object objectID]]!=nil)
       continue;
      copy=[[[[[object entity] _managedObjectClass] alloc] initWithEntity:[object entity] insertIntoManagedObjectContext:context] autorelease];
      [context assignObject:copy toPersistentStore:added];
      for(NSString *key in [[object entity] attributesByName])
       [copy setValue:[object valueForKey:key] forKey:key];
      [copies setObject:copy forKey:[object objectID]];
      [originals addObject:object];
     }
    }
    /* The relationships, once every object has its copy. */
    for(NSManagedObject *object in originals){
     NSManagedObject *copy=[copies objectForKey:[object objectID]];
     NSDictionary    *relationships=[[object entity] relationshipsByName];

     for(NSString *key in relationships){
      NSRelationshipDescription *relationship=[relationships objectForKey:key];
      id                         value=[object valueForKey:key];

      if([relationship isToMany]){
       NSMutableSet *mapped=[NSMutableSet set];

       for(NSManagedObject *member in value){
        NSManagedObject *target=[copies objectForKey:[member objectID]];

        if(target!=nil)
         [mapped addObject:target];
       }
       [copy setValue:mapped forKey:key];
      }
      else if(value!=nil)
       [copy setValue:[copies objectForKey:[value objectID]] forKey:key];
     }
    }
    saved=[context save:error];
   }
   @catch(NSException *exception){
    if(error!=NULL)
     *error=migrationError(NSMigrationError,[exception reason],nil);
    saved=NO;
   }
   [context reset];
   return saved;
}

-(NSPersistentStore *)migratePersistentStore:(NSPersistentStore *)store toURL:(NSURL *)URL options:(NSDictionary *)options withType:(NSString *)storeType error:(NSError **)error {
   NSFileManager       *manager=[NSFileManager defaultManager];
   NSMutableDictionary *aside=[NSMutableDictionary dictionary];
   NSPersistentStore   *added=nil;
   NSError             *failure=nil;
   BOOL                 isFile=(URL!=nil && [URL isFileURL]);
   BOOL                 copied=NO;

   if(store==nil || [_stores indexOfObjectIdenticalTo:store]==NSNotFound){
    if(error!=NULL)
     *error=migrationError(NSMigrationManagerSourceStoreError,@"The store is not one of the coordinator's",nil);
    return nil;
   }
   if(storeType==nil)
    storeType=[store type];
   if([[[self class] registeredStoreTypes] objectForKey:storeType]==Nil){
    if(error!=NULL)
     *error=migrationError(NSPersistentStoreInvalidTypeError,[NSString stringWithFormat:@"Unsupported store type %@",storeType],nil);
    return nil;
   }
   if(isFile && [store URL]!=nil && [[[[store URL] URLByStandardizingPath] path] isEqualToString:[[URL URLByStandardizingPath] path]]){
    if(error!=NULL)
     *error=migrationError(NSMigrationManagerDestinationStoreError,@"The new store's URL is the store's own",nil);
    return nil;
   }

   /* A file already at the URL is set aside, and put back if the copy fails. */
   if(isFile){
    for(NSString *path in storeFilePaths(URL)){
     NSString *saved=[path stringByAppendingFormat:@".migrating-%d",getpid()];

     if(![manager fileExistsAtPath:path])
      continue;
     [manager removeItemAtPath:saved error:NULL];
     if(![manager moveItemAtPath:path toPath:saved error:&failure])
      break;
     [aside setObject:saved forKey:path];
    }
   }

   if(failure==nil){
    added=[self addPersistentStoreWithType:storeType configuration:[store configurationName] URL:URL options:options error:&failure];
    if(added!=nil)
     copied=[self _copyObjectsOfStore:store intoStore:added error:&failure];
   }

   if(copied){
    [[added retain] autorelease];
    [self removePersistentStore:store error:NULL];
    for(NSString *saved in [aside allValues])
     [manager removeItemAtPath:saved error:NULL];
    return added;
   }

   if(added!=nil){
    [self removePersistentStore:added error:NULL];
    if(isFile)
     for(NSString *path in storeFilePaths(URL))
      [manager removeItemAtPath:path error:NULL];
   }
   for(NSString *path in aside)
    [manager moveItemAtPath:[aside objectForKey:path] toPath:path error:NULL];
   if(error!=NULL)
    *error=migrationError(NSMigrationError,@"The store could not be migrated",failure);
   return nil;
}

-(NSArray *)persistentStores {
   return _stores;
}

-(NSPersistentStore *)persistentStoreForURL:(NSURL *)URL {
/* This only returns a store if it exists in the coordinator */

   for(NSPersistentStore *check in _stores){
    if([[check URL] isEqual:URL])
     return check;
   }
   
   return nil;
}

-(NSURL *)URLForPersistentStore:(NSPersistentStore *)store {
   return [store URL];
}

-(void)lock {
   [_lock lock];
}


-(BOOL)tryLock {
   return [_lock tryLock];
}

-(void)unlock {
   [_lock unlock];
}

-(NSDictionary *)metadataForPersistentStore:(NSPersistentStore *)store {
   return [store metadata];
}

- (void)setMetadata:(NSDictionary *)value forPersistentStore:(NSPersistentStore *)store {
   [store setMetadata:value];
}

+(BOOL)setMetadata:(NSDictionary *)metadata forPersistentStoreOfType:(NSString *)storeType URL:(NSURL *)url error:(NSError **)error {
   Class check=[[self registeredStoreTypes] objectForKey:storeType];
   
   return [check setMetadata:metadata forPersistentStoreWithURL:url error:error];
}

+(NSDictionary *)metadataForPersistentStoreOfType:(NSString *)storeType URL:(NSURL *)url error:(NSError **)error {
   Class check=[[self registeredStoreTypes] objectForKey:storeType];
   
   return [check metadataForPersistentStoreWithURL:url error:error];
}

+(NSDictionary *)metadataForPersistentStoreOfType:(NSString *)storeType URL:(NSURL *)url options:(NSDictionary *)options error:(NSError **)error {
   return [self metadataForPersistentStoreOfType:storeType URL:url error:error];
}

-(NSPersistentStore *)_persistentStoreWithIdentifier:(NSString *)identifier {
   for(NSPersistentStore *check in _stores)
    if([[check identifier] isEqualToString:identifier])
     return check;
   
   return nil;
}

-(NSPersistentStore *)_persistentStoreForObjectID:(NSManagedObjectID *)objectID {
   NSEntityDescription  *entity=[objectID entity];
   NSString             *storeIdentifier=[objectID storeIdentifier];
   NSPersistentStore    *check=[self _persistentStoreWithIdentifier:storeIdentifier];
   
   if(check!=nil)
    return check;
    
   NSManagedObjectModel *model=[self managedObjectModel];
   
   if([_stores count]==0){
    [NSException raise:NSInvalidArgumentException format:@"-[%@ %s] no persistent stores",[self class],_cmd];
    return nil;
   }
   
   for(check in _stores){
    NSString *configurationName=[check configurationName];
    
    if(configurationName==nil){
     NSArray  *entities=[model entitiesForConfiguration:configurationName];
        
     if([entities containsObject:entity])
      return check;
    }
   }

   return [_stores objectAtIndex:0];
}

-(NSPersistentStore *)_persistentStoreForObject:(NSManagedObject *)object {
   return [self _persistentStoreForObjectID:[object objectID]];
}

-(NSManagedObjectID *)managedObjectIDForURIRepresentation:(NSURL *)URL {
   NSString             *scheme=[URL scheme];
   NSString             *host=[URL host];
   NSString             *path=[URL path];
   NSString             *referenceObject=[path lastPathComponent];
   NSString             *entityName=[[path stringByDeletingLastPathComponent] lastPathComponent];
   NSManagedObjectModel *model=[self managedObjectModel];
   NSEntityDescription  *entity=[model _entityForStoreName:entityName];
   
   return [(NSAtomicStore *)[self _persistentStoreWithIdentifier:host] objectIDForEntity:entity referenceObject:referenceObject];
}

@end
