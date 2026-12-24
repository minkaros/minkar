/*
 * SPDX-License-Identifier: BSD-2-Clause
 *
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

/*
 * pboard: the pasteboard server (Phase 4). Named pasteboards, each a
 * change count and an ordered list of items, each item data by type, kept
 * in memory by the caller's user ID: a user's pasteboards are the user's
 * own. Started on demand by launchd (org.minkar.pboard); its interface is
 * Frameworks/AppKit/Pasteboard. Types can also be promised, item by item:
 * the promising process's port is kept with the item and handed to
 * readers, who ask that process for the item's data; the server itself
 * never waits on another process.
 */

#include <bsm/libbsm.h>
#include <CoreFoundation/CoreFoundation.h>
#include <dispatch/dispatch.h>
#include <mach/mach.h>
#include <mach/mach_vm.h>
#include <servers/bootstrap.h>
#include <stdio.h>
#include <sys/param.h>
#include <stdlib.h>
#include <string.h>
#include "PasteboardServer.h"	/* MIG, generated */

#define kService	"org.minkar.pboard"

/* What one user's pasteboards may hold, all together. */
#define kMaxBytesPerUser	(256ULL << 20)

/* Minkar's own limits, not seen by any client but as a failed write: the
   items of one pasteboard, and what an item costs against the user's
   bytes whatever it holds (so that empty items are not free). */
#define kMaxItems		65536
#define kItemCost		256

typedef struct Item {
	CFMutableArrayRef	types;		/* CFString, in the order written */
	CFMutableDictionaryRef	data;		/* type -> CFData */
	CFMutableArrayRef	promised;	/* CFString: promised, maybe not written yet */
	mach_port_t		provider;	/* a send right to the promising process */
	uint64_t		bytes;		/* its data, not its cost */
} Item;

typedef struct Pasteboard {
	char			name[256];
	int32_t			count;
	Item			**items;	/* in the order added */
	int32_t			nitems;
	int32_t			capacity;
	uint64_t		bytes;		/* its items' data and costs */
	struct Pasteboard	*next;
} Pasteboard;

typedef struct User {
	uid_t			uid;
	uint64_t		bytes;
	Pasteboard		*pasteboards;
	struct User		*next;
} User;

static User *users;

static User *
userFor(audit_token_t token)
{
	uid_t uid = audit_token_to_euid(token);

	for (User *u = users; u; u = u->next)
		if (u->uid == uid)
			return u;
	User *u = calloc(1, sizeof(*u));
	if (u == NULL)
		abort();
	u->uid = uid;
	u->next = users;
	users = u;
	return u;
}

static Pasteboard *
find(User *u, const char *name, int create)
{
	for (Pasteboard *p = u->pasteboards; p; p = p->next)
		if (strcmp(p->name, name) == 0)
			return p;
	if (!create || name[0] == '\0')
		return NULL;
	Pasteboard *p = calloc(1, sizeof(*p));
	if (p == NULL)
		return NULL;
	strlcpy(p->name, name, sizeof(p->name));
	p->next = u->pasteboards;
	u->pasteboards = p;
	return p;
}

static void
freeItem(Item *it)
{
	CFRelease(it->types);
	CFRelease(it->data);
	CFRelease(it->promised);
	if (it->provider != MACH_PORT_NULL)
		mach_port_deallocate(mach_task_self(), it->provider);
	free(it);
}

static void
empty(User *u, Pasteboard *p)
{
	for (int32_t i = 0; i < p->nitems; i++)
		freeItem(p->items[i]);
	free(p->items);
	p->items = NULL;
	p->nitems = p->capacity = 0;
	u->bytes -= p->bytes;
	p->bytes = 0;
}

/* A new item after the others, charged to the user; NULL when the
   pasteboard or the user has no room for it. */
