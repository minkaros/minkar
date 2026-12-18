/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * JSValue: a value of the C API, protected from the collector while the
 * JSValue lives, with its context. The conversions follow JSValue.h's
 * table: undefined and nil, null and NSNull, booleans and numbers and
 * NSNumber, strings and NSString, Date and NSDate, arrays and NSArray,
 * other objects and NSDictionary (their enumerable properties), and the
 * Objective-C objects and blocks JavaScript holds (JSCWrapper.m) as
 * themselves. Containers that refer to themselves convert once.
 */

#import <CoreFoundation/CoreFoundation.h>
#import "JSCInternal.h"

@interface JSValue ()
- (JSGlobalContextRef)ctx;
- (BOOL)reported:(JSValueRef)exception;
- (JSValue *)resultOf:(JSValueRef)value exception:(JSValueRef)exception;
@end

NSString *const JSPropertyDescriptorWritableKey = @"writable";
NSString *const JSPropertyDescriptorEnumerableKey = @"enumerable";
NSString *const JSPropertyDescriptorConfigurableKey = @"configurable";
NSString *const JSPropertyDescriptorValueKey = @"value";
NSString *const JSPropertyDescriptorGetKey = @"get";
NSString *const JSPropertyDescriptorSetKey = @"set";

static NSMapTable *pointerTable(void)
{
	return [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsOpaqueMemory | NSPointerFunctionsOpaquePersonality
	    valueOptions:NSPointerFunctionsStrongMemory];
}

static JSValueRef getNamed(JSContextRef ctx, JSObjectRef object, const char *name)
{
	JSStringRef key = JSStringCreateWithUTF8CString(name);
	JSValueRef value = JSObjectGetProperty(ctx, object, key, NULL);

	JSStringRelease(key);
	return value;
}

static void setNamed(JSContextRef ctx, JSObjectRef object, const char *name, JSValueRef value)
{
	JSStringRef key = JSStringCreateWithUTF8CString(name);

	JSObjectSetProperty(ctx, object, key, value, kJSPropertyAttributeNone, NULL);
	JSStringRelease(key);
}

static double numberNamed(JSContextRef ctx, JSValueRef value, const char *name)
{
	JSObjectRef object = JSValueToObject(ctx, value, NULL);

	return object ? JSValueToNumber(ctx, getNamed(ctx, object, name), NULL) : 0;
}

/* JavaScript to Objective-C */

static id objectFromValue(JSContext *context, JSValueRef value, NSMapTable *seen)
{
	JSGlobalContextRef ctx = context.JSGlobalContextRef;
	JSObjectRef object;
	id result;

	switch (JSValueGetType(ctx, value)) {
	case kJSTypeUndefined:
		return nil;
	case kJSTypeNull:
		return [NSNull null];
	case kJSTypeBoolean:
		return [NSNumber numberWithBool:JSValueToBoolean(ctx, value)];
	case kJSTypeNumber:
		return [NSNumber numberWithDouble:JSValueToNumber(ctx, value, NULL)];
	case kJSTypeString: {
		JSStringRef string = JSValueToStringCopy(ctx, value, NULL);

		result = JSCStringToNSString(string);
		if (string != NULL)
			JSStringRelease(string);
		return result;
	}
	case kJSTypeSymbol:
		return nil;
	case kJSTypeBigInt:
		return [NSNumber numberWithDouble:JSValueToNumber(ctx, value, NULL)];
	case kJSTypeObject:
		break;
	}
	result = JSCUnwrapObject(context, value);
	if (result != nil)
		return result;
	object = (JSObjectRef)value;
	if (JSValueIsDate(ctx, value))
		return [NSDate dateWithTimeIntervalSince1970:JSValueToNumber(ctx, value, NULL) / 1000.0];
	result = [seen objectForKey:(__bridge id)(void *)object];
	if (result != nil)
		return result;
	if (JSValueIsArray(ctx, value)) {
		unsigned length = (unsigned)JSValueToNumber(ctx, getNamed(ctx, object, "length"), NULL);
		NSMutableArray *array = [NSMutableArray arrayWithCapacity:length];
		unsigned i;

		[seen setObject:array forKey:(__bridge id)(void *)object];
		for (i = 0; i < length; i++) {
			id element = objectFromValue(context, JSObjectGetPropertyAtIndex(ctx, object, i, NULL), seen);

			[array addObject:element ? element : [NSNull null]];
		}
		return array;
	} else {
		JSPropertyNameArrayRef names = JSObjectCopyPropertyNames(ctx, object);
		size_t count = JSPropertyNameArrayGetCount(names), i;
		NSMutableDictionary *dictionary = [NSMutableDictionary dictionaryWithCapacity:count];

		[seen setObject:dictionary forKey:(__bridge id)(void *)object];
		for (i = 0; i < count; i++) {
			JSStringRef name = JSPropertyNameArrayGetNameAtIndex(names, i);
			id element = objectFromValue(context, JSObjectGetProperty(ctx, object, name, NULL), seen);

			if (element != nil)
				dictionary[JSCStringToNSString(name)] = element;
		}
		JSPropertyNameArrayRelease(names);
		return dictionary;
	}
}

