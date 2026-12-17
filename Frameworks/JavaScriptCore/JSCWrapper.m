/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Objective-C in JavaScript.
 *
 * An object JavaScript is given (not a string, number, date, array,
 * dictionary or block) is a wrapper object that keeps it, one per object
 * and context while the wrapper lives. Its prototype chain follows the
 * object's class chain; each prototype holds what the class's protocols
 * that adopt JSExport declare: methods (named from their selector,
 * "doFoo:withBar:" as doFooWithBar, or as JSExportAs names them) and
 * properties (accessors). A Class is wrapped the same way, with the
 * protocols' class methods. A block is a function. Calls go through
 * libffi with the method's or the block's type encoding: arguments
 * converted for their declared class (JSValue, NSString, NSNumber, NSArray,
 * NSDictionary, NSDate, or any object), numbers, booleans, selectors and
 * the CGPoint, CGSize, CGRect and NSRange structures; the result back.
 * While a call runs, +[JSContext currentContext] and the others describe
 * it; an exception the callee puts in the context is thrown on return.
 */

#import <objc/runtime.h>
#import <ffi/ffi.h>
#import "JSCInternal.h"

extern void *_NSConcreteGlobalBlock[32];
extern void *_NSConcreteMallocBlock[32];
extern void *_NSConcreteStackBlock[32];
extern const char *_Block_signature(void *block);
extern const char *_protocol_getMethodTypeEncoding(Protocol *proto, SEL sel, BOOL isRequiredMethod, BOOL isInstanceMethod);
extern objc_property_t *protocol_copyPropertyList2(Protocol *proto, unsigned int *outCount,
    BOOL isRequiredProperty, BOOL isInstanceProperty);

struct JSCBlockLayout {
	void *isa;
	int flags;
	int reserved;
	void *invoke;
	void *descriptor;
};

/* A method, a property's getter or setter, of the protocols. */
@interface JSCCallable : NSObject
@property (nonatomic) SEL selector;
@property (nonatomic, copy) NSString *types;	/* the protocol's, with class names */
@end

@implementation JSCCallable
@end

static JSClassRef objectClass, callableClass, blockClass;

BOOL JSCIsBlock(id object)
{
	Class isa;

	if (object == nil)
		return NO;
	isa = object_getClass(object);
	return isa == (__bridge Class)(void *)_NSConcreteGlobalBlock ||
	    isa == (__bridge Class)(void *)_NSConcreteMallocBlock ||
	    isa == (__bridge Class)(void *)_NSConcreteStackBlock;
}

static void releasePrivate(JSObjectRef object)
{
	void *private = JSObjectGetPrivate(object);

	if (private != NULL)
		CFRelease(private);
}

id JSCUnwrapObject(JSContext *context, JSValueRef value)
{
	JSGlobalContextRef ctx = context.JSGlobalContextRef;

	if (objectClass == NULL || !JSValueIsObject(ctx, value))
		return nil;
	if (JSValueIsObjectOfClass(ctx, value, objectClass) || JSValueIsObjectOfClass(ctx, value, blockClass))
		return (__bridge id)JSObjectGetPrivate((JSObjectRef)value);
	return nil;
}

/* Type encodings */

static const char *skipQualifiers(const char *t)
{
	while (*t && strchr("rnNoORVAj", *t))
		t++;
	return t;
}

/* The end of the type at t (no offset digits). */
static const char *skipType(const char *t)
{
	int depth;
	char open, close;

	t = skipQualifiers(t);
	switch (*t) {
	case '@':
		t++;
		if (*t == '"') {
			t = strchr(t + 1, '"');
			return t ? t + 1 : "";
		}
		if (*t == '?') {
			t++;
			if (*t == '<') {
				for (depth = 0; *t; t++) {
					if (*t == '<')
						depth++;
					else if (*t == '>' && --depth == 0)
						return t + 1;
				}
			}
		}
		return t;
	case '^':
		return skipType(t + 1);
	case 'b':
		t++;
		while (*t >= '0' && *t <= '9')
			t++;
		return t;
	case '{': case '(': case '[':
		open = *t;
		close = open == '{' ? '}' : open == '(' ? ')' : ']';
		for (depth = 0; *t; t++) {
			if (*t == open)
				depth++;
			else if (*t == close && --depth == 0)
				return t + 1;
		}
		return t;
	case '\0':
		return t;
	default:
		return t + 1;
	}
}

