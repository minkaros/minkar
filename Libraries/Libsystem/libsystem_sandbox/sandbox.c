/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The sandbox calls: a profile compiled here (sbpl.c) and given to the
 * kernel's sandbox policy, MinkarSandbox, which enforces it; questions
 * about a process's sandbox asked of the policy too.
 */

#include "sandbox.h"
#include "sbpl.h"
#include <errno.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

extern int __mac_syscall(const char *policy, int call, void *arg);

const char kSBXProfileNoInternet[] = "no-internet";
const char kSBXProfileNoNetwork[] = "no-network";
const char kSBXProfileNoWrite[] = "no-write";
const char kSBXProfileNoWriteExceptTemporary[] = "no-write-except-temporary";
const char kSBXProfilePureComputation[] = "pure-computation";

static const struct {
	const char *name;
	const char *profile;
} builtin_profiles[] = {
	{ kSBXProfileNoInternet,
	  "(version 1)\n(allow default)\n(deny network-outbound (remote ip \"*:*\"))\n"
	  "(deny network-inbound (local ip \"*:*\"))\n(deny network-bind (local ip \"*:*\"))\n" },
	{ kSBXProfileNoNetwork,
	  "(version 1)\n(allow default)\n(deny network*)\n" },
	{ kSBXProfileNoWrite,
	  "(version 1)\n(allow default)\n(deny file-write*)\n"
	  "(allow file-write-data (literal \"/dev/null\") (literal \"/dev/zero\") (literal \"/dev/dtracehelper\"))\n" },
	{ kSBXProfileNoWriteExceptTemporary,
	  "(version 1)\n(allow default)\n(deny file-write*)\n"
	  "(allow file-write* (subpath \"/private/tmp\") (subpath \"/private/var/tmp\") (subpath \"/private/var/folders\"))\n"
	  "(allow file-write-data (literal \"/dev/null\") (literal \"/dev/zero\") (literal \"/dev/dtracehelper\"))\n" },
	{ kSBXProfilePureComputation,
	  "(version 1)\n(deny default)\n(allow sysctl-read)\n"
	  "(allow file-read* file-map-executable (subpath \"/usr/lib\") (subpath \"/System/Library/Frameworks\"))\n"
	  "(allow file-read-data file-write-data (literal \"/dev/null\"))\n" },
};

static char *error_copy(const char *message) {
	return strdup(message != NULL ? message : "sandbox error");
}

static int set_error(char **errorbuf, const char *fmt, ...) {
	if (errorbuf != NULL) {
		char buf[512];
		va_list ap;
		va_start(ap, fmt);
		vsnprintf(buf, sizeof(buf), fmt, ap);
		va_end(ap);
		*errorbuf = error_copy(buf);
	}
	return -1;
}

static char *read_file(const char *path) {
	FILE *f = fopen(path, "r");
	if (f == NULL)
		return NULL;
	char *buf = NULL;
	size_t n = 0, cap = 0;
	for (;;) {
		if (n + 4096 + 1 > cap) {
			cap = cap ? cap * 2 : 8192;
			if (cap > SB_MAX_BLOB * 4) {
				free(buf);
				fclose(f);
				return NULL;
			}
			char *b = realloc(buf, cap);
			if (b == NULL) {
				free(buf);
				fclose(f);
				return NULL;
			}
			buf = b;
		}
		size_t got = fread(buf + n, 1, 4096, f);
		n += got;
		if (got < 4096)
			break;
	}
	fclose(f);
	buf[n] = '\0';
	return buf;
}

/* A named profile's text (free it): built in, or a file of that name. */
static char *named_profile(const char *name, uint64_t flags) {
	if ((flags & SANDBOX_NAMED_MASK) == SANDBOX_NAMED_EXTERNAL)
		return read_file(name);
	for (size_t i = 0; i < sizeof(builtin_profiles) / sizeof(builtin_profiles[0]); i++)
		if (strcmp(builtin_profiles[i].name, name) == 0)
			return strdup(builtin_profiles[i].profile);
	if (strchr(name, '/') != NULL)
		return NULL;
	static const char *const dirs[] = { "/System/Library/Sandbox/Profiles", "/usr/share/sandbox" };
	for (size_t i = 0; i < sizeof(dirs) / sizeof(dirs[0]); i++) {
		char path[1024];
		snprintf(path, sizeof(path), "%s/%s.sb", dirs[i], name);
		char *text = read_file(path);
		if (text != NULL)
			return text;
	}
	return NULL;
}

