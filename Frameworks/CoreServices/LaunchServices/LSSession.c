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
 * LaunchServices' session: the client side of launchservicesd (see
 * LSSession.h). Plain C over the MIG interface, so the window server and
 * AppKit can both use it.
 */

#include <errno.h>
#include <pthread.h>
#include <servers/bootstrap.h>
#include <stdlib.h>
#include <string.h>
#include "LSSession.h"
#include "LSSessionUser.h"	/* MIG, generated */

static pthread_mutex_t serverLock = PTHREAD_MUTEX_INITIALIZER;
static pthread_once_t serverOnce = PTHREAD_ONCE_INIT;
static mach_port_t server = MACH_PORT_NULL;

static void
forkPrepare(void)
{
	pthread_mutex_lock(&serverLock);
}

static void
forkParent(void)
{
	pthread_mutex_unlock(&serverLock);
}

/* A forked child does not have the parent's send right: the name means
 * nothing (or something else) there, so it looks the daemon up again. */
static void
forkChild(void)
{
	server = MACH_PORT_NULL;
	pthread_mutex_unlock(&serverLock);
}

static void
registerForkHandlers(void)
{
	pthread_atfork(forkPrepare, forkParent, forkChild);
}

/* The daemon's port, looked up once; again after the daemon restarted. */
static mach_port_t
lookUpServer(int again)
{
	mach_port_t port;

	pthread_once(&serverOnce, registerForkHandlers);
	pthread_mutex_lock(&serverLock);
	if (again && server != MACH_PORT_NULL) {
		mach_port_deallocate(mach_task_self(), server);
		server = MACH_PORT_NULL;
	}
	if (server == MACH_PORT_NULL &&
	    bootstrap_look_up(bootstrap_port, kLSSessionServiceName, &server) != KERN_SUCCESS)
		server = MACH_PORT_NULL;
	port = server;
	pthread_mutex_unlock(&serverLock);
	return port;
}

/* Calls one routine, which names the daemon's port s; once more on a new
 * port if the daemon went away. */
#define LSS_CALL(call)							\
	do {								\
		kern_return_t kr_ = KERN_FAILURE;			\
		for (int again_ = 0; again_ < 2; again_++) {		\
			mach_port_t s = lookUpServer(again_);		\
			if (s == MACH_PORT_NULL)			\
				return kLSSessionNoService;		\
			kr_ = (call);					\
			if (kr_ != MACH_SEND_INVALID_DEST &&		\
			    kr_ != MIG_SERVER_DIED)			\
				break;					\
		}							\
		if (kr_ != KERN_SUCCESS)				\
			return kLSSessionNoService;			\
	} while (0)

int
LSSessionCheckIn(const LSSessionApp *app, mach_port_t *port, uint32_t *serial)
{
	int32_t result = kLSSessionSuccess;
	uint32_t given = 0;

	if (app == NULL || port == NULL)
		return kLSSessionIllegalArgument;
	if (*port == MACH_PORT_NULL) {
		mach_port_limits_t limits = { .mpl_qlimit = MACH_PORT_QLIMIT_LARGE };

		if (mach_port_allocate(mach_task_self(), MACH_PORT_RIGHT_RECEIVE, port) !=
		    KERN_SUCCESS)
			return kLSSessionNoService;
		/* The daemon never waits for an app: room for a burst. */
		mach_port_set_attributes(mach_task_self(), *port, MACH_PORT_LIMITS_INFO,
		    (mach_port_info_t)&limits, MACH_PORT_LIMITS_INFO_COUNT);
	}
	LSS_CALL(lss_check_in(s, *port, *app, &result, &given));
	if (serial != NULL)
		*serial = given;
	return result;
}

int
LSSessionCopyApps(LSSessionApp **apps, uint32_t *count)
{
	LSSessionApp list[kLSSessionMaxApps];
	mach_msg_type_number_t n = kLSSessionMaxApps;

	if (apps == NULL || count == NULL)
		return kLSSessionIllegalArgument;
	LSS_CALL(lss_copy_apps(s, list, &n));
	*apps = malloc((n ? n : 1) * sizeof(LSSessionApp));
	if (*apps == NULL)
		return kLSSessionNoService;
	memcpy(*apps, list, n * sizeof(LSSessionApp));
	*count = n;
	return kLSSessionSuccess;
}

int
LSSessionSetFront(pid_t pid)
{
	int32_t result = kLSSessionSuccess;

	LSS_CALL(lss_set_front(s, pid, &result));
	return result;
}

int
LSSessionActivate(pid_t pid, uint32_t options)
{
	int32_t result = kLSSessionSuccess;

	LSS_CALL(lss_activate(s, pid, options, &result));
	return result;
}

int
LSSessionQuit(pid_t pid)
{
	int32_t result = kLSSessionSuccess;

	LSS_CALL(lss_quit(s, pid, &result));
	return result;
}

/* -- Interface version 3: the applications installed and opening -- */