static const char *skipOffset(const char *t)
{
	if (*t == '-')
		t++;
	while (*t >= '0' && *t <= '9')
		t++;
	return t;
}

/* The types of a method or block encoding: the result's, then each argument's. */
static NSArray<NSString *> *splitTypes(const char *encoding)
{
	NSMutableArray *types = [NSMutableArray array];
	const char *t = encoding;

	while (t && *t) {
		const char *start = skipQualifiers(t), *end = skipType(t);

		if (end == start)
			break;
		[types addObject:[[NSString alloc] initWithBytes:start length:end - start encoding:NSUTF8StringEncoding]];
		t = skipOffset(end);
	}
	return types;
}

/* The libffi type of an encoding; structures are made, and kept in pool. */
static ffi_type *ffiType(const char *t, NSMutableArray *pool)
{
	switch (*t) {
	case 'c': return &ffi_type_sint8;
	case 'C': return &ffi_type_uint8;
	case 'B': return &ffi_type_uint8;
	case 's': return &ffi_type_sint16;
	case 'S': return &ffi_type_uint16;
	case 'i': return &ffi_type_sint32;
	case 'I': return &ffi_type_uint32;
	case 'l': return &ffi_type_sint32;
	case 'L': return &ffi_type_uint32;
	case 'q': return &ffi_type_sint64;
	case 'Q': return &ffi_type_uint64;
	case 'f': return &ffi_type_float;
	case 'd': return &ffi_type_double;
	case 'v': return &ffi_type_void;
	case '{': {
		const char *f = strchr(t, '='), *end = skipType(t) - 1;
		NSMutableArray *fields = [NSMutableArray array];
		NSMutableData *storage;
		ffi_type *type, **elements;
		NSUInteger i;

		if (f == NULL)
			return NULL;
		for (f++; f < end; f = skipType(f)) {
			ffi_type *field = ffiType(skipQualifiers(f), pool);

			if (field == NULL)
				return NULL;
			[fields addObject:[NSValue valueWithPointer:field]];
		}
		storage = [NSMutableData dataWithLength:sizeof(ffi_type) + (fields.count + 1) * sizeof(ffi_type *)];
		[pool addObject:storage];
		type = storage.mutableBytes;
		elements = (ffi_type **)(type + 1);
		for (i = 0; i < fields.count; i++)
			elements[i] = [fields[i] pointerValue];
		elements[i] = NULL;
		type->size = 0;
		type->alignment = 0;
		type->type = FFI_TYPE_STRUCT;
		type->elements = elements;
		return type;
	}
	case '@': case '#': case ':': case '*': case '^':
		return &ffi_type_pointer;
	default:
		return NULL;	/* unions, arrays, bit fields */
	}
}

/* The class an object argument is declared with (@"NSString"), or nil. */
static Class declaredClass(NSString *type)
{
	NSRange quote;

	if (type.length < 4 || [type characterAtIndex:1] != '"')
		return Nil;
	quote = NSMakeRange(2, type.length - 3);
	return NSClassFromString([type substringWithRange:quote]);
}

static id objectArgument(JSContext *context, JSValueRef value, NSString *type)
{
	Class cls = declaredClass(type);
	JSValue *jsValue;
	id object;

	if (cls == Nil)
		return JSCObjectFromValue(context, value);
	jsValue = [JSValue valueWithJSValueRef:value inContext:context];
	if (cls == [JSValue class])
		return jsValue;
	if (jsValue.isUndefined || jsValue.isNull)
		return nil;
	if (cls == [NSString class])
		return [jsValue toString];
	if (cls == [NSNumber class])
		return [jsValue toNumber];
	if (cls == [NSArray class] || cls == [NSMutableArray class])
		return [jsValue toArray];
	if (cls == [NSDictionary class] || cls == [NSMutableDictionary class])
		return [jsValue toDictionary];
	if (cls == [NSDate class])
		return [jsValue toDate];
	object = JSCObjectFromValue(context, value);
	return [object isKindOfClass:cls] ? object : nil;
}

