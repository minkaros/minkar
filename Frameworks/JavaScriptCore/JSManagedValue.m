/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * JSManagedValue: a JavaScript value held without keeping it alive (a weak
 * reference of the C API), unless an owner keeps it (JSVirtualMachine's
 * managed references): then the value is protected from the collector.
 * Values that are not objects are simply kept.
 */

#import "JSCInternal.h"

@implementation JSManagedValue {
	__weak JSContext *_context;
	JSVirtualMachine *_virtualMachine;
	JSGlobalContextRef _globalContext;
	JSWeakRef _weak;		/* an object */
	JSValue *_primitive;		/* anything else */
	NSUInteger _owners;
}

+ (JSManagedValue *)managedValueWithValue:(JSValue *)value
{
	return [[self alloc] initWithValue:value];
}

+ (JSManagedValue *)managedValueWithValue:(JSValue *)value andOwner:(id)owner
{
	JSManagedValue *managed = [[self alloc] initWithValue:value];

	[value.context.virtualMachine addManagedReference:managed withOwner:owner];
	return managed;
}

- (instancetype)init
{
	return [self initWithValue:nil];
}

- (instancetype)initWithValue:(JSValue *)value
{
	if ((self = [super init]) && value != nil) {
		JSContext *context = value.context;
		JSValueRef ref = value.JSValueRef;

		_context = context;
		_virtualMachine = context.virtualMachine;
		_globalContext = JSGlobalContextRetain(context.JSGlobalContextRef);
		if (JSValueIsObject(_globalContext, ref))
			_weak = JSWeakCreate(_virtualMachine.contextGroupRef, (JSObjectRef)ref);
		else
			_primitive = value;
	}
	return self;
}

- (void)dealloc
{
	@synchronized (self) {
		if (_owners > 0 && _weak != NULL) {
			JSObjectRef object = JSWeakGetObject(_weak);

			if (object != NULL)
				JSValueUnprotect(_globalContext, object);
		}
	}
	if (_weak != NULL)
		JSWeakRelease(_virtualMachine.contextGroupRef, _weak);
	if (_globalContext != NULL)
		JSGlobalContextRelease(_globalContext);
}

- (JSValue *)value
{
	JSContext *context;
	JSObjectRef object;

	if (_primitive != nil)
		return _primitive;
	if (_weak == NULL)
		return nil;
	object = JSWeakGetObject(_weak);
	if (object == NULL)
		return nil;
	context = _context;
	if (context == nil)
		context = [JSContext contextForContextRef:_globalContext];
	return [JSValue valueWithJSValueRef:object inContext:context];
}

- (void)retainForOwner
{
	@synchronized (self) {
		if (_owners++ == 0 && _weak != NULL) {
			JSObjectRef object = JSWeakGetObject(_weak);

			if (object != NULL)
				JSValueProtect(_globalContext, object);
		}
	}
}

- (void)releaseForOwner
{
	@synchronized (self) {
		if (_owners == 0)
			return;
		if (--_owners == 0 && _weak != NULL) {
			JSObjectRef object = JSWeakGetObject(_weak);

			if (object != NULL)
				JSValueUnprotect(_globalContext, object);
		}
	}
}

@end
