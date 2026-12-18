/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Network's objects. As the documentation of nw_retain and nw_release
 * says, they are reference counted, and when built with Objective-C or
 * Swift they are Objective-C objects (OS objects, as dispatch's are),
 * which ARC and Swift retain and release.
 */

#ifndef __NETWORK_OBJECT_H__
#define __NETWORK_OBJECT_H__

#include <os/object.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <dispatch/dispatch.h>

#ifndef __has_feature
#define __has_feature(x) 0
#endif

/* An object of type `type`, nw_<type>_t. */
#define NW_OBJECT_DECL(type) OS_OBJECT_DECL_CLASS(type)

#define NW_RETURNS_RETAINED OS_OBJECT_RETURNS_RETAINED
#define NW_EXPORT __attribute__((__visibility__("default")))
#if __has_attribute(noescape)
#define NW_NOESCAPE __attribute__((__noescape__))
#else
#define NW_NOESCAPE
#endif
#if __has_feature(assume_nonnull)
#define NW_ASSUME_NONNULL_BEGIN _Pragma("clang assume_nonnull begin")
#define NW_ASSUME_NONNULL_END _Pragma("clang assume_nonnull end")
#else
#define NW_ASSUME_NONNULL_BEGIN
#define NW_ASSUME_NONNULL_END
#endif

NW_ASSUME_NONNULL_BEGIN
__BEGIN_DECLS

NW_OBJECT_DECL(nw_object);

/* Adds a reference to obj; returns obj. */
NW_EXPORT void *nw_retain(void *obj);
/* Removes a reference from obj; the last one frees it. */
NW_EXPORT void nw_release(void *obj);

#if OS_OBJECT_USE_OBJC_RETAIN_RELEASE
#undef nw_retain
#undef nw_release
#define nw_retain(object) [(object) retain]
#define nw_release(object) [(object) release]
#endif

__END_DECLS
NW_ASSUME_NONNULL_END

#endif /* __NETWORK_OBJECT_H__ */