/* One argument into its buffer. */
static BOOL setArgument(JSContext *context, JSValueRef value, NSString *type, void *buffer, NSMutableArray *holder)
{
	JSGlobalContextRef ctx = context.JSGlobalContextRef;
	const char *t = type.UTF8String;
	double number;

	switch (*t) {
	case '@': {
		id object;

		if (t[1] == '?') {
			object = JSCObjectFromValue(context, value);
			if (!JSCIsBlock(object))
				object = nil;
		} else {
			object = objectArgument(context, value, type);
		}
		if (object != nil)
			[holder addObject:object];
		*(__unsafe_unretained id *)buffer = object;
		return YES;
	}
	case '#': {
		id object = JSCObjectFromValue(context, value);

		*(__unsafe_unretained Class *)buffer = object_isClass(object) ? (Class)object : Nil;
		return YES;
	}
	case ':': {
		JSValue *jsValue = [JSValue valueWithJSValueRef:value inContext:context];

		*(SEL *)buffer = (jsValue.isUndefined || jsValue.isNull) ? NULL : NSSelectorFromString([jsValue toString]);
		return YES;
	}
	case '*': {
		JSValue *jsValue = [JSValue valueWithJSValueRef:value inContext:context];
		NSData *bytes;

		if (jsValue.isUndefined || jsValue.isNull) {
			*(const char **)buffer = NULL;
			return YES;
		}
		bytes = [[jsValue toString] dataUsingEncoding:NSUTF8StringEncoding];
		bytes = [NSMutableData dataWithData:bytes];
		[(NSMutableData *)bytes appendBytes:"" length:1];
		[holder addObject:bytes];
		*(const char **)buffer = bytes.bytes;
		return YES;
	}
	case '^':
		*(void **)buffer = NULL;
		return YES;
	case '{':
		return JSCStructFromValue(context, value, t, buffer);
	case 'B':
		*(uint8_t *)buffer = JSValueToBoolean(ctx, value);
		return YES;
	case 'c':
		*(int8_t *)buffer = JSValueIsBoolean(ctx, value) ? JSValueToBoolean(ctx, value)
		    : (int8_t)JSValueToNumber(ctx, value, NULL);
		return YES;
	}
	number = JSValueToNumber(ctx, value, NULL);
	if (isnan(number))
		number = 0;
	switch (*t) {
	case 'C': *(uint8_t *)buffer = (uint8_t)number; return YES;
	case 's': *(int16_t *)buffer = (int16_t)number; return YES;
	case 'S': *(uint16_t *)buffer = (uint16_t)number; return YES;
	case 'i': case 'l': *(int32_t *)buffer = (int32_t)number; return YES;
	case 'I': case 'L': *(uint32_t *)buffer = (uint32_t)number; return YES;
	case 'q': *(int64_t *)buffer = (int64_t)number; return YES;
	case 'Q': *(uint64_t *)buffer = (uint64_t)number; return YES;
	case 'f': *(float *)buffer = (float)number; return YES;
	case 'd': *(double *)buffer = number; return YES;
	}
	return NO;
}

static JSValueRef resultValue(JSContext *context, NSString *type, void *buffer, BOOL retained)
{
	JSGlobalContextRef ctx = context.JSGlobalContextRef;
	const char *t = type.UTF8String;

	switch (*t) {
	case 'v':
		return JSValueMakeUndefined(ctx);
	case '@': case '#': {
		void *pointer = *(void **)buffer;
		id object = retained ? CFBridgingRelease(pointer) : (__bridge id)pointer;

		return JSCValueFromObject(context, object);
	}
	case ':': {
		SEL sel = *(SEL *)buffer;

		return sel ? JSCValueFromObject(context, NSStringFromSelector(sel)) : JSValueMakeNull(ctx);
	}
	case '*': {
		const char *string = *(const char **)buffer;

		return string ? JSCValueFromObject(context, @(string)) : JSValueMakeNull(ctx);
	}
	case '{':
		return JSCValueFromStruct(context, t, buffer);
	case 'B': return JSValueMakeBoolean(ctx, *(uint8_t *)buffer != 0);
	case 'c': return JSValueMakeBoolean(ctx, *(int8_t *)buffer != 0);	/* BOOL */
	case 'C': return JSValueMakeNumber(ctx, *(uint8_t *)buffer);
	case 's': return JSValueMakeNumber(ctx, *(int16_t *)buffer);
	case 'S': return JSValueMakeNumber(ctx, *(uint16_t *)buffer);
	case 'i': case 'l': return JSValueMakeNumber(ctx, *(int32_t *)buffer);
	case 'I': case 'L': return JSValueMakeNumber(ctx, *(uint32_t *)buffer);
	case 'q': return JSValueMakeNumber(ctx, (double)*(int64_t *)buffer);
	case 'Q': return JSValueMakeNumber(ctx, (double)*(uint64_t *)buffer);
	case 'f': return JSValueMakeNumber(ctx, *(float *)buffer);
	case 'd': return JSValueMakeNumber(ctx, *(double *)buffer);
	}
	return JSValueMakeUndefined(ctx);
}

