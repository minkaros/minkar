/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * reallocf() for dyld's static libc. Libc-1752 leaves it to libmalloc,
 * which dyld-750 does not link; getcwd() and opendir() call it. Until dyld
 * moves to Darwin 25 (stage 3, block 1, step 7).
 */
#include <stdlib.h>

void *
reallocf(void *ptr, size_t size)
{
	void *p = realloc(ptr, size);

	/* As realloc(), but the old block is freed when it fails. */
	if (p == NULL && ptr != NULL && size != 0)
		free(ptr);
	return p;
}
