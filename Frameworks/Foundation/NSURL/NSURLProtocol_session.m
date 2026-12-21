/*
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * NSURLConnection's https: NSURLSession loads it. Manual reference
 * counting, as the rest of NSURL/.
 */

#import "NSURLProtocol_session.h"
#import <Foundation/NSArray.h>
#import <Foundation/NSData.h>
#import <Foundation/NSNull.h>
#import <Foundation/NSError.h>
#import <Foundation/NSRunLoop.h>
#import <Foundation/NSString.h>
#import <Foundation/NSThread.h>
#import <Foundation/NSURL.h>
#import <Foundation/NSURLRequest.h>
#import <Foundation/NSURLResponse.h>
#import <Foundation/NSURLSession.h>

@implementation NSURLProtocol_session

+(BOOL)canInitWithRequest:(NSURLRequest *)request {
   return [[[[request URL] scheme] lowercaseString] isEqualToString:@"https"];
}

-(instancetype)initWithRequest:(NSURLRequest *)request cachedResponse:(NSCachedURLResponse *)response client:(id <NSURLProtocolClient>)client {
   if((self=[super initWithRequest:request cachedResponse:response client:client])==nil)
    return nil;
   _modes=[[NSMutableArray alloc] initWithObjects:NSDefaultRunLoopMode,nil];
   _thread=[[NSThread currentThread] retain];
   return self;
}

-(void)dealloc {
   [_task release];
   [_thread release];
   [_modes release];
   [super dealloc];
}

-(NSArray *)_modes {
   @synchronized(self){
    return [[_modes copy] autorelease];
   }
}

-(void)scheduleInRunLoop:(NSRunLoop *)runLoop forMode:(NSString *)mode {
   @synchronized(self){
    if(![_modes containsObject:mode])
     [_modes addObject:mode];
   }
}

-(void)unscheduleFromRunLoop:(NSRunLoop *)runLoop forMode:(NSString *)mode {
   @synchronized(self){
    if([_modes count]>1)
     [_modes removeObject:mode];
   }
}

/* On the connection's thread: the answer, as NSURLConnection's client
 * takes it. Any HTTP status is a response; only a failure to load is an
 * error. */
-(void)_deliver:(NSArray *)result {
   if(_stopped)
    return;

   NSURLResponse *response=[result objectAtIndex:0];
   NSData        *data=[result objectAtIndex:1];
   NSError       *error=[result objectAtIndex:2];
   id <NSURLProtocolClient> client=[self client];

   if([error isKindOfClass:[NSError class]]){
    [client URLProtocol:self didFailWithError:error];
    return;
   }
   if([response isKindOfClass:[NSURLResponse class]])
    [client URLProtocol:self didReceiveResponse:response cacheStoragePolicy:NSURLCacheStorageAllowedInMemoryOnly];
   if(!_stopped && [data isKindOfClass:[NSData class]] && [data length]>0)
    [client URLProtocol:self didLoadData:data];
   if(!_stopped)
    [client URLProtocolDidFinishLoading:self];
}

-(void)startLoading {
   if(_task!=nil)
    return;

   [self retain];
   _task=[[[NSURLSession sharedSession] dataTaskWithRequest:[self request]
       completionHandler:^(NSData *data,NSURLResponse *response,NSError *error){
        NSArray *result=[NSArray arrayWithObjects:
            response?(id)response:(id)[NSNull null],
            data?(id)data:(id)[NSNull null],
            error?(id)error:(id)[NSNull null],nil];

        [self performSelector:@selector(_deliver:) onThread:_thread withObject:result
                waitUntilDone:NO modes:[self _modes]];
        [self release];
       }] retain];
   [_task resume];
}

-(void)stopLoading {
   _stopped=YES;
   [_task cancel];
}

@end
