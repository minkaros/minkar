/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * openp: opens a file found along a colon-separated list of directories
 * (searchp.c), with fopen()'s mode. On success the name it was opened by
 * is left in buf; on failure it returns NULL with errno set.
 */

#include "config.h"

struct open_arg {
	const char	*mode;
	FILE		*fp;
};

static int
try_open(const char *name, void *argp)
{
	struct open_arg *arg = argp;

	arg->fp = fopen(name, arg->mode);
	return arg->fp != NULL ? 0 : -1;
}

FILE *
openp(const char *list, const char *file, char *buf, size_t size,
    const char *mode)
{
	struct open_arg arg = { mode, NULL };

	if (searchp(list, file, buf, size, try_open, &arg) != 0)
		return NULL;
	return arg.fp;
}
