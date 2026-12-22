/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * libsandbox.1's functions that the designated apps import, on Minkar's
 * own sandbox (Libraries/Libsystem/libsystem_sandbox and the kernel's
 * MinkarSandbox policy).
 *
 * Source of the interface: the tree's xnu tests under the APSL 2.0
 * (Kernel/xnu/tests/vfs/sandbox_fstat.c, sandbox_type_error.c,
 * named_forks.c, statfs_ext.c), which use these functions through
 * <sandbox/libsandbox.h>:
 * - sandbox_params_t and sandbox_profile_t are handles a caller keeps and
 *   compares with NULL; nothing there reads inside them.
 * - sandbox_create_params(void) gives a params handle, or NULL with errno
 *   set (the tests check it with T_ASSERT_POSIX_NOTNULL).
 * - sandbox_compile_string(const char *profile, sandbox_params_t params,
 *   char **error) gives a profile handle, or NULL with errno set; the tests
 *   pass the address of a char * that starts NULL for the error.
 * - sandbox_free_profile(sandbox_profile_t) frees a profile.
 *
 * - Chromium's sandbox/mac/seatbelt.cc (BSD-3-Clause, The Chromium Authors,
 *   2016) declares the rest it calls, and how it reads their results:
 *   int sandbox_set_param(params, const char *key, const char *value), 0
 *   on success; int sandbox_apply(profile), 0 on success, else errno says
 *   why; void sandbox_free_params(params). It also declares what the two
 *   handles hold, and reads it: a profile is { char *builtin; const
 *   uint8_t *data; size_t size; }, whose data and size it copies after
 *   sandbox_compile_string; it applies a compiled profile by filling one
 *   of its own (builtin NULL) for sandbox_apply. Params are { const char
 *   **params; size_t size; size_t available; }, which it does not read;
 *   kept in that layout all the same.
 * sandbox_apply_container has no source in the tree: neither its
 * arguments nor its result. It is a noisy stub that reads no argument and
 * applies nothing; it fails (see below), so a caller that needs the
 * profile applied does not go on as if it were.
 */

#include <errno.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include "sbpl.h"

extern void _minkar_stub(const char *what, const void *caller);

/* The handles' contents: this file's own. */
struct minkar_sandbox_params {
	/* key, value, ..., NULL, for sbpl_compile (sandbox_set_param). */
	const char **params;
	size_t size;		/* strings in params, the NULL not counted */
	size_t available;	/* entries params has room for */
};

struct minkar_sandbox_profile {
	char *builtin;		/* a built-in profile's name; Minkar has none */
	const uint8_t *data;	/* the compiled profile (sbblob.h) */
	size_t size;
};

typedef struct minkar_sandbox_params *sandbox_params_t;
typedef struct minkar_sandbox_profile *sandbox_profile_t;

sandbox_params_t sandbox_create_params(void);
sandbox_profile_t sandbox_compile_string(const char *profile_string, sandbox_params_t params, char **error);
void sandbox_free_profile(sandbox_profile_t profile);
int sandbox_set_param(sandbox_params_t params, const char *key, const char *value);
void sandbox_free_params(sandbox_params_t params);
int sandbox_apply(sandbox_profile_t profile);
int sandbox_apply_container(void);
extern int __mac_syscall(const char *policy, int call, void *arg);

sandbox_params_t
sandbox_create_params(void)
{
	sandbox_params_t params = calloc(1, sizeof(*params));

	if (params == NULL)
		return NULL;
	params->params = calloc(1, sizeof(*params->params));
	params->available = 1;
	if (params->params == NULL) {
		free(params);
		errno = ENOMEM;
		return NULL;
	}
	return params;
}