id JSCObjectFromValue(JSContext *context, JSValueRef value)
{
	return objectFromValue(context, value, pointerTable());
}

/* Objective-C to JavaScript */

static BOOL isBoolean(NSNumber *number)
{
	if (number == (id)kCFBooleanTrue || number == (id)kCFBooleanFalse)
		return YES;
	return CFGetTypeID((__bridge CFTypeRef)number) == CFBooleanGetTypeID();
}

static JSValueRef valueFromObject(JSContext *context, id object, NSMapTable *seen)
{
	JSGlobalContextRef ctx = context.JSGlobalContextRef;
	JSValueRef known;

	if (object == nil)
		return JSValueMakeUndefined(ctx);
	if ([object isKindOfClass:[JSValue class]])
		return ((JSValue *)object).JSValueRef;
	if ([object isKindOfClass:[NSNull class]])
		return JSValueMakeNull(ctx);
	if ([object isKindOfClass:[NSString class]]) {
		JSStringRef string = JSCStringCreate(object);
		JSValueRef value = JSValueMakeString(ctx, string);

		JSStringRelease(string);
		return value;
	}
	if ([object isKindOfClass:[NSNumber class]]) {
		if (isBoolean(object))
			return JSValueMakeBoolean(ctx, [object boolValue]);
		return JSValueMakeNumber(ctx, [object doubleValue]);
	}
	if ([object isKindOfClass:[NSDate class]]) {
		JSValueRef time = JSValueMakeNumber(ctx, [object timeIntervalSince1970] * 1000.0);

		return JSObjectMakeDate(ctx, 1, &time, NULL);
	}
	if (JSCIsBlock(object))
		return JSCWrapBlock(context, object);
	known = (__bridge JSValueRef)[seen objectForKey:object];
	if (known != NULL)
		return known;
	if ([object isKindOfClass:[NSArray class]]) {
		JSObjectRef array = JSObjectMakeArray(ctx, 0, NULL, NULL);
		NSUInteger i = 0;

		[seen setObject:(__bridge id)(void *)array forKey:object];
		for (id element in (NSArray *)object)
			JSObjectSetPropertyAtIndex(ctx, array, (unsigned)i++, valueFromObject(context, element, seen), NULL);
		return array;
	}
	if ([object isKindOfClass:[NSDictionary class]]) {
		JSObjectRef result = JSObjectMake(ctx, NULL, NULL);

		[seen setObject:(__bridge id)(void *)result forKey:object];
		for (id key in (NSDictionary *)object) {
			JSStringRef name = JSCStringCreate([key description]);

			JSObjectSetProperty(ctx, result, name, valueFromObject(context, object[key], seen),
			    kJSPropertyAttributeNone, NULL);
			JSStringRelease(name);
		}
		return result;
	}
	return JSCWrapObject(context, object);
}

JSValueRef JSCValueFromObject(JSContext *context, id object)
{
	NSMapTable *seen = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsObjectPointerPersonality
	    valueOptions:NSPointerFunctionsOpaqueMemory | NSPointerFunctionsOpaquePersonality];

	return valueFromObject(context, object, seen);
}

/* The structures of JSValue's StructSupport, and NSRange */