int
LSSessionCopyHandlers(const LSSessionFile *file, LSSessionPath **apps, uint32_t *count,
    char uti[128])
{
	LSSessionPath list[kLSSessionMaxHandlers];
	mach_msg_type_number_t n = kLSSessionMaxHandlers;
	ls_uti_t type;
	int32_t result = kLSSessionSuccess;

	if (file == NULL || apps == NULL || count == NULL)
		return kLSSessionIllegalArgument;
	memset(&type, 0, sizeof(type));
	LSS_CALL(lss_copy_handlers(s, *file, &result, &type, list, &n));
	if (uti != NULL) {
		memcpy(uti, type.uti, sizeof(type.uti));
		uti[127] = '\0';
	}
	*apps = malloc((n ? n : 1) * sizeof(LSSessionPath));
	if (*apps == NULL)
		return kLSSessionNoService;
	memcpy(*apps, list, n * sizeof(LSSessionPath));
	for (mach_msg_type_number_t i = 0; i < n; i++)
		(*apps)[i].path[sizeof((*apps)[i].path) - 1] = '\0';
	*count = n;
	return result;
}

int
LSSessionCopyAppForBundleIdentifier(const char *bundleIdentifier, LSSessionPath *app)
{
	LSSessionPath id;
	int32_t result = kLSSessionSuccess;

	if (bundleIdentifier == NULL || app == NULL ||
	    strlen(bundleIdentifier) >= sizeof(id.path))
		return kLSSessionIllegalArgument;
	memset(&id, 0, sizeof(id));
	strlcpy(id.path, bundleIdentifier, sizeof(id.path));
	LSS_CALL(lss_copy_app_for_bundle_id(s, id, &result, app));
	app->path[sizeof(app->path) - 1] = '\0';
	return result;
}

int
LSSessionRegister(const char *path)
{
	LSSessionPath p;
	int32_t result = kLSSessionSuccess;

	if (path == NULL || strlen(path) >= sizeof(p.path))
		return kLSSessionIllegalArgument;
	memset(&p, 0, sizeof(p));
	strlcpy(p.path, path, sizeof(p.path));
	LSS_CALL(lss_register_app(s, p, &result));
	return result;
}

int
LSSessionOpen(const char *appPath, const char *urls, uint32_t length, uint32_t flags,
    int *running)
{
	LSSessionPath app;
	int32_t result = kLSSessionSuccess, isRunning = 0;

	if (appPath == NULL || strlen(appPath) >= sizeof(app.path) ||
	    (urls == NULL && length != 0) || length > kLSSessionMaxURLBytes)
		return kLSSessionIllegalArgument;
	memset(&app, 0, sizeof(app));
	strlcpy(app.path, appPath, sizeof(app.path));
	LSS_CALL(lss_open_urls(s, app, (char *)urls, length, flags, &result, &isRunning));
	if (running != NULL)
		*running = isRunning;
	return result;
}

int
LSSessionSetHidden(pid_t pid, int hidden)
{
	int32_t result = kLSSessionSuccess;

	LSS_CALL(lss_set_hidden(s, pid, hidden != 0, &result));
	return result;
}

/* -- Interface version 5: types and URL schemes -- */

static int
toPath(const char *string, LSSessionPath *path)
{
	memset(path, 0, sizeof(*path));
	if (string == NULL)
		return 0;
	if (strlen(string) >= sizeof(path->path))
		return -1;
	strlcpy(path->path, string, sizeof(path->path));
	return 0;
}

static int
copyList(LSSessionPath *list, mach_msg_type_number_t n, LSSessionPath **apps, uint32_t *count)
{
	*apps = malloc((n ? n : 1) * sizeof(LSSessionPath));
	if (*apps == NULL)
		return kLSSessionNoService;
	memcpy(*apps, list, n * sizeof(LSSessionPath));
	for (mach_msg_type_number_t i = 0; i < n; i++)
		(*apps)[i].path[sizeof((*apps)[i].path) - 1] = '\0';
	*count = n;
	return kLSSessionSuccess;
}

int
LSSessionCopyHandlersForType(const char *uti, uint32_t roles, LSSessionPath **apps,
    uint32_t *count)
{
	LSSessionPath type, list[kLSSessionMaxHandlers];
	mach_msg_type_number_t n = kLSSessionMaxHandlers;
	int32_t result = kLSSessionSuccess;

	if (uti == NULL || apps == NULL || count == NULL || toPath(uti, &type) != 0)
		return kLSSessionIllegalArgument;
	LSS_CALL(lss_copy_handlers_for_type(s, type, roles, &result, list, &n));
	if (result != kLSSessionSuccess)
		return result;
	return copyList(list, n, apps, count);
}