int sandbox_init_with_parameters(const char *profile, uint64_t flags, const char *const parameters[],
    char **errorbuf) {
	if (errorbuf != NULL)
		*errorbuf = NULL;
	if (profile == NULL)
		return set_error(errorbuf, "no profile");
	char *text = NULL;
	const char *source = profile;
	if (flags & SANDBOX_NAMED_MASK) {
		text = named_profile(profile, flags);
		if (text == NULL)
			return set_error(errorbuf, "%s: no such profile", profile);
		source = text;
	}
	char error[256] = "";
	size_t size = 0;
	uint8_t *blob = sbpl_compile(source, parameters, &size, error, sizeof(error));
	free(text);
	if (blob == NULL)
		return set_error(errorbuf, "%s", error);
	struct sb_set_profile_args args;
	args.blob = (uint64_t)(uintptr_t)blob;
	args.size = size;
	int r = __mac_syscall(SB_POLICY_NAME, SB_CALL_SET_PROFILE, &args);
	int saved = errno;
	free(blob);
	if (r != 0) {
		if (saved == ENOENT || saved == ENOSYS || saved == EINVAL)
			return set_error(errorbuf, "the system's sandbox policy (%s) is not loaded", SB_POLICY_NAME);
		return set_error(errorbuf, "the sandbox could not be applied: %s", strerror(saved));
	}
	return 0;
}

int sandbox_init(const char *profile, uint64_t flags, char **errorbuf) {
	return sandbox_init_with_parameters(profile, flags, NULL, errorbuf);
}

void sandbox_free_error(char *errorbuf) {
	free(errorbuf);
}

/*
 * Minkar's services under the reference platform's names, as profiles
 * written for it allow them (invisible aliases, decided 10 Nov 2026): a
 * service is allowed when the profile allows it by any of its names.
 */
static const char *const service_aliases[][4] = {
	{ "org.minkar.WindowServer", "com.apple.windowserver.active", "com.apple.CARenderServer", NULL },
	{ "org.minkar.coreservices.launchservicesd", "com.apple.coreservices.launchservicesd", "com.apple.lsd.mapdb", NULL },
	{ "org.minkar.iosurfaced", "com.apple.CARenderServer", NULL, NULL },
	{ "org.minkar.logd", "com.apple.logd", "com.apple.system.logger", NULL },
	{ "org.minkar.pboard", "com.apple.pasteboard.1", NULL, NULL },
	{ "org.minkar.fseventsd", "com.apple.FSEvents", NULL, NULL },
	{ "org.minkar.distnoted", "com.apple.distributed_notifications@Uv3", "com.apple.distributed_notifications@1v3", NULL },
};

/*
 * Minkar's services that do what an IOKit user client does on the
 * reference platform: a profile that lets the process open the user
 * client lets it look the service up.
 */
static const struct {
	const char *service;
	const char *userClientClass;
} user_client_services[] = {
	{ "org.minkar.iosurfaced", "IOSurfaceRootUserClient" },
};

static int check_one(pid_t pid, const char *operation, int kind, const char *name, int *denied);

/* Whether a denied lookup of a service is allowed as its user client. */
static int check_user_client(pid_t pid, const char *service, int *denied) {
	for (size_t i = 0; i < sizeof(user_client_services) / sizeof(user_client_services[0]) && *denied; i++)
		if (strcmp(user_client_services[i].service, service) == 0 &&
		    check_one(pid, "iokit-open", SBN_IOKIT_USER_CLIENT_CLASS, user_client_services[i].userClientClass,
		    denied) != 0)
			return -1;
	return 0;
}

static int check_one(pid_t pid, const char *operation, int kind, const char *name, int *denied) {
	struct sb_check_args args;
	memset(&args, 0, sizeof(args));
	args.pid = pid;
	args.name_kind = kind;
	args.operation = (uint64_t)(uintptr_t)operation;
	args.name = (uint64_t)(uintptr_t)name;
	if (__mac_syscall(SB_POLICY_NAME, SB_CALL_CHECK, &args) != 0)
		return -1;
	*denied = args.sandboxed && args.result == SB_DENY;
	return 0;
}

static int check_named(pid_t pid, const char *operation, enum sandbox_filter_type type, const char *name);

int sandbox_check(pid_t pid, const char *operation, enum sandbox_filter_type type, ...) {
	const char *name = NULL;
	int base = (int)type & ~SANDBOX_CHECK_NO_REPORT;
	if (base != SANDBOX_FILTER_NONE) {
		va_list ap;
		va_start(ap, type);
		name = va_arg(ap, const char *);
		va_end(ap);
	}
	return check_named(pid, operation, type, name);
}

/* The same, for the process an audit token names (its pid, the token's
   sixth word): authd asks so about its clients. */
int sandbox_check_by_audit_token(audit_token_t token, const char *operation, enum sandbox_filter_type type, ...) {
	const char *name = NULL;
	int base = (int)type & ~SANDBOX_CHECK_NO_REPORT;
	if (base != SANDBOX_FILTER_NONE) {
		va_list ap;
		va_start(ap, type);
		name = va_arg(ap, const char *);
		va_end(ap);
	}
	return check_named((pid_t)token.val[5], operation, type, name);
}