JSValueRef JSCValueFromStruct(JSContext *context, const char *type, const void *bytes)
{
	JSGlobalContextRef ctx = context.JSGlobalContextRef;
	JSObjectRef object;

	if (strncmp(type, "{CGPoint=", 9) == 0) {
		const CGPoint *p = bytes;

		object = JSObjectMake(ctx, NULL, NULL);
		setNamed(ctx, object, "x", JSValueMakeNumber(ctx, p->x));
		setNamed(ctx, object, "y", JSValueMakeNumber(ctx, p->y));
		return object;
	}
	if (strncmp(type, "{CGSize=", 8) == 0) {
		const CGSize *s = bytes;

		object = JSObjectMake(ctx, NULL, NULL);
		setNamed(ctx, object, "width", JSValueMakeNumber(ctx, s->width));
		setNamed(ctx, object, "height", JSValueMakeNumber(ctx, s->height));
		return object;
	}
	if (strncmp(type, "{CGRect=", 8) == 0) {
		const CGRect *r = bytes;

		object = JSObjectMake(ctx, NULL, NULL);
		setNamed(ctx, object, "x", JSValueMakeNumber(ctx, r->origin.x));
		setNamed(ctx, object, "y", JSValueMakeNumber(ctx, r->origin.y));
		setNamed(ctx, object, "width", JSValueMakeNumber(ctx, r->size.width));
		setNamed(ctx, object, "height", JSValueMakeNumber(ctx, r->size.height));
		return object;
	}
	if (strncmp(type, "{_NSRange=", 10) == 0) {
		const NSRange *r = bytes;

		object = JSObjectMake(ctx, NULL, NULL);
		setNamed(ctx, object, "location", JSValueMakeNumber(ctx, r->location));
		setNamed(ctx, object, "length", JSValueMakeNumber(ctx, r->length));
		return object;
	}
	return JSValueMakeUndefined(ctx);
}

BOOL JSCStructFromValue(JSContext *context, JSValueRef value, const char *type, void *bytes)
{
	JSGlobalContextRef ctx = context.JSGlobalContextRef;

	if (strncmp(type, "{CGPoint=", 9) == 0) {
		*(CGPoint *)bytes = CGPointMake(numberNamed(ctx, value, "x"), numberNamed(ctx, value, "y"));
		return YES;
	}
	if (strncmp(type, "{CGSize=", 8) == 0) {
		*(CGSize *)bytes = CGSizeMake(numberNamed(ctx, value, "width"), numberNamed(ctx, value, "height"));
		return YES;
	}
	if (strncmp(type, "{CGRect=", 8) == 0) {
		*(CGRect *)bytes = CGRectMake(numberNamed(ctx, value, "x"), numberNamed(ctx, value, "y"),
		    numberNamed(ctx, value, "width"), numberNamed(ctx, value, "height"));
		return YES;
	}
	if (strncmp(type, "{_NSRange=", 10) == 0) {
		*(NSRange *)bytes = NSMakeRange((NSUInteger)numberNamed(ctx, value, "location"),
		    (NSUInteger)numberNamed(ctx, value, "length"));
		return YES;
	}
	return NO;
}

@implementation JSValue {
	JSContext *_context;
	JSValueRef _value;
}

- (instancetype)initWithValue:(JSValueRef)value inContext:(JSContext *)context
{
	if (context == nil)
		return nil;
	if ((self = [super init])) {
		_context = context;
		_value = value ? value : JSValueMakeUndefined(context.JSGlobalContextRef);
		JSValueProtect(context.JSGlobalContextRef, _value);
	}
	return self;
}

- (void)dealloc
{
	if (_context != nil)
		JSValueUnprotect(_context.JSGlobalContextRef, _value);
}

- (JSContext *)context
{
	return _context;
}

- (JSValueRef)JSValueRef
{
	return _value;
}

- (JSGlobalContextRef)ctx
{
	return _context.JSGlobalContextRef;
}

/* An exception of the C API goes to the context's handler. */
- (BOOL)reported:(JSValueRef)exception
{
	if (exception == NULL)
		return NO;
	[_context notifyException:exception];
	return YES;
}

- (JSValue *)resultOf:(JSValueRef)value exception:(JSValueRef)exception
{
	if ([self reported:exception] || value == NULL)
		return [JSValue valueWithUndefinedInContext:_context];
	return [JSValue valueWithJSValueRef:value inContext:_context];
}

+ (JSValue *)valueWithJSValueRef:(JSValueRef)value inContext:(JSContext *)context
{
	return [[self alloc] initWithValue:value inContext:context];
}

+ (JSValue *)valueWithObject:(id)value inContext:(JSContext *)context
{
	if (context == nil)
		return nil;
	return [self valueWithJSValueRef:JSCValueFromObject(context, value) inContext:context];
}

+ (JSValue *)valueWithBool:(BOOL)value inContext:(JSContext *)context
{
	return [self valueWithJSValueRef:JSValueMakeBoolean(context.JSGlobalContextRef, value) inContext:context];
}

+ (JSValue *)valueWithDouble:(double)value inContext:(JSContext *)context
{
	return [self valueWithJSValueRef:JSValueMakeNumber(context.JSGlobalContextRef, value) inContext:context];
}