/* Methods of the init, copy, mutableCopy and new families return their result retained. */
static BOOL returnsRetained(SEL sel)
{
	const char *name = sel ? sel_getName(sel) : "";
	static const char *const families[] = { "init", "copy", "mutableCopy", "new", "alloc" };
	size_t i, n;

	while (*name == '_')
		name++;
	for (i = 0; i < sizeof(families) / sizeof(families[0]); i++) {
		n = strlen(families[i]);
		if (strncmp(name, families[i], n) == 0 && !(name[n] >= 'a' && name[n] <= 'z'))
			return YES;
	}
	return NO;
}

/*
 * A call: target and selector for a method (the function is its IMP), the
 * block itself for a block. The JavaScript arguments fill the parameters
 * after those; missing ones are undefined.
 */
static JSValueRef invoke(JSContext *context, const char *encoding, void *function, id target, SEL sel,
    size_t argc, const JSValueRef argv[], JSValueRef *exception)
{
	JSGlobalContextRef ctx = context.JSGlobalContextRef;
	NSArray<NSString *> *types = splitTypes(encoding);
	NSMutableArray *pool = [NSMutableArray array], *holder = [NSMutableArray array];
	size_t fixed = sel ? 2 : 1, count, i;
	ffi_type *resultType, **argumentTypes;
	void **values;
	NSMutableData *storage;
	ffi_cif cif;
	JSValueRef result;
	void *resultBuffer;

	if (types.count < fixed + 1) {
		*exception = JSCMakeTypeError(ctx, @"the function's type encoding is not known");
		return JSValueMakeUndefined(ctx);
	}
	count = types.count - 1;
	resultType = ffiType(types[0].UTF8String, pool);
	argumentTypes = calloc(count, sizeof(ffi_type *));
	values = calloc(count, sizeof(void *));
	for (i = 0; i < count && resultType != NULL; i++) {
		argumentTypes[i] = ffiType(types[i + 1].UTF8String, pool);
		if (argumentTypes[i] == NULL)
			resultType = NULL;
	}
	if (resultType == NULL || ffi_prep_cif(&cif, FFI_DEFAULT_ABI, (unsigned)count, resultType, argumentTypes) != FFI_OK) {
		free(argumentTypes);
		free(values);
		*exception = JSCMakeTypeError(ctx, [NSString stringWithFormat:@"a type of %s is not supported", encoding]);
		return JSValueMakeUndefined(ctx);
	}
	storage = [NSMutableData dataWithLength:(count + 1) * 64 + resultType->size + 16];
	for (i = 0; i < count; i++) {
		values[i] = (char *)storage.mutableBytes + i * 64;
		if (argumentTypes[i]->size > 64) {
			NSMutableData *big = [NSMutableData dataWithLength:argumentTypes[i]->size];

			[pool addObject:big];
			values[i] = big.mutableBytes;
		}
	}
	resultBuffer = (char *)storage.mutableBytes + count * 64;
	*(__unsafe_unretained id *)values[0] = target;
	if (sel)
		*(SEL *)values[1] = sel;
	for (i = fixed; i < count; i++) {
		JSValueRef argument = i - fixed < argc ? argv[i - fixed] : JSValueMakeUndefined(ctx);

		if (!setArgument(context, argument, types[i + 1], values[i], holder)) {
			free(argumentTypes);
			free(values);
			*exception = JSCMakeTypeError(ctx, [NSString stringWithFormat:@"an argument of type %@ is not supported",
			    types[i + 1]]);
			return JSValueMakeUndefined(ctx);
		}
	}
	@autoreleasepool {
		ffi_call(&cif, FFI_FN(function), resultBuffer, values);
		result = resultValue(context, types[0], resultBuffer, sel != NULL && returnsRetained(sel));
		JSValueProtect(ctx, result);
	}
	JSValueUnprotect(ctx, result);
	free(argumentTypes);
	free(values);
	return result;
}

