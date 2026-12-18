/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#import <AppKit/NSController.h>
@class NSString, NSPredicate, NSFetchRequest, NSManagedObjectContext, NSMenuItem, NSError, NSArray, NSCountedSet;

@interface NSObjectController : NSController {
    NSString *_objectClassName;
    id _content;
    id _selection;
    BOOL _editable;
    BOOL _automaticallyPreparesContent;
    NSCountedSet *_observedKeys;
}
- (void)setContent:(id)content;
@property (strong) id content;

@property (readonly, strong) id selection;
@property (readonly, strong) NSArray *selectedObjects;

- initWithContent:(id)content;

@property Class objectClass;
- (BOOL)isEditable;
@property BOOL automaticallyPreparesContent;

- (void)setObjectClass:(Class)objectClass;
- (void)setEditable:(BOOL)flag;
- (void)setAutomaticallyPreparesContent:(BOOL)flag;

//-(void)addObject:object;

- newObject;

@property (readonly) BOOL canAdd;
@property (readonly) BOOL canRemove;
//-(void)add:sender;
//-(void)remove:sender;
//-(void)removeObject:object;

- (void)prepareContent;


//-(BOOL)validateMenuItem:(NSMenuItem *)menuItem;

/* Minkar: as properties too, for dot syntax. */
@property (getter=isEditable) BOOL editable;

/* Core Data (entity mode): the content fetched from the context. */
@property (strong) NSManagedObjectContext *managedObjectContext;
@property (copy) NSString *entityName;
@property (strong) NSPredicate *fetchPredicate;
@property BOOL usesLazyFetching;
@property (readonly, strong) NSFetchRequest *defaultFetchRequest;
- (void)fetch:(id)sender;
- (BOOL)fetchWithRequest:(NSFetchRequest *)fetchRequest merge:(BOOL)merge error:(NSError **)error;
@end
