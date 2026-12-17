/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * JSContext: a global context of the C API in a JSVirtualMachine's group.
 * Scripts it evaluates report their exceptions to its exception handler,
 * which by default keeps the last one in .exception. While JavaScript calls
 * into Objective-C (a block, an exported method), +currentContext and the
 * others describe that call, and an exception the callee sets in
 * .exception is thrown into JavaScript when it returns.
 */

#import "JSCInternal.h"

static NSMapTable *contexts;		/* JSGlobalContextRef -> JSContext, weak */
static __thread JSCCallFrame *topFrame;

JSCCallFrame *JSCCurrentFrame(void)
{
	return topFrame;
}

void JSCPushFrame(JSCCallFrame *frame)
{
	frame->previous = topFrame;
	topFrame = frame;
}

void JSCPopFrame(JSCCallFrame *frame)
{
	topFrame = frame->previous;
}

NSString *JSCStringToNSString(JSStringRef string)
{
	if (string == NULL)
		return nil;
	return [NSString stringWithCharacters:(const unichar *)JSStringGetCharactersPtr(string)
	    length:JSStringGetLength(string)];
}

JSStringRef JSCStringCreate(NSString *string)
{
	NSUInteger length = string.length;
	unichar *buffer;
	JSStringRef result;

	if (length == 0)
		return JSStringCreateWithCharacters(NULL, 0);
	buffer = malloc(length * sizeof(unichar));
	if (buffer == NULL)
		return JSStringCreateWithCharacters(NULL, 0);
	[string getCharacters:buffer range:NSMakeRange(0, length)];
	result = JSStringCreateWithCharacters((const JSChar *)buffer, length);
	free(buffer);
	return result;
}

JSValueRef JSCMakeTypeError(JSContextRef ctx, NSString *message)
{
	/* an Error with TypeError's name: the C API makes only Errors */
	JSStringRef text = JSCStringCreate(message);
	JSValueRef argument = JSValueMakeString(ctx, text);
	JSObjectRef error = JSObjectMakeError(ctx, 1, &argument, NULL);
	JSStringRef name = JSStringCreateWithUTF8CString("name");
	JSStringRef typeError = JSStringCreateWithUTF8CString("TypeError");

	if (error != NULL)
		JSObjectSetProperty(ctx, error, name, JSValueMakeString(ctx, typeError), kJSPropertyAttributeDontEnum, NULL);
	JSStringRelease(text);
	JSStringRelease(name);
	JSStringRelease(typeError);
	return error ? (JSValueRef)error : argument;
}

@implementation JSContext {
	JSVirtualMachine *_virtualMachine;
	JSGlobalContextRef _context;
	JSValue *_exception;
	void (^_exceptionHandler)(JSContext *, JSValue *);
	NSMapTable *_prototypes;
	JSWeakObjectMapRef _wrappers;
}

+ (void)initialize
{
	if (self == [JSContext class])
		contexts = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsOpaqueMemory | NSPointerFunctionsOpaquePersonality
		    valueOptions:NSPointerFunctionsWeakMemory];
}

- (instancetype)initWithGlobalContextRef:(JSGlobalContextRef)context virtualMachine:(JSVirtualMachine *)vm
{
	if ((self = [super init])) {
		_virtualMachine = vm;
		_context = JSGlobalContextRetain(context);
		_prototypes = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsOpaqueMemory | NSPointerFunctionsOpaquePersonality
		    valueOptions:NSPointerFunctionsStrongMemory];
		_wrappers = JSWeakObjectMapCreate(_context, NULL, NULL);
		_exceptionHandler = ^(JSContext *ctx, JSValue *exception) {
			ctx.exception = exception;
		};
		@synchronized (contexts) {
			[contexts setObject:self forKey:(__bridge id)(void *)_context];
		}
	}
	return self;
}

- (instancetype)init
{
	return [self initWithVirtualMachine:[[JSVirtualMachine alloc] init]];
}

- (instancetype)initWithVirtualMachine:(JSVirtualMachine *)virtualMachine
{
	JSGlobalContextRef context;

	if (virtualMachine == nil)
		virtualMachine = [[JSVirtualMachine alloc] init];
	context = JSGlobalContextCreateInGroup(virtualMachine.contextGroupRef, NULL);
	self = [self initWithGlobalContextRef:context virtualMachine:virtualMachine];
	JSGlobalContextRelease(context);
	return self;
}

+ (JSContext *)contextForContextRef:(JSContextRef)ctx
{
	JSGlobalContextRef global = JSContextGetGlobalContext(ctx);
	JSContext *context;

	@synchronized (contexts) {
		context = [contexts objectForKey:(__bridge id)(void *)global];
	}
	if (context == nil)
		context = [[JSContext alloc] initWithGlobalContextRef:global
		    virtualMachine:[JSVirtualMachine virtualMachineWithContextGroupRef:JSContextGetGroup(global)]];
	return context;
}