static Item *
addItem(User *u, Pasteboard *p)
{
	if (p->nitems >= kMaxItems || u->bytes + kItemCost > kMaxBytesPerUser)
		return NULL;
	if (p->nitems == p->capacity) {
		int32_t capacity = p->capacity > 0 ? p->capacity * 2 : 4;
		Item **grown = realloc(p->items, (size_t)capacity * sizeof(*grown));
		if (grown == NULL)
			return NULL;
		p->items = grown;
		p->capacity = capacity;
	}
	Item *it = calloc(1, sizeof(*it));
	if (it == NULL)
		return NULL;
	it->types = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
	it->data = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks,
	    &kCFTypeDictionaryValueCallBacks);
	it->promised = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
	if (it->types == NULL || it->data == NULL || it->promised == NULL) {
		if (it->types != NULL)
			CFRelease(it->types);
		if (it->data != NULL)
			CFRelease(it->data);
		if (it->promised != NULL)
			CFRelease(it->promised);
		free(it);
		return NULL;
	}
	p->items[p->nitems++] = it;
	u->bytes += kItemCost;
	p->bytes += kItemCost;
	return it;
}

/* The item a writer names: one the pasteboard has, or item 0 of a
   pasteboard without items, added for it. */
static Item *
writableItem(User *u, Pasteboard *p, int32_t item)
{
	if (item >= 0 && item < p->nitems)
		return p->items[item];
	if (item == 0 && p->nitems == 0)
		return addItem(u, p);
	return NULL;
}

static CFStringRef
typeName(const char *type)
{
	return CFStringCreateWithCString(NULL, type, kCFStringEncodingUTF8);
}

static int
promises(Item *it, CFStringRef t)
{
	return CFArrayContainsValue(it->promised, CFRangeMake(0, CFArrayGetCount(it->promised)), t);
}

kern_return_t
pbs_change_count(mach_port_t server, audit_token_t token, pb_name_t name, int32_t *count)
{
	Pasteboard *p = find(userFor(token), name, 0);

	*count = p != NULL ? p->count : 0;
	return KERN_SUCCESS;
}

kern_return_t
pbs_clear(mach_port_t server, audit_token_t token, pb_name_t name, int32_t *count)
{
	User *u = userFor(token);
	Pasteboard *p = find(u, name, 1);

	*count = 0;
	if (p == NULL)
		return KERN_SUCCESS;
	empty(u, p);
	p->count++;
	if (p->count <= 0)	/* wrapped: change counts stay positive */
		p->count = 1;
	*count = p->count;
	return KERN_SUCCESS;
}

kern_return_t
pbs_add_item(mach_port_t server, audit_token_t token, pb_name_t name, int32_t count,
    int32_t *item, int32_t *result)
{
	User *u = userFor(token);
	Pasteboard *p = find(u, name, 0);

	*item = -1;
	*result = -1;
	if (p == NULL || p->count != count || addItem(u, p) == NULL)
		return KERN_SUCCESS;
	*item = p->nitems - 1;
	*result = 0;
	return KERN_SUCCESS;
}

/* The request's out-of-line bytes (here and in pbs_promise) belong to the
   MIG stub, which deallocates them when the routine returns. */
kern_return_t
pbs_set_data(mach_port_t server, audit_token_t token, pb_name_t name, int32_t count,
    int32_t item, pb_name_t type, uint8_t *bytes, mach_msg_type_number_t bytesCnt,
    int32_t *result)
{
	User *u = userFor(token);
	Pasteboard *p = find(u, name, 0);
	CFStringRef t = NULL;
	Item *it;

	*result = -1;
	if (p == NULL || p->count != count || type[0] == '\0')
		goto done;
	t = typeName(type);
	if (t == NULL)
		goto done;
	/* The room first, so that a write too large adds no item. */
	CFDataRef old = item >= 0 && item < p->nitems ?
	    CFDictionaryGetValue(p->items[item]->data, t) : NULL;
	uint64_t oldBytes = old != NULL ? (uint64_t)CFDataGetLength(old) : 0;
	if (u->bytes - oldBytes + bytesCnt > kMaxBytesPerUser)
		goto done;
	if ((it = writableItem(u, p, item)) == NULL)
		goto done;
	if (u->bytes - oldBytes + bytesCnt > kMaxBytesPerUser)	/* the item's cost */
		goto done;
	CFDataRef d = CFDataCreate(NULL, bytes, bytesCnt);
	if (d == NULL)
		goto done;
	if (old == NULL)
		CFArrayAppendValue(it->types, t);
	CFDictionarySetValue(it->data, t, d);
	CFRelease(d);
	u->bytes = u->bytes - oldBytes + bytesCnt;
	p->bytes = p->bytes - oldBytes + bytesCnt;
	it->bytes = it->bytes - oldBytes + bytesCnt;
	*result = 0;
done:
	if (t != NULL)
		CFRelease(t);
	return KERN_SUCCESS;
}

