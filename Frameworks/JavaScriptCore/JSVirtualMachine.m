/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * JSVirtualMachine: a context group of the C API. Managed references: an
 * object (a JSManagedValue) whose JavaScript value its owner keeps alive
 * for as long as the owner lives; the owner carries a token (an associated
 * object) that lets the values go when it is deallocated.
 */

#import <objc/runtime.h>
#import "JSCInternal.h"

static NSMapTable *virtualMachines;	/* JSContextGroupRef -> JSVirtualMachine, weak */
static char ownerTokenKey;

@interface JSCOwnerToken : NSObject
@property (nonatomic, readonly) NSCountedSet *objects;
@end

@implementation JSCOwnerToken
- (instancetype)init
{
	if ((self = [super init]))
		_objects = [NSCountedSet set];
	return self;
}

- (void)dealloc
{
	for (id object in _objects) {
		NSUInteger n = [_objects countForObject:object];

		while (n-- > 0)
			if ([object isKindOfClass:[JSManagedValue class]])
				[(JSManagedValue *)object releaseForOwner];
	}
}
@end

@implementation JSVirtualMachine {
	JSContextGroupRef _group;
}

+ (void)initialize
{
	if (self == [JSVirtualMachine class])
		virtualMachines = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsOpaqueMemory | NSPointerFunctionsOpaquePersonality
		    valueOptions:NSPointerFunctionsWeakMemory];
}

- (instancetype)initWithContextGroupRef:(JSContextGroupRef)group
{
	if ((self = [super init])) {
		_group = JSContextGroupRetain(group);
		@synchronized (virtualMachines) {
			[virtualMachines setObject:self forKey:(__bridge id)(void *)group];
		}
	}
	return self;
}

- (instancetype)init
{
	JSContextGroupRef group = JSContextGroupCreate();

	self = [self initWithContextGroupRef:group];
	JSContextGroupRelease(group);
	return self;
}

+ (JSVirtualMachine *)virtualMachineWithContextGroupRef:(JSContextGroupRef)group
{
	JSVirtualMachine *vm;

	@synchronized (virtualMachines) {
		vm = [virtualMachines objectForKey:(__bridge id)(void *)group];
	}
	return vm ? vm : [[JSVirtualMachine alloc] initWithContextGroupRef:group];
}

- (void)dealloc
{
	@synchronized (virtualMachines) {
		if ([virtualMachines objectForKey:(__bridge id)(void *)_group] == nil)
			[virtualMachines removeObjectForKey:(__bridge id)(void *)_group];
	}
	JSContextGroupRelease(_group);
}

- (JSContextGroupRef)contextGroupRef
{
	return _group;
}

- (void)addManagedReference:(id)object withOwner:(id)owner
{
	JSCOwnerToken *token;

	if (object == nil || owner == nil)
		return;
	@synchronized (owner) {
		token = objc_getAssociatedObject(owner, &ownerTokenKey);
		if (token == nil) {
			token = [[JSCOwnerToken alloc] init];
			objc_setAssociatedObject(owner, &ownerTokenKey, token, OBJC_ASSOCIATION_RETAIN);
		}
		[token.objects addObject:object];
	}
	if ([object isKindOfClass:[JSManagedValue class]])
		[(JSManagedValue *)object retainForOwner];
}

- (void)removeManagedReference:(id)object withOwner:(id)owner
{
	JSCOwnerToken *token;
	BOOL had = NO;

	if (object == nil || owner == nil)
		return;
	@synchronized (owner) {
		token = objc_getAssociatedObject(owner, &ownerTokenKey);
		if (token != nil && [token.objects countForObject:object] > 0) {
			[token.objects removeObject:object];
			had = YES;
		}
	}
	if (had && [object isKindOfClass:[JSManagedValue class]])
		[(JSManagedValue *)object releaseForOwner];
}

@end