+ (JSValue *)valueWithInt32:(int32_t)value inContext:(JSContext *)context
{
	return [self valueWithDouble:value inContext:context];
}

+ (JSValue *)valueWithUInt32:(uint32_t)value inContext:(JSContext *)context
{
	return [self valueWithDouble:value inContext:context];
}

+ (JSValue *)valueWithNewObjectInContext:(JSContext *)context
{
	return [self valueWithJSValueRef:JSObjectMake(context.JSGlobalContextRef, NULL, NULL) inContext:context];
}

+ (JSValue *)valueWithNewArrayInContext:(JSContext *)context
{
	return [self valueWithJSValueRef:JSObjectMakeArray(context.JSGlobalContextRef, 0, NULL, NULL) inContext:context];
}

+ (JSValue *)valueWithNewRegularExpressionFromPattern:(NSString *)pattern flags:(NSString *)flags inContext:(JSContext *)context
{
	JSGlobalContextRef ctx = context.JSGlobalContextRef;
	JSStringRef p = JSCStringCreate(pattern ? pattern : @"");
	JSStringRef f = JSCStringCreate(flags ? flags : @"");
	JSValueRef arguments[2] = { JSValueMakeString(ctx, p), JSValueMakeString(ctx, f) };
	JSValueRef exception = NULL;
	JSObjectRef regExp = JSObjectMakeRegExp(ctx, 2, arguments, &exception);

	JSStringRelease(p);
	JSStringRelease(f);
	if (exception != NULL) {
		[context notifyException:exception];
		return [self valueWithUndefinedInContext:context];
	}
	return [self valueWithJSValueRef:regExp inContext:context];
}

+ (JSValue *)valueWithNewErrorFromMessage:(NSString *)message inContext:(JSContext *)context
{
	JSGlobalContextRef ctx = context.JSGlobalContextRef;
	JSStringRef m = JSCStringCreate(message ? message : @"");
	JSValueRef argument = JSValueMakeString(ctx, m);
	JSObjectRef error = JSObjectMakeError(ctx, 1, &argument, NULL);

	JSStringRelease(m);
	return [self valueWithJSValueRef:error inContext:context];
}

+ (JSValue *)valueWithNewPromiseInContext:(JSContext *)context fromExecutor:(void (^)(JSValue *, JSValue *))callback
{
	JSObjectRef resolve = NULL, reject = NULL;
	JSValueRef exception = NULL;
	JSObjectRef promise = JSObjectMakeDeferredPromise(context.JSGlobalContextRef, &resolve, &reject, &exception);

	if (exception != NULL || promise == NULL) {
		if (exception != NULL)
			[context notifyException:exception];
		return [self valueWithUndefinedInContext:context];
	}
	if (callback != nil) {
		JSValue *resolveValue = [self valueWithJSValueRef:resolve inContext:context];
		JSValue *rejectValue = [self valueWithJSValueRef:reject inContext:context];
		JSCCallFrame frame = { context, NULL, NULL, 0, NULL, NULL };

		JSCPushFrame(&frame);
		callback(resolveValue, rejectValue);
		JSCPopFrame(&frame);
		exception = [context takeException];
		if (exception != NULL)
			[rejectValue callWithArguments:@[[JSValue valueWithJSValueRef:exception inContext:context]]];
	}
	return [self valueWithJSValueRef:promise inContext:context];
}

+ (JSValue *)valueWithNewPromiseResolvedWithResult:(id)result inContext:(JSContext *)context
{
	return [self valueWithNewPromiseInContext:context fromExecutor:^(JSValue *resolve, JSValue *reject) {
		[resolve callWithArguments:@[result ? result : [JSValue valueWithUndefinedInContext:context]]];
	}];
}

+ (JSValue *)valueWithNewPromiseRejectedWithReason:(id)reason inContext:(JSContext *)context
{
	return [self valueWithNewPromiseInContext:context fromExecutor:^(JSValue *resolve, JSValue *reject) {
		[reject callWithArguments:@[reason ? reason : [JSValue valueWithUndefinedInContext:context]]];
	}];
}

+ (JSValue *)valueWithNewSymbolFromDescription:(NSString *)description inContext:(JSContext *)context
{
	JSStringRef d = JSCStringCreate(description ? description : @"");
	JSValueRef symbol = JSValueMakeSymbol(context.JSGlobalContextRef, d);

	JSStringRelease(d);
	return [self valueWithJSValueRef:symbol inContext:context];
}