sandbox_profile_t
sandbox_compile_string(const char *profile_string, sandbox_params_t params, char **error)
{
	char message[256] = "";
	sandbox_profile_t profile;
	size_t size = 0;
	uint8_t *blob;

	if (error != NULL)
		*error = NULL;
	if (profile_string == NULL) {
		if (error != NULL)
			*error = strdup("no profile");
		errno = EINVAL;
		return NULL;
	}
	blob = sbpl_compile(profile_string, params != NULL ? params->params : NULL,
	    &size, message, sizeof(message));
	if (blob == NULL) {
		if (error != NULL)
			*error = strdup(message[0] != '\0' ? message : "the profile could not be compiled");
		errno = EINVAL;
		return NULL;
	}
	profile = calloc(1, sizeof(*profile));
	if (profile == NULL) {
		free(blob);
		errno = ENOMEM;
		return NULL;
	}
	profile->data = blob;
	profile->size = size;
	return profile;
}

void
sandbox_free_profile(sandbox_profile_t profile)
{
	if (profile == NULL)
		return;
	free(profile->builtin);
	free((void *)profile->data);
	free(profile);
}

/* A parameter the profile reads with (param "key"); copied. A key set
   twice keeps its last value, which sbpl_compile finds first. */
int
sandbox_set_param(sandbox_params_t params, const char *key, const char *value)
{
	const char **list;
	char *k, *v;

	if (params == NULL || key == NULL || value == NULL) {
		errno = EINVAL;
		return -1;
	}
	k = strdup(key);
	v = strdup(value);
	list = params->params;
	if (k != NULL && v != NULL && params->size + 3 > params->available) {
		list = realloc(params->params, (params->size + 3) * sizeof(*list));
		if (list != NULL) {
			params->params = list;
			params->available = params->size + 3;
		}
	}
	if (k == NULL || v == NULL || list == NULL) {
		free(k);
		free(v);
		errno = ENOMEM;
		return -1;
	}
	/* The newest first: a lookup that takes the first match sees it. */
	memmove(list + 2, list, (params->size + 1) * sizeof(*list));
	list[0] = k;
	list[1] = v;
	params->size += 2;
	return 0;
}

void
sandbox_free_params(sandbox_params_t params)
{
	size_t i;

	if (params == NULL)
		return;
	for (i = 0; i < params->size; i++)
		free((void *)params->params[i]);
	free(params->params);
	free(params);
}

/* The compiled profile, applied to this process by the kernel's sandbox
   policy, as sandbox_init does. It cannot be undone; a failure leaves the
   process as it was and says why in errno. */
int
sandbox_apply(sandbox_profile_t profile)
{
	struct sb_set_profile_args args;

	/* A built-in profile by name: Minkar has none to apply. */
	if (profile != NULL && profile->builtin != NULL) {
		errno = ENOENT;
		return -1;
	}
	if (profile == NULL || profile->data == NULL) {
		errno = EINVAL;
		return -1;
	}
	args.blob = (uint64_t)(uintptr_t)profile->data;
	args.size = profile->size;
	return __mac_syscall(SB_POLICY_NAME, SB_CALL_SET_PROFILE, &args) == 0 ? 0 : -1;
}

/*
 * MINKAR-INTERFACE-UNSOURCED-WAITING: the arguments and the result of
 * sandbox_apply_container. No source gives them (the tree's xnu tests use
 * sandbox_apply, not this). It reads no argument, applies nothing and
 * returns -1 with errno ENOTSUP, the failure convention of sandbox_apply in
 * those tests (T_ASSERT_POSIX_SUCCESS): a profile that cannot be applied
 * fails, it is never ignored. See Docs/Licensing.md.
 * Searched for in group cr/unsourced-11 (21 Dec 2026) without a source; not
 * searched again (Docs/Licensing.md).
 */
int
sandbox_apply_container(void)
{
	static int said;

	if (!__atomic_exchange_n(&said, 1, __ATOMIC_RELAXED))
		_minkar_stub(__func__, __builtin_return_address(0));
	errno = ENOTSUP;
	return -1;
}