+ (JSContext *)contextWithJSGlobalContextRef:(JSGlobalContextRef)jsGlobalContextRef
{
	if (jsGlobalContextRef == NULL)
		return nil;
	return [self contextForContextRef:jsGlobalContextRef];
}

- (void)dealloc
{
	@synchronized (contexts) {
		if ([contexts objectForKey:(__bridge id)(void *)_context] == nil)
			[contexts removeObjectForKey:(__bridge id)(void *)_context];
	}
	JSGlobalContextRelease(_context);
}

- (JSGlobalContextRef)JSGlobalContextRef
{
	return _context;
}

- (JSVirtualMachine *)virtualMachine
{
	return _virtualMachine;
}

- (NSMapTable *)prototypes
{
	return _prototypes;
}

- (JSWeakObjectMapRef)wrappers
{
	return _wrappers;
}

- (JSValue *)evaluateScript:(NSString *)script
{
	return [self evaluateScript:script withSourceURL:nil];
}

- (JSValue *)evaluateScript:(NSString *)script withSourceURL:(NSURL *)sourceURL
{
	JSStringRef source = JSCStringCreate(script ? script : @"");
	JSStringRef url = sourceURL ? JSCStringCreate(sourceURL.absoluteString) : NULL;
	JSValueRef exception = NULL;
	JSValueRef result = JSEvaluateScript(_context, source, NULL, url, 1, &exception);

	JSStringRelease(source);
	if (url != NULL)
		JSStringRelease(url);
	if (exception != NULL) {
		[self notifyException:exception];
		return [JSValue valueWithUndefinedInContext:self];
	}
	return [JSValue valueWithJSValueRef:result inContext:self];
}

- (void)notifyException:(JSValueRef)exception
{
	void (^handler)(JSContext *, JSValue *);

	@synchronized (self) {
		handler = _exceptionHandler;
	}
	if (handler != nil)
		handler(self, [JSValue valueWithJSValueRef:exception inContext:self]);
}

- (JSValueRef)takeException
{
	JSValue *exception;

	@synchronized (self) {
		exception = _exception;
		_exception = nil;
	}
	return exception ? exception.JSValueRef : NULL;
}

- (JSValue *)exception
{
	@synchronized (self) {
		return _exception;
	}
}

- (void)setException:(JSValue *)exception
{
	@synchronized (self) {
		_exception = exception;
	}
}

- (void (^)(JSContext *, JSValue *))exceptionHandler
{
	@synchronized (self) {
		return _exceptionHandler;
	}
}

- (void)setExceptionHandler:(void (^)(JSContext *, JSValue *))exceptionHandler
{
	@synchronized (self) {
		_exceptionHandler = [exceptionHandler copy];
	}
}

+ (JSContext *)currentContext
{
	JSCCallFrame *frame = JSCCurrentFrame();

	return frame ? frame->context : nil;
}

+ (JSValue *)currentCallee
{
	JSCCallFrame *frame = JSCCurrentFrame();

	if (frame == NULL || frame->callee == NULL)
		return nil;
	return [JSValue valueWithJSValueRef:frame->callee inContext:frame->context];
}

+ (JSValue *)currentThis
{
	JSCCallFrame *frame = JSCCurrentFrame();

	if (frame == NULL)
		return nil;
	if (frame->thisObject == NULL)
		return [JSValue valueWithUndefinedInContext:frame->context];
	return [JSValue valueWithJSValueRef:frame->thisObject inContext:frame->context];
}

+ (NSArray *)currentArguments
{
	JSCCallFrame *frame = JSCCurrentFrame();
	NSMutableArray *arguments;
	size_t i;

	if (frame == NULL)
		return nil;
	arguments = [NSMutableArray arrayWithCapacity:frame->argumentCount];
	for (i = 0; i < frame->argumentCount; i++)
		[arguments addObject:[JSValue valueWithJSValueRef:frame->arguments[i] inContext:frame->context]];
	return arguments;
}

- (JSValue *)globalObject
{
	return [JSValue valueWithJSValueRef:JSContextGetGlobalObject(_context) inContext:self];
}

- (NSString *)name
{
	JSStringRef name = JSGlobalContextCopyName(_context);
	NSString *result = JSCStringToNSString(name);

	if (name != NULL)
		JSStringRelease(name);
	return result;
}

- (void)setName:(NSString *)name
{
	JSStringRef string = name ? JSCStringCreate(name) : NULL;

	JSGlobalContextSetName(_context, string);
	if (string != NULL)
		JSStringRelease(string);
}

- (BOOL)isInspectable
{
	return JSGlobalContextIsInspectable(_context);
}

- (void)setInspectable:(BOOL)inspectable
{
	JSGlobalContextSetInspectable(_context, inspectable);
}

- (JSValue *)objectForKeyedSubscript:(id)key
{
	return [self.globalObject objectForKeyedSubscript:key];
}

- (void)setObject:(id)object forKeyedSubscript:(NSObject <NSCopying> *)key
{
	[self.globalObject setObject:object forKeyedSubscript:key];
}

@end