+ (JSValue *)bigIntOrNil:(JSValueRef)value exception:(JSValueRef)exception inContext:(JSContext *)context
{
	if (exception != NULL) {
		[context notifyException:exception];
		return nil;
	}
	return value ? [self valueWithJSValueRef:value inContext:context] : nil;
}

+ (JSValue *)valueWithNewBigIntFromString:(NSString *)string inContext:(JSContext *)context
{
	JSStringRef s = JSCStringCreate(string ? string : @"");
	JSValueRef exception = NULL;
	JSValueRef value = JSBigIntCreateWithString(context.JSGlobalContextRef, s, &exception);

	JSStringRelease(s);
	return [self bigIntOrNil:value exception:exception inContext:context];
}

+ (JSValue *)valueWithNewBigIntFromInt64:(int64_t)int64 inContext:(JSContext *)context
{
	JSValueRef exception = NULL;
	JSValueRef value = JSBigIntCreateWithInt64(context.JSGlobalContextRef, int64, &exception);

	return [self bigIntOrNil:value exception:exception inContext:context];
}

+ (JSValue *)valueWithNewBigIntFromUInt64:(uint64_t)uint64 inContext:(JSContext *)context
{
	JSValueRef exception = NULL;
	JSValueRef value = JSBigIntCreateWithUInt64(context.JSGlobalContextRef, uint64, &exception);

	return [self bigIntOrNil:value exception:exception inContext:context];
}

+ (JSValue *)valueWithNewBigIntFromDouble:(double)number inContext:(JSContext *)context
{
	JSValueRef exception = NULL;
	JSValueRef value = JSBigIntCreateWithDouble(context.JSGlobalContextRef, number, &exception);

	return [self bigIntOrNil:value exception:exception inContext:context];
}

+ (JSValue *)valueWithNullInContext:(JSContext *)context
{
	return [self valueWithJSValueRef:JSValueMakeNull(context.JSGlobalContextRef) inContext:context];
}

+ (JSValue *)valueWithUndefinedInContext:(JSContext *)context
{
	return [self valueWithJSValueRef:JSValueMakeUndefined(context.JSGlobalContextRef) inContext:context];
}

- (id)toObject
{
	return JSCObjectFromValue(_context, _value);
}

- (id)toObjectOfClass:(Class)expectedClass
{
	id object = [self toObject];

	return [object isKindOfClass:expectedClass] ? object : nil;
}

- (BOOL)toBool
{
	return JSValueToBoolean(self.ctx, _value);
}

- (double)toDouble
{
	JSValueRef exception = NULL;
	double result = JSValueToNumber(self.ctx, _value, &exception);

	return [self reported:exception] ? NAN : result;
}

- (int32_t)toInt32
{
	JSValueRef exception = NULL;
	int32_t result = JSValueToInt32(self.ctx, _value, &exception);

	return [self reported:exception] ? 0 : result;
}

- (uint32_t)toUInt32
{
	JSValueRef exception = NULL;
	uint32_t result = JSValueToUInt32(self.ctx, _value, &exception);

	return [self reported:exception] ? 0 : result;
}

- (int64_t)toInt64
{
	JSValueRef exception = NULL;
	int64_t result = JSValueToInt64(self.ctx, _value, &exception);

	return [self reported:exception] ? 0 : result;
}

- (uint64_t)toUInt64
{
	JSValueRef exception = NULL;
	uint64_t result = JSValueToUInt64(self.ctx, _value, &exception);

	return [self reported:exception] ? 0 : result;
}

- (NSNumber *)toNumber
{
	JSValueRef exception = NULL;
	double result = JSValueToNumber(self.ctx, _value, &exception);

	if ([self reported:exception])
		return nil;
	if (JSValueIsBoolean(self.ctx, _value))
		return [NSNumber numberWithBool:result != 0];
	return [NSNumber numberWithDouble:result];
}

- (NSString *)toString
{
	JSValueRef exception = NULL;
	JSStringRef string = JSValueToStringCopy(self.ctx, _value, &exception);
	NSString *result;

	if ([self reported:exception])
		return nil;
	result = JSCStringToNSString(string);
	JSStringRelease(string);
	return result;
}

- (NSDate *)toDate
{
	JSValueRef exception = NULL;
	double milliseconds = JSValueToNumber(self.ctx, _value, &exception);

	if ([self reported:exception] || isnan(milliseconds))
		return nil;
	return [NSDate dateWithTimeIntervalSince1970:milliseconds / 1000.0];
}