/* Out-of-line bytes for a reply (MIG deallocates them after sending). */
static void
replyBytes(const void *bytes, size_t len, uint8_t **out, mach_msg_type_number_t *outLen)
{
	vm_address_t addr = 0;

	*out = NULL;
	*outLen = 0;
	if (len == 0 || len > UINT32_MAX ||
	    vm_allocate(mach_task_self(), &addr, len, VM_FLAGS_ANYWHERE) != KERN_SUCCESS)
		return;
	memcpy((void *)addr, bytes, len);
	*out = (uint8_t *)addr;
	*outLen = (mach_msg_type_number_t)len;
}

/* A growing list of names, each ended by a NUL. */
typedef struct {
	char	*bytes;
	size_t	len;
	int	failed;
} List;

static void
listAdd(List *l, const char *s, size_t n)
{
	if (l->failed)
		return;
	char *grown = realloc(l->bytes, l->len + n + 1);
	if (grown == NULL) {
		l->failed = 1;
		return;
	}
	l->bytes = grown;
	memcpy(l->bytes + l->len, s, n);
	l->bytes[l->len + n] = '\0';
	l->len += n + 1;
}

kern_return_t
pbs_types(mach_port_t server, audit_token_t token, pb_name_t name, uint8_t **types,
    mach_msg_type_number_t *typesCnt, int32_t *count)
{
	Pasteboard *p = find(userFor(token), name, 0);
	List list = { NULL, 0, 0 };

	*count = p != NULL ? p->count : 0;
	*types = NULL;
	*typesCnt = 0;
	if (p == NULL)
		return KERN_SUCCESS;
	for (int32_t i = 0; i < p->nitems; i++) {
		Item *it = p->items[i];
		/* The written types, then the promised ones not written yet. */
		CFIndex written = CFArrayGetCount(it->types);
		for (CFIndex j = 0; j < written + CFArrayGetCount(it->promised); j++) {
			char t[256];
			CFStringRef type = j < written ? CFArrayGetValueAtIndex(it->types, j) :
			    CFArrayGetValueAtIndex(it->promised, j - written);
			if (j >= written && CFDictionaryContainsKey(it->data, type))
				continue;
			if (CFStringGetCString(type, t, sizeof(t), kCFStringEncodingUTF8))
				listAdd(&list, t, strlen(t));
		}
		listAdd(&list, "", 0);	/* the item's end */
	}
	/* A list cut short would give the items' types wrongly: none. */
	if (!list.failed)
		replyBytes(list.bytes, list.len, types, typesCnt);
	free(list.bytes);
	return KERN_SUCCESS;
}

kern_return_t
pbs_get_data(mach_port_t server, audit_token_t token, pb_name_t name, int32_t item,
    pb_name_t type, uint8_t **data, mach_msg_type_number_t *dataCnt, int32_t *result,
    int32_t *found)
{
	Pasteboard *p = find(userFor(token), name, 0);
	CFStringRef t = typeName(type);

	*data = NULL;
	*dataCnt = 0;
	*result = -1;
	*found = -1;
	if (p != NULL && t != NULL) {
		int32_t first = item < 0 ? 0 : item, last = item < 0 ? p->nitems - 1 : item;
		for (int32_t i = first; i <= last && i < p->nitems; i++) {
			Item *it = p->items[i];
			CFDataRef d = CFDictionaryGetValue(it->data, t);
			if (d != NULL) {
				*result = 0;
				*found = i;
				replyBytes(CFDataGetBytePtr(d), (size_t)CFDataGetLength(d), data,
				    dataCnt);
				break;
			}
			if (promises(it, t)) {	/* 1: not written, but promised */
				*result = 1;
				*found = i;
				break;
			}
		}
	}
	if (t != NULL)
		CFRelease(t);
	return KERN_SUCCESS;
}

