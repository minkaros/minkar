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
 *   compares with NULL; nothing there reads inside them, so what they
 *   point to is this file's own (not interface).
 * - sandbox_create_params(void) gives a params handle, or NULL with errno
 *   set (the tests check it with T_ASSERT_POSIX_NOTNULL).
 * - sandbox_compile_string(const char *profile, sandbox_params_t params,
 *   char **error) gives a profile handle, or NULL with errno set; the tests
 *   pass the address of a char * that starts NULL for the error.
 * - sandbox_free_profile(sandbox_profile_t) frees a profile.
 *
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
	/* key, value, ..., NULL, for sbpl_compile; nothing sets a
	   parameter yet (no designated app imports a setter). */
	const char **list;
};

struct minkar_sandbox_profile {
	uint8_t *blob;	/* the compiled profile (sbblob.h) */
	size_t size;
};

typedef struct minkar_sandbox_params *sandbox_params_t;
typedef struct minkar_sandbox_profile *sandbox_profile_t;

sandbox_params_t sandbox_create_params(void);
sandbox_profile_t sandbox_compile_string(const char *profile_string, sandbox_params_t params, char **error);
void sandbox_free_profile(sandbox_profile_t profile);
int sandbox_apply_container(void);

sandbox_params_t
sandbox_create_params(void)
{
	sandbox_params_t params = calloc(1, sizeof(*params));

	if (params == NULL)
		return NULL;
	params->list = calloc(1, sizeof(*params->list));
	if (params->list == NULL) {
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
	blob = sbpl_compile(profile_string, params != NULL ? params->list : NULL,
	    &size, message, sizeof(message));
	if (blob == NULL) {
		if (error != NULL)
			*error = strdup(message[0] != '\0' ? message : "the profile could not be compiled");
		errno = EINVAL;
		return NULL;
	}
	profile = malloc(sizeof(*profile));
	if (profile == NULL) {
		free(blob);
		errno = ENOMEM;
		return NULL;
	}
	profile->blob = blob;
	profile->size = size;
	return profile;
}

void
sandbox_free_profile(sandbox_profile_t profile)
{
	if (profile == NULL)
		return;
	free(profile->blob);
	free(profile);
}

/*
 * MINKAR-INTERFACE-UNSOURCED: the arguments and the result of
 * sandbox_apply_container. No source gives them (the tree's xnu tests use
 * sandbox_apply, not this). It reads no argument, applies nothing and
 * returns -1 with errno ENOTSUP, the failure convention of sandbox_apply in
 * those tests (T_ASSERT_POSIX_SUCCESS): a profile that cannot be applied
 * fails, it is never ignored. See Docs/Licensing.md.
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