- (NSArray *)toArray
{
	JSGlobalContextRef ctx = self.ctx;
	id object;

	if (!JSValueIsObject(ctx, _value))
		return nil;
	object = [self toObject];
	if ([object isKindOfClass:[NSArray class]])
		return object;
	if (JSValueIsArray(ctx, _value))
		return object;
	/* an array-like object: its length and indices */
	{
		JSObjectRef array = (JSObjectRef)_value;
		unsigned length = (unsigned)JSValueToNumber(ctx, getNamed(ctx, array, "length"), NULL);
		NSMutableArray *result = [NSMutableArray arrayWithCapacity:length];
		unsigned i;

		for (i = 0; i < length; i++) {
			id element = JSCObjectFromValue(_context, JSObjectGetPropertyAtIndex(ctx, array, i, NULL));

			[result addObject:element ? element : [NSNull null]];
		}
		return result;
	}
}

- (NSDictionary *)toDictionary
{
	id object;

	if (!JSValueIsObject(self.ctx, _value))
		return nil;
	object = [self toObject];
	return [object isKindOfClass:[NSDictionary class]] ? object : nil;
}

- (BOOL)isUndefined
{
	return JSValueIsUndefined(self.ctx, _value);
}

- (BOOL)isNull
{
	return JSValueIsNull(self.ctx, _value);
}

- (BOOL)isBoolean
{
	return JSValueIsBoolean(self.ctx, _value);
}

- (BOOL)isNumber
{
	return JSValueIsNumber(self.ctx, _value);
}

- (BOOL)isString
{
	return JSValueIsString(self.ctx, _value);
}

- (BOOL)isObject
{
	return JSValueIsObject(self.ctx, _value);
}

- (BOOL)isArray
{
	return JSValueIsArray(self.ctx, _value);
}

- (BOOL)isDate
{
	return JSValueIsDate(self.ctx, _value);
}

- (BOOL)isSymbol
{
	return JSValueIsSymbol(self.ctx, _value);
}

- (BOOL)isBigInt
{
	return JSValueIsBigInt(self.ctx, _value);
}

- (BOOL)isInstanceOf:(id)value
{
	JSValueRef constructor = JSCValueFromObject(_context, value);
	JSValueRef exception = NULL;
	BOOL result;

	if (!JSValueIsObject(self.ctx, constructor))
		return NO;
	result = JSValueIsInstanceOfConstructor(self.ctx, _value, (JSObjectRef)constructor, &exception);
	return [self reported:exception] ? NO : result;
}

- (BOOL)isEqualToObject:(id)value
{
	return JSValueIsStrictEqual(self.ctx, _value, JSCValueFromObject(_context, value));
}

- (BOOL)isEqualWithTypeCoercionToObject:(id)value
{
	JSValueRef exception = NULL;
	BOOL result = JSValueIsEqual(self.ctx, _value, JSCValueFromObject(_context, value), &exception);

	return [self reported:exception] ? NO : result;
}

- (JSRelationCondition)compareJSValue:(JSValue *)other
{
	JSValueRef exception = NULL;
	JSRelationCondition result = JSValueCompare(self.ctx, _value, other.JSValueRef, &exception);

	return [self reported:exception] ? kJSRelationConditionUndefined : result;
}

- (JSRelationCondition)compareInt64:(int64_t)other
{
	JSValueRef exception = NULL;
	JSRelationCondition result = JSValueCompareInt64(self.ctx, _value, other, &exception);

	return [self reported:exception] ? kJSRelationConditionUndefined : result;
}

- (JSRelationCondition)compareUInt64:(uint64_t)other
{
	JSValueRef exception = NULL;
	JSRelationCondition result = JSValueCompareUInt64(self.ctx, _value, other, &exception);

	return [self reported:exception] ? kJSRelationConditionUndefined : result;
}

- (JSRelationCondition)compareDouble:(double)other
{
	JSValueRef exception = NULL;
	JSRelationCondition result = JSValueCompareDouble(self.ctx, _value, other, &exception);

	return [self reported:exception] ? kJSRelationConditionUndefined : result;
}

/* The arguments of a call, converted; kept alive by the array. */
- (JSValueRef *)argumentsFrom:(NSArray *)arguments count:(size_t *)count holder:(NSMutableArray *)holder
{
	size_t n = arguments.count, i = 0;
	JSValueRef *values = n ? calloc(n, sizeof(JSValueRef)) : NULL;

	for (id argument in arguments) {
		JSValue *value = [JSValue valueWithObject:argument inContext:_context];

		[holder addObject:value];
		values[i++] = value.JSValueRef;
	}
	*count = n;
	return values;
}

