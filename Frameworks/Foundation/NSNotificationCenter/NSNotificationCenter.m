/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

// Original - Christopher Lloyd <cjwl@objc.net>
#import <Foundation/NSNotification.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSEnumerator.h>
#import <Foundation/NSThread.h>
#import <Foundation/NSString.h>

#import <Foundation/NSObjectToObservers.h>
#import <Foundation/NSThread-Private.h>
#import <Foundation/NSNotification_concrete.h>
#import <Foundation/NSAutoreleasePool-private.h>
#import <Foundation/NSOperation.h>
#import <Foundation/NSOperationQueue.h>
#import <Foundation/NSSet.h>

// Minkar: the observer that addObserverForName:object:queue:usingBlock:
// returns. The center keeps it until it is removed.
@interface _NSNotificationBlockObserver : NSObject {
@public
   void (^_block)(NSNotification *);
   NSOperationQueue *_queue;
}
@end

@implementation _NSNotificationBlockObserver

-(void)dealloc {
   [_block release];
   [_queue release];
   [super dealloc];
}

// Without a queue the block runs on the posting thread; with one, on the
// queue, and the post waits for it.
-(void)_notify:(NSNotification *)note {
   if(_queue==nil || _queue==[NSOperationQueue currentQueue]){
    _block(note);
    return;
   }
   void (^block)(NSNotification *)=_block;
   NSBlockOperation *operation=[NSBlockOperation blockOperationWithBlock:^{ block(note); }];
   [_queue addOperations:[NSArray arrayWithObject:operation] waitUntilFinished:YES];
}

@end

static NSMutableSet *blockObservers=nil;

@implementation NSNotificationCenter

static NSNotificationCenter *defaultCenter = nil;

+(NSNotificationCenter *)defaultCenter {
	@synchronized(self) {
		if (defaultCenter == nil) {
			defaultCenter = [[[self class] alloc] init];
		}
	}
   return defaultCenter;
}

-init {
   _nameToRegistry=[[NSMutableDictionary allocWithZone:[self zone]] init];
   _noNameRegistry=[[NSObjectToObservers allocWithZone:[self zone]] init];
   return self;
}

-(void)dealloc {
   [_nameToRegistry release];
   [_noNameRegistry release];
   [super dealloc];
}

-(void)addObserver:anObserver selector:(SEL)selector name:(NSString *)name
   object:object {
	@synchronized(self) {
   NSNotificationObserver *observer=[[[NSNotificationObserver allocWithZone:[self zone]] 
        initWithObserver:anObserver selector:selector] autorelease];
   NSObjectToObservers *registry;

   if(name==nil)
    registry=_noNameRegistry;
   else{
    registry=[_nameToRegistry objectForKey:name];

    if(registry==nil){
     registry=[[[NSObjectToObservers allocWithZone:[self zone]] init]
       autorelease];
     [_nameToRegistry setObject:registry forKey:name];
    }
   }

   [registry addObserver:observer object:object];
	}
}

-(id)addObserverForName:(NSString *)name object:object queue:(NSOperationQueue *)queue usingBlock:(void (^)(NSNotification *))block {
   _NSNotificationBlockObserver *observer=[[_NSNotificationBlockObserver alloc] init];

   observer->_block=[block copy];
   observer->_queue=[queue retain];
   @synchronized(self) {
    if(blockObservers==nil)
     blockObservers=[[NSMutableSet alloc] init];
    [blockObservers addObject:observer];
   }
   [self addObserver:observer selector:@selector(_notify:) name:name object:object];
   return [observer autorelease];
}

// A block observer removed altogether is let go.
-(void)_releaseBlockObserver:anObserver {
   if([anObserver isKindOfClass:[_NSNotificationBlockObserver class]]){
    @synchronized(self) {
     [[anObserver retain] autorelease];
     [blockObservers removeObject:anObserver];
    }
   }
}

