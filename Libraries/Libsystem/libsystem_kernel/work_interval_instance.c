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
 *
 * Work interval instances (sys/work_interval.h), which libdispatch's
 * os_workgroup uses and Darwin 25's published libsyscall leaves out. An
 * instance holds one interval's start, deadline, finish and complexity;
 * starting and updating it record them, and finishing it tells the kernel
 * of the whole interval through work_interval_notify(), as a work
 * interval's own notification does. No telemetry is kept: it reads as 0.
 */

#include <errno.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/work_interval.h>

struct work_interval_instance {
	work_interval_t wii_interval;
	uint64_t wii_start;
	uint64_t wii_deadline;
	uint64_t wii_finish;
	uint64_t wii_complexity;
};

work_interval_instance_t
work_interval_instance_alloc(work_interval_t interval_handle)
{
	/* libsystem_kernel's malloc (Libc's, through _libkernel_functions). */
	work_interval_instance_t instance = malloc(sizeof(*instance));

	if (instance != NULL) {
		memset(instance, 0, sizeof(*instance));
		instance->wii_interval = interval_handle;
	}
	return instance;
}

void
work_interval_instance_free(work_interval_instance_t instance)
{
	free(instance);
}

void
work_interval_instance_clear(work_interval_instance_t instance)
{
	work_interval_t interval = instance->wii_interval;

	memset(instance, 0, sizeof(*instance));
	instance->wii_interval = interval;
}

void
work_interval_instance_set_start(work_interval_instance_t instance, uint64_t start)
{
	instance->wii_start = start;
}

void
work_interval_instance_set_deadline(work_interval_instance_t instance, uint64_t deadline)
{
	instance->wii_deadline = deadline;
}

void
work_interval_instance_set_finish(work_interval_instance_t instance, uint64_t finish)
{
	instance->wii_finish = finish;
}

void
work_interval_instance_set_complexity(work_interval_instance_t instance, uint64_t complexity)
{
	instance->wii_complexity = complexity;
}

int
work_interval_instance_start(work_interval_instance_t instance)
{
	if (instance == NULL || instance->wii_interval == NULL) {
		errno = EINVAL;
		return -1;
	}
	return 0;
}

int
work_interval_instance_update(work_interval_instance_t instance)
{
	return work_interval_instance_start(instance);
}

int
work_interval_instance_finish(work_interval_instance_t instance)
{
	if (work_interval_instance_start(instance) != 0)
		return -1;
	return work_interval_notify(instance->wii_interval, instance->wii_start,
	    instance->wii_finish, instance->wii_deadline, 0, 0);
}

void
work_interval_instance_get_telemetry_data(work_interval_instance_t instance,
    struct work_interval_data *data, size_t size)
{
	(void)instance;
	memset(data, 0, size);
}
