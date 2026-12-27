/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions
 * are met:
 * 1. Redistributions of source code must retain the above copyright
 *    notice, this list of conditions and the following disclaimer.
 * 2. Redistributions in binary form must reproduce the above copyright
 *    notice, this list of conditions and the following disclaimer in the
 *    documentation and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE AUTHOR AND CONTRIBUTORS ``AS IS'' AND
 * ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
 * IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
 * ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR OR CONTRIBUTORS BE LIABLE
 * FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
 * DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
 * OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
 * HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
 * LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
 * OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
 * SUCH DAMAGE.
 */

#import "NSActionBinder.h"
#import "NSObject+BindingSupport.h"
#import <AppKit/NSControl.h>
#import <AppKit/NSController.h>
#import <Foundation/Foundation.h>

@interface NSObject (NSActionBinderSource)
-(id)_binderForBinding:(id)binding create:(BOOL)create;
@end

@interface _NSActionBinder (Bound)
-(id)_boundObject;
@end

@implementation _NSActionBinder

-(BOOL)_isTarget {
   return [_binding isEqual:NSTargetBinding];
}

/* The object the binding names now; nil for a controller's marker (nothing
   selected, several values, not applicable). */
-(id)_boundObject {
   id value=[_destination valueForKeyPath:_keyPath];

   if(value==NSNoSelectionMarker || value==NSMultipleValuesMarker || value==NSNotApplicableMarker || value==[NSNull null])
    return nil;
   return [self transformedObject:value];
}

-(void)_sendBoundAction:(id)sender {
   NSString *name=[_options objectForKey:NSSelectorNameBindingOption];
   id        target=[self _boundObject];
   SEL       selector;
   NSMethodSignature *signature;
   NSInvocation *invocation;
   NSUInteger i,count;

   if(![name isKindOfClass:[NSString class]] || [name length]==0 || target==nil)
    return;
   selector=NSSelectorFromString(name);
   signature=[target methodSignatureForSelector:selector];
   if(signature==nil){
    NSLog(@"%@ bound to the target of %@ does not respond to %@",[target class],[_source class],name);
    return;
   }
   invocation=[NSInvocation invocationWithMethodSignature:signature];
   [invocation setSelector:selector];
   count=[signature numberOfArguments];
   for(i=2;i<count;i++){
    NSString *binding=(i==2)?NSArgumentBinding:[NSString stringWithFormat:@"%@%lu",NSArgumentBinding,(unsigned long)(i-1)];
    id        binder=[_source _binderForBinding:binding create:NO];
    id        argument=nil;

    /* Objects only: a number is not one. */
    if([signature getArgumentTypeAtIndex:i][0]!='@')
     continue;
    if([binder isKindOfClass:[_NSActionBinder class]])
     argument=[binder _boundObject];
    else if(i==2)
     argument=sender;   // not documented; an action's own argument
    [invocation setArgument:&argument atIndex:i];
   }
   [invocation retainArguments];
   [invocation invokeWithTarget:target];
}

-(void)bind {
   if(_bound || ![self _isTarget])
    return;
   _bound=YES;
   [_source setTarget:self];
   [_source setAction:@selector(_sendBoundAction:)];
}

-(void)unbind {
   if(!_bound)
    return;
   _bound=NO;
   if([_source target]==self){
    [_source setTarget:nil];
    [_source setAction:NULL];
   }
}

/* Read when the action is sent: there is nothing to follow. */
-(void)startObservingChanges {
}

-(void)stopObservingChanges {
}

@end
