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
 * The kernel's side of the provisioning profile service (ProfileService.h):
 * a launch that needs a profile waits here for profilecheckd's answer.
 *
 * The requests wait in a few slots. profilecheckd takes a queued one
 * (MCI_SYSCALL_PROFILE_WAIT) and answers it (MCI_SYSCALL_PROFILE_REPLY);
 * the launch waits for the answer at most kAnswerSeconds. Everything fails
 * closed: no profilecheckd, a full queue, a timeout, an interrupted wait or
 * a malformed answer all refuse the launch.
 */

#include "MinkarCodeIntegrity.h"
#include "ProfileService.h"

#include <IOKit/IOLocks.h>
#include <IOKit/IOLib.h>

extern "C" {
#include <sys/param.h>
#include <sys/errno.h>
#include <sys/proc.h>
#include <sys/vnode.h>
#include <sys/codesign.h>
#include <kern/cs_blobs.h>
#include <kern/clock.h>

vnode_t proc_getexecutablevnode(proc_t p);
uint64_t proc_uniqueid(proc_t p);
task_t proc_task(proc_t p);
extern boolean_t IOTaskHasEntitlement(task_t task, const char *entitlement);
int csproc_get_platform_binary(struct proc *p);
}

#define kSlots		8
#define kAnswerSeconds	30

enum slot_state {
	SLOT_FREE = 0,
	SLOT_QUEUED,	/* waiting for profilecheckd to take it */
	SLOT_TAKEN,	/* profilecheckd has it */
	SLOT_ANSWERED,
};

struct slot {
	enum slot_state state;
	struct mci_profile_request request;
	int allow;
	char reason[MCI_PROFILE_REASON_MAX];
};

static IOLock *sProfileLock;
static struct slot sSlots[kSlots];
static uint64_t sNextID = 1;
static int sQueued;		/* event: a request was queued */
static pid_t sServicePid;	/* 0: none yet */
static uint64_t sServiceUnique;

int
mci_profile_init(void)
{
	sProfileLock = IOLockAlloc();
	return sProfileLock != NULL ? 0 : ENOMEM;
}

/* Whether the process registered as the service is still the same one. */
static bool
service_alive(pid_t pid, uint64_t unique)
{
	proc_t p;
	bool alive;

	if (pid == 0) {
		return false;
	}
	p = proc_find(pid);
	if (p == NULL) {
		return false;
	}
	alive = proc_uniqueid(p) == unique;
	proc_rele(p);
	return alive;
}

/* Only a platform binary with the service's entitlement. */
static bool
may_serve(proc_t p)
{
	return csproc_get_platform_binary(p)
	    && IOTaskHasEntitlement(proc_task(p), MCI_PROFILE_SERVICE_ENTITLEMENT);
}

/* Registers p as the service, or answers EBUSY when another one lives. */
static int
register_service(proc_t p)
{
	pid_t pid;
	uint64_t unique;

	IOLockLock(sProfileLock);
	pid = sServicePid;
	unique = sServiceUnique;
	IOLockUnlock(sProfileLock);
	if (pid == proc_pid(p) && unique == proc_uniqueid(p)) {
		return 0;
	}
	if (service_alive(pid, unique)) {
		return EBUSY;
	}

	IOLockLock(sProfileLock);
	/* A request a dead service had taken is answered: refused. */
	for (int i = 0; i < kSlots; i++) {
		if (sSlots[i].state == SLOT_TAKEN) {
			sSlots[i].state = SLOT_ANSWERED;
			sSlots[i].allow = 0;
			strlcpy(sSlots[i].reason, "the profile service ended before answering",
			    sizeof(sSlots[i].reason));
			IOLockWakeup(sProfileLock, &sSlots[i], false);
		}
	}
	sServicePid = proc_pid(p);
	sServiceUnique = proc_uniqueid(p);
	IOLockUnlock(sProfileLock);
	LOG("profile service: pid %d", proc_pid(p));
	return 0;
}

int
mci_profile_wait(proc_t p, user_addr_t arg)
{
	struct mci_profile_request request;
	int error;

	if (!may_serve(p)) {
		return EPERM;
	}
	error = register_service(p);
	if (error) {
		return error;
	}

	IOLockLock(sProfileLock);
	for (;;) {
		int i;
		for (i = 0; i < kSlots && sSlots[i].state != SLOT_QUEUED; i++) {
		}
		if (i < kSlots) {
			sSlots[i].state = SLOT_TAKEN;
			request = sSlots[i].request;
			break;
		}
		if (IOLockSleep(sProfileLock, &sQueued, THREAD_ABORTSAFE) != THREAD_AWAKENED) {
			IOLockUnlock(sProfileLock);
			return EINTR;
		}
	}
	IOLockUnlock(sProfileLock);

	error = copyout(&request, arg, sizeof(request));
	if (error) {
		/* Not delivered: refused, not left to time out. */
		IOLockLock(sProfileLock);
		for (int i = 0; i < kSlots; i++) {
			if (sSlots[i].state == SLOT_TAKEN && sSlots[i].request.id == request.id) {
				sSlots[i].state = SLOT_ANSWERED;
				sSlots[i].allow = 0;
				strlcpy(sSlots[i].reason, "the request could not be given to the profile service",
				    sizeof(sSlots[i].reason));
				IOLockWakeup(sProfileLock, &sSlots[i], false);
			}
		}
		IOLockUnlock(sProfileLock);
	}
	return error;
}