/* A call from JavaScript, with its frame; an exception the callee set is thrown. */
static JSValueRef callInFrame(JSContext *context, JSObjectRef function, JSObjectRef thisObject,
    size_t argc, const JSValueRef argv[], JSValueRef *exception,
    JSValueRef (^body)(JSValueRef *exception))
{
	JSCCallFrame frame = { context, function, thisObject, argc, argv, NULL };
	JSValueRef result, thrown = NULL;

	[context takeException];
	JSCPushFrame(&frame);
	result = body(&thrown);
	JSCPopFrame(&frame);
	if (thrown == NULL)
		thrown = [context takeException];
	if (thrown != NULL) {
		*exception = thrown;
		return JSValueMakeUndefined(context.JSGlobalContextRef);
	}
	return result;
}

static JSValueRef callMethod(JSContextRef ctx, JSObjectRef function, JSObjectRef thisObject,
    size_t argc, const JSValueRef argv[], JSValueRef *exception)
{
	JSContext *context = [JSContext contextForContextRef:ctx];
	JSCCallable *callable = (__bridge JSCCallable *)JSObjectGetPrivate(function);
	id target = thisObject ? JSCUnwrapObject(context, thisObject) : nil;
	Method method;

	if (target == nil || callable == nil) {
		*exception = JSCMakeTypeError(ctx, @"an Objective-C method called on another object");
		return JSValueMakeUndefined(ctx);
	}
	method = class_getInstanceMethod(object_getClass(target), callable.selector);
	if (method == NULL) {
		*exception = JSCMakeTypeError(ctx, [NSString stringWithFormat:@"%@ does not implement %@",
		    NSStringFromClass(object_getClass(target)), NSStringFromSelector(callable.selector)]);
		return JSValueMakeUndefined(ctx);
	}
	return callInFrame(context, function, thisObject, argc, argv, exception, ^JSValueRef(JSValueRef *thrown) {
		const char *types = callable.types.length ? callable.types.UTF8String : method_getTypeEncoding(method);

		return invoke(context, types, (void *)method_getImplementation(method), target, callable.selector,
		    argc, argv, thrown);
	});
}

static JSValueRef callBlock(JSContextRef ctx, JSObjectRef function, JSObjectRef thisObject,
    size_t argc, const JSValueRef argv[], JSValueRef *exception)
{
	JSContext *context = [JSContext contextForContextRef:ctx];
	id block = (__bridge id)JSObjectGetPrivate(function);
	const char *signature = block ? _Block_signature((__bridge void *)block) : NULL;

	if (signature == NULL) {
		*exception = JSCMakeTypeError(ctx, @"the block has no signature");
		return JSValueMakeUndefined(ctx);
	}
	return callInFrame(context, function, thisObject, argc, argv, exception, ^JSValueRef(JSValueRef *thrown) {
		return invoke(context, signature, ((__bridge struct JSCBlockLayout *)block)->invoke, block, NULL,
		    argc, argv, thrown);
	});
}

static void makeClasses(void)
{
	static dispatch_once_t once;

	dispatch_once(&once, ^{
		JSClassDefinition definition = kJSClassDefinitionEmpty;

		definition.className = "ObjCObject";
		definition.finalize = releasePrivate;
		objectClass = JSClassCreate(&definition);

		definition = kJSClassDefinitionEmpty;
		definition.className = "ObjCMethod";
		definition.finalize = releasePrivate;
		definition.callAsFunction = callMethod;
		callableClass = JSClassCreate(&definition);

		definition = kJSClassDefinitionEmpty;
		definition.className = "ObjCBlock";
		definition.finalize = releasePrivate;
		definition.callAsFunction = callBlock;
		blockClass = JSClassCreate(&definition);
	});
}

/* Prototypes */

/* "doFoo:withBar:" -> "doFooWithBar" */
static NSString *javaScriptName(SEL sel)
{
	NSArray<NSString *> *parts = [NSStringFromSelector(sel) componentsSeparatedByString:@":"];
	NSMutableString *name = [NSMutableString string];

	for (NSString *part in parts) {
		if (part.length == 0)
			continue;
		if (name.length == 0)
			[name appendString:part];
		else
			[name appendFormat:@"%@%@", [[part substringToIndex:1] uppercaseString], [part substringFromIndex:1]];
	}
	return name;
}