- (JSValue *)callWithArguments:(NSArray *)arguments
{
	JSGlobalContextRef ctx = self.ctx;
	NSMutableArray *holder = [NSMutableArray array];
	JSValueRef exception = NULL, result;
	JSValueRef *values;
	size_t count;

	if (!JSValueIsObject(ctx, _value) || !JSObjectIsFunction(ctx, (JSObjectRef)_value)) {
		[self reported:JSCMakeTypeError(ctx, @"the value is not a function")];
		return [JSValue valueWithUndefinedInContext:_context];
	}
	values = [self argumentsFrom:arguments count:&count holder:holder];
	result = JSObjectCallAsFunction(ctx, (JSObjectRef)_value, NULL, count, values, &exception);
	free(values);
	return [self resultOf:result exception:exception];
}

- (JSValue *)constructWithArguments:(NSArray *)arguments
{
	JSGlobalContextRef ctx = self.ctx;
	NSMutableArray *holder = [NSMutableArray array];
	JSValueRef exception = NULL;
	JSValueRef *values;
	JSObjectRef result;
	size_t count;

	if (!JSValueIsObject(ctx, _value) || !JSObjectIsConstructor(ctx, (JSObjectRef)_value)) {
		[self reported:JSCMakeTypeError(ctx, @"the value is not a constructor")];
		return [JSValue valueWithUndefinedInContext:_context];
	}
	values = [self argumentsFrom:arguments count:&count holder:holder];
	result = JSObjectCallAsConstructor(ctx, (JSObjectRef)_value, count, values, &exception);
	free(values);
	return [self resultOf:result exception:exception];
}

- (JSValue *)invokeMethod:(NSString *)method withArguments:(NSArray *)arguments
{
	JSGlobalContextRef ctx = self.ctx;
	NSMutableArray *holder = [NSMutableArray array];
	JSValueRef exception = NULL, function, result;
	JSObjectRef object = JSValueToObject(ctx, _value, &exception);
	JSStringRef name;
	JSValueRef *values;
	size_t count;

	if (object == NULL) {
		[self reported:exception];
		return [JSValue valueWithUndefinedInContext:_context];
	}
	name = JSCStringCreate(method ? method : @"");
	function = JSObjectGetProperty(ctx, object, name, &exception);
	JSStringRelease(name);
	if ([self reported:exception])
		return [JSValue valueWithUndefinedInContext:_context];
	if (!JSValueIsObject(ctx, function) || !JSObjectIsFunction(ctx, (JSObjectRef)function)) {
		[self reported:JSCMakeTypeError(ctx, [NSString stringWithFormat:@"%@ is not a function", method])];
		return [JSValue valueWithUndefinedInContext:_context];
	}
	values = [self argumentsFrom:arguments count:&count holder:holder];
	result = JSObjectCallAsFunction(ctx, (JSObjectRef)function, object, count, values, &exception);
	free(values);
	return [self resultOf:result exception:exception];
}

- (NSString *)description
{
	NSString *string = [self toString];

	return string ? string : [super description];
}

@end

@implementation JSValue (StructSupport)

+ (JSValue *)valueWithPoint:(CGPoint)point inContext:(JSContext *)context
{
	return [self valueWithJSValueRef:JSCValueFromStruct(context, @encode(CGPoint), &point) inContext:context];
}

+ (JSValue *)valueWithRange:(NSRange)range inContext:(JSContext *)context
{
	return [self valueWithJSValueRef:JSCValueFromStruct(context, @encode(NSRange), &range) inContext:context];
}

+ (JSValue *)valueWithRect:(CGRect)rect inContext:(JSContext *)context
{
	return [self valueWithJSValueRef:JSCValueFromStruct(context, @encode(CGRect), &rect) inContext:context];
}

+ (JSValue *)valueWithSize:(CGSize)size inContext:(JSContext *)context
{
	return [self valueWithJSValueRef:JSCValueFromStruct(context, @encode(CGSize), &size) inContext:context];
}

- (CGPoint)toPoint
{
	CGPoint point = CGPointMake(0, 0);

	JSCStructFromValue(self.context, self.JSValueRef, @encode(CGPoint), &point);
	return point;
}

- (NSRange)toRange
{
	NSRange range = NSMakeRange(0, 0);

	JSCStructFromValue(self.context, self.JSValueRef, @encode(NSRange), &range);
	return range;
}

