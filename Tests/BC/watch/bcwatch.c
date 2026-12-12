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
 * bcwatch OUT EXECUTABLE [SECONDS]: gate BC's watcher (Docs/ROADMAP.md,
 * lane BC). Started by bc-run.sh, as root, before the app; it waits for a
 * process running EXECUTABLE and follows how far dyld got in it through
 * dyld's remote introspection (_dyld_process_info_create), from outside:
 * the app is the published binary, with nothing inserted into it, so a
 * hardened app or one dyld restricts is watched the same way. It appends
 * to OUT:
 *
 *   init   dyld loaded the app and every library it links and is running
 *          their initializers (dyld_process_state_running_initializers);
 *   main   dyld jumped into the app's main function
 *          (dyld_process_state_program_running);
 *   watch=...  what it could not do (no process within SECONDS, no task).
 *
 * It ends at main, when the process ends, or after SECONDS (40).
 */

#include <errno.h>
#include <fcntl.h>
#include <libproc.h>
#include <mach/mach.h>
#include <mach-o/dyld_process_info.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>
#include <unistd.h>

static const char *out;

static void
mark(const char *what)
{
	int fd = open(out, O_WRONLY | O_CREAT | O_APPEND, 0644);

	if (fd < 0)
		return;
	write(fd, what, strlen(what));
	write(fd, "\n", 1);
	close(fd);
}

static double
now(void)
{
	struct timeval tv;

	gettimeofday(&tv, NULL);
	return tv.tv_sec + tv.tv_usec / 1e6;
}

/* The newest process whose executable is path, or 0. */
static pid_t
find(const char *path)
{
	static pid_t pids[8192];
	char p[PROC_PIDPATHINFO_MAXSIZE];
	int n = proc_listallpids(pids, sizeof(pids));
	pid_t best = 0;

	for (int i = 0; i < n; i++) {
		if (pids[i] <= best || proc_pidpath(pids[i], p, sizeof(p)) <= 0)
			continue;
		if (strcmp(p, path) == 0)
			best = pids[i];
	}
	return best;
}

int
main(int argc, char **argv)
{
	if (argc < 3) {
		fprintf(stderr, "usage: bcwatch OUT EXECUTABLE [SECONDS]\n");
		return 2;
	}
	out = argv[1];
	const char *path = argv[2];
	double until = now() + (argc > 3 ? atof(argv[3]) : 40);
	char real[PATH_MAX];

	if (realpath(path, real) != NULL)
		path = real;

	pid_t pid = 0;
	while (pid == 0 && now() < until) {
		pid = find(path);
		if (pid == 0)
			usleep(2000);
	}
	if (pid == 0) {
		mark("watch=no process");
		return 1;
	}

	task_t task;
	if (task_for_pid(mach_task_self(), pid, &task) != KERN_SUCCESS) {
		mark("watch=no task");
		return 1;
	}

	int inited = 0;
	while (now() < until) {
		kern_return_t kr;
		dyld_process_info info = _dyld_process_info_create(task, 0, &kr);
		if (info == NULL) {
			if (kill(pid, 0) != 0 && errno == ESRCH)
				break;
			usleep(2000);
			continue;
		}
		dyld_process_state_info state;
		_dyld_process_info_get_state(info, &state);
		_dyld_process_info_release(info);
		if (!inited && state.dyldState >= dyld_process_state_running_initializers &&
		    state.dyldState != dyld_process_state_terminated_before_inits) {
			mark("init");
			inited = 1;
		}
		if (state.dyldState == dyld_process_state_program_running ||
		    state.dyldState == dyld_process_state_dyld_terminated) {
			if (!inited)
				mark("init");
			mark("main");
			return 0;
		}
		if (state.dyldState == dyld_process_state_terminated_before_inits)
			break;
		usleep(2000);
	}
	return 0;
}