static JSObjectRef makeCallable(JSGlobalContextRef ctx, SEL sel, const char *types)
{
	JSCCallable *callable = [[JSCCallable alloc] init];
	JSObjectRef function;

	callable.selector = sel;
	callable.types = types ? @(types) : nil;
	function = JSObjectMake(ctx, callableClass, (void *)CFBridgingRetain(callable));
	return function;
}

static void defineAccessor(JSContext *context, JSObjectRef prototype, NSString *name, JSObjectRef getter, JSObjectRef setter)
{
	NSMutableDictionary *descriptor = [NSMutableDictionary dictionary];

	descriptor[JSPropertyDescriptorGetKey] = [JSValue valueWithJSValueRef:getter inContext:context];
	if (setter != NULL)
		descriptor[JSPropertyDescriptorSetKey] = [JSValue valueWithJSValueRef:setter inContext:context];
	descriptor[JSPropertyDescriptorEnumerableKey] = @YES;
	descriptor[JSPropertyDescriptorConfigurableKey] = @YES;
	[[JSValue valueWithJSValueRef:prototype inContext:context] defineProperty:name descriptor:descriptor];
}

/* A property's getter and setter selectors, from its attributes. */
static void accessorsOf(objc_property_t property, SEL *getter, SEL *setter)
{
	NSString *name = @(property_getName(property));
	char *custom;

	custom = property_copyAttributeValue(property, "G");
	*getter = custom ? sel_registerName(custom) : NSSelectorFromString(name);
	free(custom);
	custom = property_copyAttributeValue(property, "R");
	if (custom != NULL) {
		free(custom);
		*setter = NULL;
		return;
	}
	custom = property_copyAttributeValue(property, "S");
	*setter = custom ? sel_registerName(custom)
	    : NSSelectorFromString([NSString stringWithFormat:@"set%@%@:", [[name substringToIndex:1] uppercaseString],
		[name substringFromIndex:1]]);
	free(custom);
}

static void addProtocol(JSContext *context, JSObjectRef prototype, Protocol *protocol, BOOL instance, NSMutableSet *seen)
{
	JSGlobalContextRef ctx = context.JSGlobalContextRef;
	NSMutableDictionary<NSString *, NSString *> *renamed = [NSMutableDictionary dictionary];
	NSMutableSet<NSString *> *accessors = [NSMutableSet set];
	Protocol *__unsafe_unretained *inherited;
	unsigned count, i, r;

	if ([seen containsObject:@(protocol_getName(protocol))])
		return;
	[seen addObject:@(protocol_getName(protocol))];
	inherited = protocol_copyProtocolList(protocol, &count);
	for (i = 0; i < count; i++)
		if (protocol_conformsToProtocol(inherited[i], @protocol(JSExport)) &&
		    strcmp(protocol_getName(inherited[i]), "JSExport") != 0)
			addProtocol(context, prototype, inherited[i], instance, seen);
	free(inherited);

	for (r = 0; r < 2; r++) {
		objc_property_t *properties = protocol_copyPropertyList2(protocol, &count, r == 0, instance);

		for (i = 0; i < count; i++) {
			SEL getter, setter;
			JSObjectRef get, set = NULL;

			accessorsOf(properties[i], &getter, &setter);
			[accessors addObject:NSStringFromSelector(getter)];
			get = makeCallable(ctx, getter, _protocol_getMethodTypeEncoding(protocol, getter, r == 0, instance));
			if (setter != NULL) {
				[accessors addObject:NSStringFromSelector(setter)];
				set = makeCallable(ctx, setter, _protocol_getMethodTypeEncoding(protocol, setter, r == 0, instance));
			}
			defineAccessor(context, prototype, @(property_getName(properties[i])), get, set);
		}
		free(properties);
	}

	/* JSExportAs: an optional method "selector__JS_EXPORT_AS__name:" names the selector's function */
	for (r = 0; r < 2; r++) {
		struct objc_method_description *methods = protocol_copyMethodDescriptionList(protocol, r == 0, instance, &count);

		for (i = 0; i < count; i++) {
			NSString *name = NSStringFromSelector(methods[i].name);
			NSRange mark = [name rangeOfString:@"__JS_EXPORT_AS__"];

			if (mark.location != NSNotFound && [name hasSuffix:@":"])
				renamed[[name substringToIndex:mark.location]] =
				    [name substringWithRange:NSMakeRange(NSMaxRange(mark), name.length - NSMaxRange(mark) - 1)];
		}
		free(methods);
	}
	for (r = 0; r < 2; r++) {
		struct objc_method_description *methods = protocol_copyMethodDescriptionList(protocol, r == 0, instance, &count);

		for (i = 0; i < count; i++) {
			NSString *selector = NSStringFromSelector(methods[i].name);
			NSString *jsName;
			const char *types;
			JSStringRef key;

			if ([selector rangeOfString:@"__JS_EXPORT_AS__"].location != NSNotFound || [accessors containsObject:selector])
				continue;
			jsName = renamed[selector] ? renamed[selector] : javaScriptName(methods[i].name);
			types = _protocol_getMethodTypeEncoding(protocol, methods[i].name, r == 0, instance);
			key = JSCStringCreate(jsName);
			JSObjectSetProperty(ctx, prototype, key,
			    makeCallable(ctx, methods[i].name, types ? types : methods[i].types), kJSPropertyAttributeDontEnum, NULL);
			JSStringRelease(key);
		}
		free(methods);
	}
}