int
mci_profile_reply(proc_t p, user_addr_t arg)
{
	struct mci_profile_reply reply;
	int error;

	if (!may_serve(p)) {
		return EPERM;
	}
	error = copyin(arg, &reply, sizeof(reply));
	if (error) {
		return error;
	}
	reply.reason[sizeof(reply.reason) - 1] = '\0';

	IOLockLock(sProfileLock);
	if (proc_pid(p) != sServicePid || proc_uniqueid(p) != sServiceUnique) {
		IOLockUnlock(sProfileLock);
		return EPERM;
	}
	error = ESRCH;
	for (int i = 0; i < kSlots; i++) {
		if (sSlots[i].state == SLOT_TAKEN && sSlots[i].request.id == reply.id) {
			sSlots[i].state = SLOT_ANSWERED;
			sSlots[i].allow = reply.allow == 1;
			strlcpy(sSlots[i].reason, reply.reason, sizeof(sSlots[i].reason));
			IOLockWakeup(sProfileLock, &sSlots[i], false);
			error = 0;
			break;
		}
	}
	IOLockUnlock(sProfileLock);
	return error;
}

int
mci_profile_check(proc_t p, struct cs_blob *blob, char *reason, size_t reasonlen)
{
	struct mci_profile_request request;
	const uint8_t *cdhash = csblob_get_cdhash(blob);
	pid_t pid;
	uint64_t unique, deadline;
	vnode_t vp;
	int len = sizeof(request.path);
	int i, allow;

	bzero(&request, sizeof(request));
	request.pid = proc_pid(p);
	request.hash_type = csblob_get_hashtype(blob);
	if (cdhash == NULL) {
		strlcpy(reason, "its signature has no CodeDirectory hash", reasonlen);
		return EPERM;
	}
	memcpy(request.cdhash, cdhash, sizeof(request.cdhash));
	vp = proc_getexecutablevnode(p);
	if (vp == NULLVP) {
		strlcpy(reason, "its executable is not known", reasonlen);
		return EPERM;
	}
	if (vn_getpath(vp, request.path, &len) != 0) {
		vnode_put(vp);
		strlcpy(reason, "its executable's path is not known", reasonlen);
		return EPERM;
	}
	vnode_put(vp);

	IOLockLock(sProfileLock);
	pid = sServicePid;
	unique = sServiceUnique;
	IOLockUnlock(sProfileLock);
	if (!service_alive(pid, unique)) {
		strlcpy(reason, "the profile service is not running", reasonlen);
		return EPERM;
	}

	IOLockLock(sProfileLock);
	for (i = 0; i < kSlots && sSlots[i].state != SLOT_FREE; i++) {
	}
	if (i == kSlots) {
		IOLockUnlock(sProfileLock);
		strlcpy(reason, "too many launches wait for the profile service", reasonlen);
		return EPERM;
	}
	request.id = sNextID++;
	sSlots[i].request = request;
	sSlots[i].allow = 0;
	sSlots[i].reason[0] = '\0';
	sSlots[i].state = SLOT_QUEUED;
	IOLockWakeup(sProfileLock, &sQueued, false);

	clock_interval_to_deadline(kAnswerSeconds, NSEC_PER_SEC, &deadline);
	while (sSlots[i].state != SLOT_ANSWERED) {
		/* Timed out, or the launching process was killed: refused. */
		if (IOLockSleepDeadline(sProfileLock, &sSlots[i], deadline, THREAD_ABORTSAFE) != THREAD_AWAKENED) {
			break;
		}
	}
	if (sSlots[i].state == SLOT_ANSWERED) {
		allow = sSlots[i].allow;
		strlcpy(reason, sSlots[i].reason, reasonlen);
	} else {
		allow = 0;
		strlcpy(reason, "the profile service did not answer", reasonlen);
	}
	sSlots[i].state = SLOT_FREE;
	IOLockUnlock(sProfileLock);
	if (!allow && reason[0] == '\0') {
		strlcpy(reason, "its provisioning profile does not allow it", reasonlen);
	}
	return allow ? 0 : EPERM;
}