kern_return_t
pbs_release(mach_port_t server, audit_token_t token, pb_name_t name)
{
	User *u = userFor(token);

	for (Pasteboard **pp = &u->pasteboards; *pp; pp = &(*pp)->next)
		if (strcmp((*pp)->name, name) == 0) {
			Pasteboard *p = *pp;
			*pp = p->next;
			empty(u, p);
			free(p);
			break;
		}
	return KERN_SUCCESS;
}

kern_return_t
pbs_promise(mach_port_t server, audit_token_t token, pb_name_t name, int32_t count,
    int32_t item, uint8_t *kinds, mach_msg_type_number_t kindsCnt, mach_port_t port,
    int32_t *result)
{
	User *u = userFor(token);
	Pasteboard *p = find(u, name, 0);
	Item *it = p != NULL && p->count == count ? writableItem(u, p, item) : NULL;

	*result = -1;
	if (it == NULL) {
		if (port != MACH_PORT_NULL)
			mach_port_deallocate(mach_task_self(), port);
		return KERN_SUCCESS;
	}
	for (size_t at = 0; at < kindsCnt; ) {
		size_t l = strnlen((const char *)kinds + at, kindsCnt - at);
		CFStringRef t = l > 0 ? CFStringCreateWithBytes(NULL, kinds + at, (CFIndex)l,
		    kCFStringEncodingUTF8, false) : NULL;
		if (t != NULL && !promises(it, t))
			CFArrayAppendValue(it->promised, t);
		if (t != NULL)
			CFRelease(t);
		at += l + 1;
	}
	/* The latest promiser answers for all of the item's. */
	if (it->provider != MACH_PORT_NULL)
		mach_port_deallocate(mach_task_self(), it->provider);
	it->provider = port;
	*result = 0;
	return KERN_SUCCESS;
}

kern_return_t
pbs_provider(mach_port_t server, audit_token_t token, pb_name_t name, int32_t item,
    mach_port_t *port, int32_t *count)
{
	Pasteboard *p = find(userFor(token), name, 0);

	*port = p != NULL && item >= 0 && item < p->nitems ? p->items[item]->provider :
	    MACH_PORT_NULL;
	*count = p != NULL ? p->count : 0;
	return KERN_SUCCESS;
}

int
main(int argc, char *argv[])
{
	mach_port_t service = MACH_PORT_NULL;
	kern_return_t kr;

	setvbuf(stderr, NULL, _IOLBF, 0);
	kr = bootstrap_check_in(bootstrap_port, kService, &service);
	if (kr != KERN_SUCCESS) {
		fprintf(stderr, "pboard: cannot check in %s: 0x%x\n", kService, kr);
		return 1;
	}
	/* One queue: requests are served in order. */
	dispatch_queue_t queue = dispatch_queue_create("org.minkar.pboard", DISPATCH_QUEUE_SERIAL);
	dispatch_source_t source = dispatch_source_create(DISPATCH_SOURCE_TYPE_MACH_RECV, service, 0,
	    queue);
	dispatch_source_set_event_handler(source, ^{
		/* Room for the largest request (the subsystem's maxsize is
		   its largest reply: a request with long names did not fit,
		   and was dropped), and for the audit trailer. */
		mach_msg_server_once(Pasteboard_server,
		    (mach_msg_size_t)MAX(sizeof(union __RequestUnion__pbs_Pasteboard_subsystem),
		    pbs_Pasteboard_subsystem.maxsize) + MAX_TRAILER_SIZE, service,
		    MACH_RCV_TRAILER_ELEMENTS(MACH_RCV_TRAILER_AUDIT) |
		    MACH_RCV_TRAILER_TYPE(MACH_MSG_TRAILER_FORMAT_0));
	});
	dispatch_resume(source);
	fprintf(stderr, "pboard: serving %s\n", kService);
	dispatch_main();
}