/* The prototype of a class's instances (or of a class itself, for its metaclass). */
static JSObjectRef prototypeFor(JSContext *context, Class cls)
{
	JSGlobalContextRef ctx = context.JSGlobalContextRef;
	JSValue *known = [context.prototypes objectForKey:(__bridge id)(__bridge void *)cls];
	BOOL instance = !class_isMetaClass(cls);
	Class owner = instance ? cls : objc_getClass(class_getName(cls));
	Class superclass = class_getSuperclass(cls);
	Protocol *__unsafe_unretained *protocols;
	NSMutableSet *seen = [NSMutableSet set];
	JSObjectRef prototype;
	unsigned count, i;

	if (known != nil)
		return (JSObjectRef)known.JSValueRef;
	prototype = JSObjectMake(ctx, NULL, NULL);
	[context.prototypes setObject:[JSValue valueWithJSValueRef:prototype inContext:context]
	    forKey:(__bridge id)(__bridge void *)cls];
	if (superclass != Nil && (instance || class_isMetaClass(superclass)))
		JSObjectSetPrototype(ctx, prototype, prototypeFor(context, superclass));
	protocols = owner ? class_copyProtocolList(owner, &count) : NULL;
	for (i = 0; protocols && i < count; i++)
		if (protocol_conformsToProtocol(protocols[i], @protocol(JSExport)) &&
		    strcmp(protocol_getName(protocols[i]), "JSExport") != 0)
			addProtocol(context, prototype, protocols[i], instance, seen);
	free(protocols);
	return prototype;
}

JSValueRef JSCWrapObject(JSContext *context, id object)
{
	JSGlobalContextRef ctx = context.JSGlobalContextRef;
	JSObjectRef wrapper;

	makeClasses();
	wrapper = JSWeakObjectMapGet(ctx, context.wrappers, (__bridge void *)object);
	if (wrapper != NULL)
		return wrapper;
	wrapper = JSObjectMake(ctx, objectClass, (void *)CFBridgingRetain(object));
	JSObjectSetPrototype(ctx, wrapper, prototypeFor(context, object_getClass(object)));
	JSWeakObjectMapSet(ctx, context.wrappers, (__bridge void *)object, wrapper);
	return wrapper;
}

JSObjectRef JSCWrapBlock(JSContext *context, id block)
{
	JSGlobalContextRef ctx = context.JSGlobalContextRef;
	JSObjectRef function, global = JSContextGetGlobalObject(ctx);
	JSStringRef name = JSStringCreateWithUTF8CString("Function");
	JSStringRef prototypeName = JSStringCreateWithUTF8CString("prototype");
	JSValueRef constructor;

	makeClasses();
	function = JSObjectMake(ctx, blockClass, (void *)CFBridgingRetain([block copy]));
	constructor = JSObjectGetProperty(ctx, global, name, NULL);
	if (JSValueIsObject(ctx, constructor))
		JSObjectSetPrototype(ctx, function, JSObjectGetProperty(ctx, (JSObjectRef)constructor, prototypeName, NULL));
	JSStringRelease(name);
	JSStringRelease(prototypeName);
	return function;
}