int
LSSessionCopyHandlersForScheme(const char *scheme, LSSessionPath **apps, uint32_t *count)
{
	LSSessionPath name, list[kLSSessionMaxHandlers];
	mach_msg_type_number_t n = kLSSessionMaxHandlers;
	int32_t result = kLSSessionSuccess;

	if (scheme == NULL || apps == NULL || count == NULL || toPath(scheme, &name) != 0)
		return kLSSessionIllegalArgument;
	LSS_CALL(lss_copy_handlers_for_scheme(s, name, &result, list, &n));
	if (result != kLSSessionSuccess)
		return result;
	return copyList(list, n, apps, count);
}

int
LSSessionConformsTo(const char *uti, const char *other)
{
	LSSessionPath a, b;
	int32_t result = 0;

	if (uti == NULL || other == NULL || toPath(uti, &a) != 0 || toPath(other, &b) != 0)
		return kLSSessionIllegalArgument;
	LSS_CALL(lss_conforms_to(s, a, b, &result));
	return result;
}

/* A text reply (lines, NUL-ended) into a string of its own. */
static int
copyText(const char *bytes, mach_msg_type_number_t n, char **text)
{
	*text = malloc(n + 1);
	if (*text == NULL)
		return kLSSessionNoService;
	memcpy(*text, bytes, n);
	(*text)[n] = '\0';
	return kLSSessionSuccess;
}

int
LSSessionCopyDeclaration(const char *uti, char **text)
{
	LSSessionPath type;
	static __thread char bytes[kLSSessionMaxURLBytes];
	mach_msg_type_number_t n = sizeof(bytes);
	int32_t result = kLSSessionSuccess;

	if (uti == NULL || text == NULL || toPath(uti, &type) != 0)
		return kLSSessionIllegalArgument;
	LSS_CALL(lss_copy_declaration(s, type, &result, bytes, &n));
	if (result != kLSSessionSuccess)
		return result;
	return copyText(bytes, n, text);
}

int
LSSessionCopyTypesForTag(uint32_t tagClass, const char *tag, const char *conforming,
    char **text)
{
	LSSessionPath t, c;
	static __thread char bytes[kLSSessionMaxURLBytes];
	mach_msg_type_number_t n = sizeof(bytes);
	int32_t result = kLSSessionSuccess;

	if (tag == NULL || text == NULL || toPath(tag, &t) != 0 || toPath(conforming, &c) != 0)
		return kLSSessionIllegalArgument;
	LSS_CALL(lss_copy_types_for_tag(s, tagClass, t, c, &result, bytes, &n));
	if (result != kLSSessionSuccess)
		return result;
	return copyText(bytes, n, text);
}


/*
 * Not in the public interface; VSCodium's sandboxed helper processes call
 * it (19 Dec 2026) to tell LaunchServices whether they may connect to
 * its server. Its arguments and results are not documented: a noisy stub
 * that changes nothing and reports success (0), so a helper goes on;
 * LaunchServices still connects to its session server when asked to.
 */
#include <minkar/stub.h>
#include <stdint.h>
#include <MacTypes.h>

int
LSSessionCopyServices(int rescan, void **bytes, uint32_t *length)
{
	int32_t result = kLSSessionSuccess;
	ls_data_t data = NULL;
	mach_msg_type_number_t n = 0;

	if (bytes == NULL || length == NULL)
		return kLSSessionIllegalArgument;
	*bytes = NULL;
	*length = 0;
	LSS_CALL(lss_copy_services(s, rescan != 0, &result, &data, &n));
	if (result == kLSSessionSuccess && n > 0) {
		*bytes = malloc(n);
		if (*bytes != NULL) {
			memcpy(*bytes, data, n);
			*length = n;
		} else
			result = kLSSessionNoService;
	}
	if (data != NULL)
		vm_deallocate(mach_task_self(), (vm_address_t)data, n);
	return result;
}

int
LSSessionRegisterServicePort(const char *name, mach_port_t port)
{
	LSSessionPath p;
	int32_t result = kLSSessionSuccess;

	if (name == NULL || *name == 0 || port == MACH_PORT_NULL || toPath(name, &p) != 0)
		return kLSSessionIllegalArgument;
	LSS_CALL(lss_register_service_port(s, p, port, &result));
	return result;
}

int
LSSessionCopyServicePort(const char *name, mach_port_t *port)
{
	LSSessionPath p;
	int32_t result = kLSSessionSuccess;
	mach_port_t given = MACH_PORT_NULL;

	if (name == NULL || *name == 0 || port == NULL || toPath(name, &p) != 0)
		return kLSSessionIllegalArgument;
	*port = MACH_PORT_NULL;
	LSS_CALL(lss_copy_service_port(s, p, &result, &given));
	if (result == kLSSessionSuccess)
		*port = given;
	else if (given != MACH_PORT_NULL)
		mach_port_deallocate(mach_task_self(), given);
	return result;
}

OSStatus _LSSetApplicationLaunchServicesServerConnectionStatus(uint64_t flags, void *connectionAllowed);
OSStatus _LSSetApplicationLaunchServicesServerConnectionStatus(uint64_t flags, void *connectionAllowed) {
    (void)flags; (void)connectionAllowed;
    MINKAR_STUB();
    return 0;
}