-(void)removeObserver:anObserver {
   [self _releaseBlockObserver:anObserver];
	@synchronized(self) {
   NSMutableArray          *removeRegistries=[NSMutableArray array];
   NSEnumerator            *keyEnumerator=[_nameToRegistry keyEnumerator];
   NSString                *key;
   NSObjectToObservers *registry;
   NSInteger                count;

   while((key=[keyEnumerator nextObject])!=nil){
    registry=[_nameToRegistry objectForKey:key];
    [registry removeObserver:anObserver object:nil];
    if([registry count]==0)
     [removeRegistries addObject:key];
   }

   [_noNameRegistry removeObserver:anObserver object:nil];

   count=[removeRegistries count];
   while(--count>=0)
    [_nameToRegistry removeObjectForKey:[removeRegistries objectAtIndex:count]];
	}
}

-(void)removeObserver:anObserver name:(NSString *)name object:object {
   if(name==nil && object==nil)
    [self _releaseBlockObserver:anObserver];
	@synchronized(self) {
   NSMutableArray          *removeRegistries=[NSMutableArray array];
   NSObjectToObservers *registry;
   NSInteger               count;

   if(name!=nil){
    registry=[_nameToRegistry objectForKey:name];

    [registry removeObserver:anObserver object:object];

    if([registry count]==0)
     [removeRegistries addObject:name];
   }
   else {
    NSEnumerator *keyEnumerator=[_nameToRegistry keyEnumerator];
    NSString     *key;

    while((key=[keyEnumerator nextObject])!=nil){
     registry=[_nameToRegistry objectForKey:key];

     [registry removeObserver:anObserver object:object];

     if([registry count]==0)
      [removeRegistries addObject:key];
    }

    [_noNameRegistry removeObserver:anObserver object:object];
   }

   count=[removeRegistries count];
   while(--count>=0){
    NSString            *key=[removeRegistries objectAtIndex:count];
    NSObjectToObservers *oto=[_nameToRegistry objectForKey:key];

    [oto invalidate];

    [_nameToRegistry removeObjectForKey:key];
   }
	}
}

/* The observers are gathered under the center's lock and told without it:
   an observer may post, add or remove observers, or wait for another
   thread that does (a block observer on another queue waits for its block
   to run there). One removed before its turn is not told. */
static inline void postNotification(NSNotificationCenter *self,NSNotification *note){
   NSAutoreleasePool *pool=[NSAutoreleasePool new];
   NSMutableArray    *deliveries=[NSMutableArray array];
   NSMutableArray    *registries=[NSMutableArray array];

   @synchronized(self) {
    NSObjectToObservers *named=[self->_nameToRegistry objectForKey:[note name]];
    NSArray             *some;

    some=[self->_noNameRegistry deliveriesForNotification:note];
    [deliveries addObjectsFromArray:some];
    while([registries count]<[deliveries count])
     [registries addObject:self->_noNameRegistry];
    if(named!=nil){
     some=[named deliveriesForNotification:note];
     [deliveries addObjectsFromArray:some];
     while([registries count]<[deliveries count])
      [registries addObject:named];
    }
   }

   for(NSUInteger i=0;i<[deliveries count];i++){
    NSArray *delivery=[deliveries objectAtIndex:i];
    BOOL     still;

    @synchronized(self) {
     still=[[registries objectAtIndex:i] stillObserves:delivery];
    }
    if(still)
     [[delivery objectAtIndex:0] postNotification:note];
   }

   [pool release];
}

-(void)postNotification:(NSNotification *)note {
   postNotification(self,note);
}

-(void)postNotificationName:(NSString *)name object:object userInfo:(NSDictionary *)userInfo {
	NSNotification *note = NSNotification_concreteNew(NULL,name,object,userInfo);
	postNotification(self,note);
	[note release];
}

-(void)postNotificationName:(NSString *)name object:object {
	NSNotification *note = NSNotification_concreteNew(NULL,name,object,nil);
	postNotification(self,note);
	[note release];
}

@end