static int check_named(pid_t pid, const char *operation, enum sandbox_filter_type type, const char *name) {
	int kind = -1;
	int base = (int)type & ~SANDBOX_CHECK_NO_REPORT;
	switch (base) {
	case SANDBOX_FILTER_PATH:
		kind = 0;
		break;
	case SANDBOX_FILTER_GLOBAL_NAME:
		kind = SBN_GLOBAL_NAME;
		break;
	case SANDBOX_FILTER_LOCAL_NAME:
		kind = SBN_LOCAL_NAME;
		break;
	case SANDBOX_FILTER_PREFERENCE_DOMAIN:
		kind = SBN_PREFERENCE_DOMAIN;
		break;
	default:
		/* An argument this system has no filter for: none is given. */
		kind = -1;
		name = NULL;
		break;
	}
	/* No operation: whether the process is sandboxed at all. */
	if (operation == NULL) {
		struct sb_check_args args;
		memset(&args, 0, sizeof(args));
		args.pid = pid;
		args.name_kind = -1;
		args.operation = (uint64_t)(uintptr_t)"";
		if (__mac_syscall(SB_POLICY_NAME, SB_CALL_CHECK, &args) != 0)
			return errno == ENOENT || errno == ENOSYS || errno == EINVAL ? 0 : -1;
		return args.sandboxed ? 1 : 0;
	}
	int denied = 0;
	if (check_one(pid, operation, kind, name, &denied) != 0) {
		/* No policy loaded: no process is sandboxed. */
		if (errno == ENOENT || errno == ENOSYS || errno == EINVAL)
			return 0;
		return -1;
	}
	if (denied && kind == SBN_GLOBAL_NAME && name != NULL)
		for (size_t i = 0; i < sizeof(service_aliases) / sizeof(service_aliases[0]); i++) {
			if (strcmp(service_aliases[i][0], name) != 0)
				continue;
			for (int j = 1; j < 4 && service_aliases[i][j] != NULL && denied; j++)
				if (check_one(pid, operation, kind, service_aliases[i][j], &denied) != 0)
					return -1;
		}
	if (denied && kind == SBN_GLOBAL_NAME && name != NULL && strcmp(operation, "mach-lookup") == 0 &&
	    check_user_client(pid, name, &denied) != 0)
		return -1;
	return denied ? 1 : 0;
}

/*
 * Sandbox extensions: a token one process issues so that a sandboxed
 * process may reach a path its profile denies. Interface from Chromium's
 * sandbox/mac/seatbelt_extension.cc (BSD-3-Clause, The Chromium Authors,
 * 2017): char *sandbox_extension_issue_file(const char *type, const char
 * *path, uint32_t flags), NULL on failure; int64_t
 * sandbox_extension_consume(const char *token), a handle > 0 on success;
 * int sandbox_extension_release(int64_t handle), 0 on success; the types
 * APP_SANDBOX_READ and APP_SANDBOX_READ_WRITE (const char *).
 *
 * The kernel's sandbox policy has no extensions yet, so none is issued or
 * consumed: each call fails, said once in the log (a noisy stub, the first
 * step). A sandboxed process keeps exactly what its profile allows.
 *
 * MINKAR-INTERFACE-UNSOURCED: the text of the two types. Their own names
 * here; no caller reads them, only passes them back.
 */
extern void _minkar_stub(const char *what, const void *caller);

const char *APP_SANDBOX_READ = "org.minkar.sandbox-extension.read";
const char *APP_SANDBOX_READ_WRITE = "org.minkar.sandbox-extension.read-write";

char *sandbox_extension_issue_file(const char *type, const char *path, uint32_t flags);
int64_t sandbox_extension_consume(const char *token);
int sandbox_extension_release(int64_t handle);

char *
sandbox_extension_issue_file(const char *type, const char *path, uint32_t flags)
{
	static int said;

	(void)type;
	(void)path;
	(void)flags;
	if (!__atomic_exchange_n(&said, 1, __ATOMIC_RELAXED))
		_minkar_stub(__func__, __builtin_return_address(0));
	errno = ENOTSUP;
	return NULL;
}

int64_t
sandbox_extension_consume(const char *token)
{
	static int said;

	(void)token;
	if (!__atomic_exchange_n(&said, 1, __ATOMIC_RELAXED))
		_minkar_stub(__func__, __builtin_return_address(0));
	errno = ENOTSUP;
	return -1;
}

int
sandbox_extension_release(int64_t handle)
{
	(void)handle;
	/* Nothing was ever consumed, so no handle is valid. */
	errno = EINVAL;
	return -1;
}