- (CGRect)toRect
{
	CGRect rect = CGRectMake(0, 0, 0, 0);

	JSCStructFromValue(self.context, self.JSValueRef, @encode(CGRect), &rect);
	return rect;
}

- (CGSize)toSize
{
	CGSize size = CGSizeMake(0, 0);

	JSCStructFromValue(self.context, self.JSValueRef, @encode(CGSize), &size);
	return size;
}

@end

@implementation JSValue (PropertyAccess)

/* The object for a property access: an exception for undefined and null. */
- (JSObjectRef)objectForAccess
{
	JSValueRef exception = NULL;
	JSObjectRef object = JSValueToObject(self.ctx, self.JSValueRef, &exception);

	[self reported:exception];
	return object;
}

- (JSValue *)valueForProperty:(JSValueProperty)property
{
	JSObjectRef object = [self objectForAccess];
	JSValueRef exception = NULL, result;

	if (object == NULL)
		return [JSValue valueWithUndefinedInContext:self.context];
	result = JSObjectGetPropertyForKey(self.ctx, object, JSCValueFromObject(self.context, property), &exception);
	return [self resultOf:result exception:exception];
}

- (void)setValue:(id)value forProperty:(JSValueProperty)property
{
	JSObjectRef object = [self objectForAccess];
	JSValueRef exception = NULL;

	if (object == NULL)
		return;
	JSObjectSetPropertyForKey(self.ctx, object, JSCValueFromObject(self.context, property),
	    JSCValueFromObject(self.context, value), kJSPropertyAttributeNone, &exception);
	[self reported:exception];
}

- (BOOL)deleteProperty:(JSValueProperty)property
{
	JSObjectRef object = [self objectForAccess];
	JSValueRef exception = NULL;
	BOOL result;

	if (object == NULL)
		return NO;
	result = JSObjectDeletePropertyForKey(self.ctx, object, JSCValueFromObject(self.context, property), &exception);
	return [self reported:exception] ? NO : result;
}

- (BOOL)hasProperty:(JSValueProperty)property
{
	JSObjectRef object = [self objectForAccess];
	JSValueRef exception = NULL;
	BOOL result;

	if (object == NULL)
		return NO;
	result = JSObjectHasPropertyForKey(self.ctx, object, JSCValueFromObject(self.context, property), &exception);
	return [self reported:exception] ? NO : result;
}

- (void)defineProperty:(JSValueProperty)property descriptor:(id)descriptor
{
	[[self.context.globalObject[@"Object"] valueForProperty:@"defineProperty"]
	    callWithArguments:@[self, property ? property : @"", descriptor ? descriptor : @{}]];
}

- (JSValue *)valueAtIndex:(NSUInteger)index
{
	JSObjectRef object;
	JSValueRef exception = NULL, result;

	if (index > UINT32_MAX - 1)
		return [self valueForProperty:[@(index) stringValue]];
	object = [self objectForAccess];
	if (object == NULL)
		return [JSValue valueWithUndefinedInContext:self.context];
	result = JSObjectGetPropertyAtIndex(self.ctx, object, (unsigned)index, &exception);
	return [self resultOf:result exception:exception];
}

- (void)setValue:(id)value atIndex:(NSUInteger)index
{
	JSObjectRef object;
	JSValueRef exception = NULL;

	if (index > UINT32_MAX - 1) {
		[self setValue:value forProperty:[@(index) stringValue]];
		return;
	}
	object = [self objectForAccess];
	if (object == NULL)
		return;
	JSObjectSetPropertyAtIndex(self.ctx, object, (unsigned)index, JSCValueFromObject(self.context, value), &exception);
	[self reported:exception];
}

@end

@implementation JSValue (SubscriptSupport)

/* A key that is neither a string nor a JSValue (a symbol) is a string. */
static id propertyKey(JSValue *self, id key)
{
	if ([key isKindOfClass:[NSString class]] || [key isKindOfClass:[JSValue class]])
		return key;
	return [[JSValue valueWithObject:key inContext:self.context] toString];
}

- (JSValue *)objectForKeyedSubscript:(id)key
{
	return [self valueForProperty:propertyKey(self, key)];
}

- (JSValue *)objectAtIndexedSubscript:(NSUInteger)index
{
	return [self valueAtIndex:index];
}

- (void)setObject:(id)object forKeyedSubscript:(id)key
{
	[self setValue:object forProperty:propertyKey(self, key)];
}

- (void)setObject:(id)object atIndexedSubscript:(NSUInteger)index
{
	[self setValue:object atIndex:index];
}

@end
