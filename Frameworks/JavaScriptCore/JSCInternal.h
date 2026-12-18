/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * JavaScriptCore.framework's Objective-C API, written on the C API WPE
 * WebKit's JavaScriptCore exports (re-exported by this framework). Shared
 * declarations of its files.
 */

#ifndef JSCINTERNAL_H
#define JSCINTERNAL_H

#import <Foundation/Foundation.h>
#import <JavaScriptCore/JavaScriptCore.h>

/* JavaScriptCore's weak references and weak object maps: exported by its
   library, declared in its private headers (JSWeakPrivate.h,
   JSWeakObjectMapRefPrivate.h). */
typedef const struct OpaqueJSWeak *JSWeakRef;
typedef struct OpaqueJSWeakObjectMap *JSWeakObjectMapRef;
typedef void (*JSWeakMapDestroyedCallback)(JSWeakObjectMapRef map, void *data);
JS_EXPORT JSWeakRef JSWeakCreate(JSContextGroupRef, JSObjectRef);
JS_EXPORT void JSWeakRelease(JSContextGroupRef, JSWeakRef);
JS_EXPORT JSObjectRef JSWeakGetObject(JSWeakRef);
JS_EXPORT JSWeakObjectMapRef JSWeakObjectMapCreate(JSContextRef ctx, void *data, JSWeakMapDestroyedCallback destructor);
JS_EXPORT void JSWeakObjectMapSet(JSContextRef ctx, JSWeakObjectMapRef map, void *key, JSObjectRef object);
JS_EXPORT JSObjectRef JSWeakObjectMapGet(JSContextRef ctx, JSWeakObjectMapRef map, void *key);

NS_ASSUME_NONNULL_BEGIN

/* A call from JavaScript into Objective-C, for +currentContext and the
   others: one per thread, innermost first. */
typedef struct JSCCallFrame {
	__unsafe_unretained JSContext *context;
	JSObjectRef callee;
	JSObjectRef thisObject;
	size_t argumentCount;
	const JSValueRef *arguments;
	struct JSCCallFrame *previous;
} JSCCallFrame;

JSCCallFrame *_Nullable JSCCurrentFrame(void);
void JSCPushFrame(JSCCallFrame *frame);
void JSCPopFrame(JSCCallFrame *frame);

/* Strings both ways. JSCStringCreate's result is released by the caller. */
NSString *_Nullable JSCStringToNSString(JSStringRef _Nullable string);
JSStringRef JSCStringCreate(NSString *string);

/* The conversions (JSValue's documentation lists them). */
JSValueRef JSCValueFromObject(JSContext *context, id _Nullable object);
id _Nullable JSCObjectFromValue(JSContext *context, JSValueRef value);
JSValueRef JSCValueFromStruct(JSContext *context, const char *type, const void *bytes);
BOOL JSCStructFromValue(JSContext *context, JSValueRef value, const char *type, void *bytes);

/* Objective-C objects and blocks in JavaScript (JSCWrapper.m). */
JSValueRef JSCWrapObject(JSContext *context, id object);
JSObjectRef JSCWrapBlock(JSContext *context, id block);
id _Nullable JSCUnwrapObject(JSContext *context, JSValueRef value);
BOOL JSCIsBlock(id _Nullable object);

/* An exception thrown into JavaScript from a callback. */
JSValueRef JSCMakeTypeError(JSContextRef ctx, NSString *message);

@interface JSVirtualMachine ()
@property (nonatomic, readonly) JSContextGroupRef contextGroupRef;
+ (JSVirtualMachine *)virtualMachineWithContextGroupRef:(JSContextGroupRef)group;
@end

@interface JSContext ()
/* The JSContext of a global context, made the first time it is asked for
   (a context the C API made). */
+ (JSContext *)contextForContextRef:(JSContextRef)ctx;
/* The exception handler, as the API calls it after an exception. */
- (void)notifyException:(JSValueRef)exception;
/* Called around a callback: the exception the callback set, to throw. */
- (JSValueRef _Nullable)takeException;
/* Per-context caches of JSCWrapper.m. */
@property (nonatomic, readonly) NSMapTable *prototypes;
@property (nonatomic, readonly) JSWeakObjectMapRef wrappers;
@end

@interface JSValue ()
- (instancetype)initWithValue:(JSValueRef)value inContext:(JSContext *)context;
@end

@interface JSManagedValue ()
- (void)retainForOwner;
- (void)releaseForOwner;
@end

NS_ASSUME_NONNULL_END

#endif
