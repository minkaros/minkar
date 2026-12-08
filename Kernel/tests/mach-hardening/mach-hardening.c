/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * mach-hardening: the image test's helper for Darwin 25's Mach IPC
 * hardening (minkar-tests image/mach-hardening.sh). It is installed in
 * the sysroot, so the image build signs it and puts it in the static
 * trust cache: it runs as a platform binary, which gets the strictest
 * IPC policy and the platform restrictions once the kernel's shortcuts
 * are gone (SHORTCUT(KX1 2.6), kern_exec.c).
 *
 *   mach-hardening status         the task's IPC space policy, platform
 *                                 restrictions and EXC_GUARD behaviour
 *   mach-hardening kobject-reply  a MIG call to a kernel object (the host
 *                                 port) whose reply port is an ordinary
 *                                 receive right: hardened, guard 0x9
 *                                 (kGUARD_EXC_KOBJECT_REPLY_PORT_SEMANTICS)
 *                                 kills the task
 *   mach-hardening invalid-name   mach_port_deallocate of a name the task
 *                                 does not have: kGUARD_EXC_INVALID_NAME,
 *                                 fatal under platform restrictions
 *   mach-hardening spawn CASE     runs "mach-hardening CASE" in a child and
 *                                 reports how it ended and its exit reason
 *   mach-hardening roundtrip      bootstrap_look_up, an XPC pipe,
 *                                 CFMessagePort, IOServiceGetMatchingServices
 *                                 and SCDynamicStore, each a request and its
 *                                 answer
 *   mach-hardening launch-msg     launch_msg's request and answer, on its own:
 *                                 before stage 3 step 9e its protocol sent
 *                                 out-of-line port arrays, which the
 *                                 hardening refuses
 *
 * Every line printed is "key: value" or "key=value", for the test to match.
 */

#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <SystemConfiguration/SystemConfiguration.h>
#include <errno.h>
#include <launch.h>
#include <libproc.h>
#include <mach/mach.h>
#include <mach/message.h>
#include <pthread.h>
#include <servers/bootstrap.h>
#include <signal.h>
#include <spawn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/event.h>
#include <sys/reason.h>
#include <sys/wait.h>
#include <unistd.h>
#include <xpc/xpc.h>
#include <xpc/launchd.h>

extern char **environ;

/* Darwin 25's private values (bsd/sys/proc_info_private.h, ipc_types.h). */
#ifndef PROC_PIDEXITREASONBASICINFO
#define PROC_PIDEXITREASONBASICINFO 25
#endif
#define SPACE_POLICY_PLATFORM	0x0004
#define SPACE_POLICY_OPTED_OUT	0x0080
/* task_security_config: platform_restrictions_version, bits 3 to 5. */
#define SECURITY_CONFIG_RESTRICTIONS(v)	(((v) >> 3) & 0x7)

/* ---- status ---------------------------------------------------------- */

static int
status(void)
{
	struct task_ipc_space_policy_info pol = { 0 };
	struct task_security_config_info sec = { 0 };
	mach_msg_type_number_t n;
	task_exc_guard_behavior_t guard = 0;
	kern_return_t kr;

	n = TASK_IPC_SPACE_POLICY_INFO_COUNT;
	kr = task_info(mach_task_self(), TASK_IPC_SPACE_POLICY_INFO, (task_info_t)&pol, &n);
	printf("space_policy=0x%x kr=0x%x\n", pol.space_policy, kr);
	printf("platform=%s\n", (pol.space_policy & SPACE_POLICY_PLATFORM) ? "yes" : "no");
	printf("hardening=%s\n", kr != KERN_SUCCESS ? "unknown" :
	    (pol.space_policy & SPACE_POLICY_OPTED_OUT) ? "opted-out" : "enforced");

	n = TASK_SECURITY_CONFIG_INFO_COUNT;
	kr = task_info(mach_task_self(), TASK_SECURITY_CONFIG_INFO, (task_info_t)&sec, &n);
	printf("security_config=0x%x kr=0x%x\n", sec.config, kr);
	printf("platform_restrictions=%u\n", SECURITY_CONFIG_RESTRICTIONS(sec.config));

	kr = task_get_exc_guard_behavior(mach_task_self(), &guard);
	printf("exc_guard_behavior=0x%x kr=0x%x\n", guard, kr);
	printf("mach_port_guards=%s\n", (guard & TASK_EXC_GUARD_MP_FATAL) ? "fatal" :
	    (guard & TASK_EXC_GUARD_MP_DELIVER) ? "delivered" : "off");
	return 0;
}

/* ---- (i) a kobject call with an ordinary reply port ------------------- */

/* host_info (MIG routine 200 of mach_host) for HOST_BASIC_INFO. */
struct host_info_request {
	mach_msg_header_t	header;
	NDR_record_t		ndr;
	host_flavor_t		flavor;
	mach_msg_type_number_t	count;
};
struct host_info_reply {
	mach_msg_header_t	header;
	NDR_record_t		ndr;
	kern_return_t		ret;
	char			rest[512];
};

static int
kobject_reply(void)
{
	union {
		struct host_info_request req;
		struct host_info_reply rep;
	} m;
	mach_port_t reply;
	mach_msg_return_t mr;
	kern_return_t kr;

	/* An ordinary receive right: not MPO_REPLY_PORT, which MIG uses. */
	kr = mach_port_allocate(mach_task_self(), MACH_PORT_RIGHT_RECEIVE, &reply);
	if (kr != KERN_SUCCESS) {
		printf("kobject-reply: allocate kr=0x%x\n", kr);
		return 1;
	}
	memset(&m, 0, sizeof(m));
	m.req.header.msgh_bits = MACH_MSGH_BITS(MACH_MSG_TYPE_COPY_SEND, MACH_MSG_TYPE_MAKE_SEND_ONCE);
	m.req.header.msgh_size = sizeof(m.req);
	m.req.header.msgh_remote_port = mach_host_self();
	m.req.header.msgh_local_port = reply;
	m.req.header.msgh_id = 200;
	m.req.ndr = NDR_record;
	m.req.flavor = HOST_BASIC_INFO;
	m.req.count = HOST_BASIC_INFO_COUNT;
	printf("kobject-reply: sending\n");
	fflush(stdout);
	mr = mach_msg2(&m, MACH64_SEND_MSG | MACH64_RCV_MSG | MACH64_SEND_KOBJECT_CALL |
	    MACH64_RCV_TIMEOUT, m.req.header, sizeof(m.req), sizeof(m.rep), reply, 5000, 0);
	/* Reached only when the kernel let the call through. */
	printf("kobject-reply: mr=0x%x id=%d ret=0x%x\n", mr,
	    mr == MACH_MSG_SUCCESS ? m.rep.header.msgh_id : 0,
	    mr == MACH_MSG_SUCCESS ? m.rep.ret : 0);
	return mr == MACH_MSG_SUCCESS ? 0 : 1;
}

/* ---- (ii) a name the task does not have ------------------------------ */

static int
invalid_name(void)
{
	mach_port_name_t name = MACH_PORT_NULL;
	kern_return_t kr;

	/* A name that was valid once and is no longer: its generation moved on. */
	if (mach_port_allocate(mach_task_self(), MACH_PORT_RIGHT_RECEIVE, &name) != KERN_SUCCESS)
		return 1;
	mach_port_mod_refs(mach_task_self(), name, MACH_PORT_RIGHT_RECEIVE, -1);
	printf("invalid-name: deallocating 0x%x\n", name);
	fflush(stdout);
	kr = mach_port_deallocate(mach_task_self(), name);
	/* Reached only when the guard is not fatal. */
	printf("invalid-name: kr=0x%x\n", kr);
	return 0;
}

/* ---- spawn: a case in a child, and how it ended ----------------------- */

static int
spawn(const char *self, const char *what)
{
	char *argv[] = { (char *)self, (char *)what, NULL };
	struct proc_exitreasonbasicinfo beri;
	struct kevent ev;
	pid_t pid;
	int kq, status, err, got = -1;

	fflush(stdout);
	err = posix_spawn(&pid, self, NULL, NULL, argv, environ);
	if (err != 0) {
		printf("spawn: error %d\n", err);
		return 1;
	}
	/* The exit reason can be read by the parent while the child is a zombie. */
	kq = kqueue();
	EV_SET(&ev, pid, EVFILT_PROC, EV_ADD | EV_ONESHOT, NOTE_EXIT, 0, NULL);
	if (kq >= 0 && kevent(kq, &ev, 1, &ev, 1, NULL) == 1) {
		memset(&beri, 0, sizeof(beri));
		got = proc_pidinfo(pid, PROC_PIDEXITREASONBASICINFO, 1, &beri, sizeof(beri));
	}
	if (waitpid(pid, &status, 0) != pid) {
		printf("spawn: waitpid errno %d\n", errno);
		return 1;
	}
	if (WIFSIGNALED(status))
		printf("child: signal %d\n", WTERMSIG(status));
	else
		printf("child: exit %d\n", WEXITSTATUS(status));
	if (got == (int)sizeof(beri)) {
		uint64_t code = beri.beri_code;
		printf("reason: namespace=%u code=0x%llx\n", beri.beri_namespace,
		    (unsigned long long)code);
		if (beri.beri_namespace == OS_REASON_GUARD)
			printf("guard: type=0x%llx flavor=0x%llx target=0x%llx\n",
			    (unsigned long long)(code >> 61),
			    (unsigned long long)((code >> 32) & 0x1fffffff),
			    (unsigned long long)(code & 0xffffffff));
	} else {
		printf("reason: none (errno %d)\n", got < 0 ? errno : 0);
	}
	return 0;
}

/* ---- (iii) round trips ------------------------------------------------ */

static int failures;

static void
result(const char *what, int ok, const char *detail)
{
	printf("%s: %s%s%s\n", what, ok ? "ok" : "FAILED", detail[0] ? " " : "", detail);
	if (!ok)
		failures++;
}

static void
rt_launch_msg(void)
{
	launch_data_t req, resp;
	char detail[64] = "";
	int ok = 0;

	req = launch_data_new_string(LAUNCH_KEY_GETJOBS);
	resp = launch_msg(req);
	launch_data_free(req);
	if (resp != NULL) {
		ok = launch_data_get_type(resp) == LAUNCH_DATA_DICTIONARY &&
		    launch_data_dict_get_count(resp) > 0;
		snprintf(detail, sizeof(detail), "(%zu jobs)",
		    launch_data_get_type(resp) == LAUNCH_DATA_DICTIONARY ?
		    launch_data_dict_get_count(resp) : 0);
		launch_data_free(resp);
	} else {
		snprintf(detail, sizeof(detail), "(errno %d)", errno);
	}
	result("launch_msg", ok, detail);
}

static void
rt_bootstrap(void)
{
	mach_port_t port = MACH_PORT_NULL;
	char detail[64];
	kern_return_t kr;

	kr = bootstrap_look_up(bootstrap_port, "com.apple.system.notification_center", &port);
	snprintf(detail, sizeof(detail), "(kr 0x%x)", kr);
	result("bootstrap_look_up", kr == KERN_SUCCESS && MACH_PORT_VALID(port), detail);
	if (MACH_PORT_VALID(port))
		mach_port_deallocate(mach_task_self(), port);
}

static void *
pipe_server(void *arg)
{
	mach_port_t port = (mach_port_t)(uintptr_t)arg, reply_port;
	xpc_object_t request = NULL, reply;
	uint64_t id;

	if (xpc_pipe_receive_request(port, &request, &reply_port, &id) != 0)
		return NULL;
	reply = xpc_dictionary_create(NULL, NULL, 0);
	xpc_dictionary_set_int64(reply, "answer", xpc_dictionary_get_int64(request, "question") + 1);
	xpc_pipe_send_reply(reply, reply_port, id);
	xpc_release(reply);
	xpc_release(request);
	return NULL;
}

static void
rt_xpc_pipe(void)
{
	mach_port_t port;
	xpc_object_t msg, reply = NULL;
	xpc_pipe_t pipe;
	pthread_t server;
	char detail[64];
	int err;

	mach_port_allocate(mach_task_self(), MACH_PORT_RIGHT_RECEIVE, &port);
	mach_port_insert_right(mach_task_self(), port, port, MACH_MSG_TYPE_MAKE_SEND);
	pthread_create(&server, NULL, pipe_server, (void *)(uintptr_t)port);
	pipe = xpc_pipe_create_from_port(port, 0);
	msg = xpc_dictionary_create(NULL, NULL, 0);
	xpc_dictionary_set_int64(msg, "question", 41);
	err = xpc_pipe_routine(pipe, msg, &reply);
	snprintf(detail, sizeof(detail), "(error %d, answer %lld)", err,
	    reply != NULL ? (long long)xpc_dictionary_get_int64(reply, "answer") : -1LL);
	result("xpc_pipe", err == 0 && reply != NULL &&
	    xpc_dictionary_get_int64(reply, "answer") == 42, detail);
	pthread_join(server, NULL);
	if (reply != NULL)
		xpc_release(reply);
	xpc_release(msg);
	xpc_release(pipe);
	mach_port_deallocate(mach_task_self(), port);
	mach_port_mod_refs(mach_task_self(), port, MACH_PORT_RIGHT_RECEIVE, -1);
}

static CFRunLoopRef port_loop;
static pthread_mutex_t port_lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t port_ready = PTHREAD_COND_INITIALIZER;

static CFDataRef
port_callout(CFMessagePortRef local, SInt32 msgid, CFDataRef data, void *info)
{
	UInt8 b = 0;

	(void)local;
	(void)info;
	if (data != NULL && CFDataGetLength(data) == 1)
		b = CFDataGetBytePtr(data)[0];
	b = (UInt8)(b + msgid);
	return CFDataCreate(NULL, &b, 1);
}

static void *
port_thread(void *arg)
{
	CFMessagePortRef local = arg;
	CFRunLoopSourceRef source;

	source = CFMessagePortCreateRunLoopSource(NULL, local, 0);
	CFRunLoopAddSource(CFRunLoopGetCurrent(), source, kCFRunLoopDefaultMode);
	pthread_mutex_lock(&port_lock);
	port_loop = CFRunLoopGetCurrent();
	pthread_cond_signal(&port_ready);
	pthread_mutex_unlock(&port_lock);
	CFRunLoopRun();
	CFRelease(source);
	return NULL;
}

static void
rt_cfmessageport(void)
{
	CFMessagePortRef local, remote;
	CFStringRef name;
	CFDataRef data, reply = NULL;
	pthread_t thread;
	char detail[64];
	UInt8 b = 40;
	SInt32 rc = -1;

	name = CFStringCreateWithFormat(NULL, NULL, CFSTR("org.minkar.mach-hardening.%d"), getpid());
	local = CFMessagePortCreateLocal(NULL, name, port_callout, NULL, NULL);
	if (local == NULL) {
		result("CFMessagePort", 0, "(no local port)");
		CFRelease(name);
		return;
	}
	pthread_create(&thread, NULL, port_thread, (void *)local);
	pthread_mutex_lock(&port_lock);
	while (port_loop == NULL)
		pthread_cond_wait(&port_ready, &port_lock);
	pthread_mutex_unlock(&port_lock);
	remote = CFMessagePortCreateRemote(NULL, name);
	if (remote != NULL) {
		data = CFDataCreate(NULL, &b, 1);
		rc = CFMessagePortSendRequest(remote, 2, data, 5.0, 5.0, kCFRunLoopDefaultMode, &reply);
		CFRelease(data);
	}
	snprintf(detail, sizeof(detail), "(remote %s, rc %d, answer %d)", remote ? "yes" : "no",
	    (int)rc, reply != NULL && CFDataGetLength(reply) == 1 ? CFDataGetBytePtr(reply)[0] : -1);
	result("CFMessagePort", rc == kCFMessagePortSuccess && reply != NULL &&
	    CFDataGetLength(reply) == 1 && CFDataGetBytePtr(reply)[0] == 42, detail);
	if (reply != NULL)
		CFRelease(reply);
	if (remote != NULL) {
		CFMessagePortInvalidate(remote);
		CFRelease(remote);
	}
	CFRunLoopStop(port_loop);
	CFRunLoopWakeUp(port_loop);
	pthread_join(thread, NULL);
	CFMessagePortInvalidate(local);
	CFRelease(local);
	CFRelease(name);
}

static void
rt_iokit(void)
{
	io_iterator_t it = IO_OBJECT_NULL;
	io_object_t o;
	char detail[64];
	kern_return_t kr;
	int n = 0;

	kr = IOServiceGetMatchingServices(kIOMasterPortDefault, IOServiceMatching("IOResources"), &it);
	if (kr == KERN_SUCCESS) {
		while ((o = IOIteratorNext(it)) != IO_OBJECT_NULL) {
			n++;
			IOObjectRelease(o);
		}
		IOObjectRelease(it);
	}
	snprintf(detail, sizeof(detail), "(kr 0x%x, %d found)", kr, n);
	result("IOServiceGetMatchingServices", kr == KERN_SUCCESS && n > 0, detail);
}

static void
rt_scdynamicstore(void)
{
	SCDynamicStoreRef store;
	CFStringRef key = CFSTR("State:/Minkar/mach-hardening");
	CFDictionaryRef value, got = NULL;
	CFArrayRef keys = NULL;
	CFNumberRef pid;
	int p = getpid(), set = 0, same = 0;
	char detail[96];

	store = SCDynamicStoreCreate(NULL, CFSTR("mach-hardening"), NULL, NULL);
	if (store == NULL) {
		snprintf(detail, sizeof(detail), "(no store: %s)", SCErrorString(SCError()));
		result("SCDynamicStore", 0, detail);
		return;
	}
	keys = SCDynamicStoreCopyKeyList(store, CFSTR(".*"));
	pid = CFNumberCreate(NULL, kCFNumberIntType, &p);
	value = CFDictionaryCreate(NULL, (const void **)&(CFStringRef){ CFSTR("pid") },
	    (const void **)&pid, 1, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
	set = SCDynamicStoreSetValue(store, key, value);
	if (set) {
		got = SCDynamicStoreCopyValue(store, key);
		same = got != NULL && CFEqual(got, value);
		SCDynamicStoreRemoveValue(store, key);
	}
	snprintf(detail, sizeof(detail), "(%ld keys, set %d, read back %d)",
	    keys != NULL ? (long)CFArrayGetCount(keys) : -1L, set, same);
	result("SCDynamicStore", keys != NULL && CFArrayGetCount(keys) > 0 && set && same, detail);
	if (got != NULL)
		CFRelease(got);
	if (keys != NULL)
		CFRelease(keys);
	CFRelease(value);
	CFRelease(pid);
	CFRelease(store);
}

static int
launch_msg_roundtrip(void)
{
	rt_launch_msg();
	return failures != 0;
}

static int
roundtrip(void)
{
	rt_bootstrap();
	rt_xpc_pipe();
	rt_cfmessageport();
	rt_iokit();
	rt_scdynamicstore();
	printf("roundtrip: %d failed\n", failures);
	return failures != 0;
}

/* A known exit reason, to check that spawn reads them. */
static int
abort_reason(void)
{
	abort_with_reason(OS_REASON_TEST, 0x4d4b, "mach-hardening: test reason", 0);
	return 1;
}

int
main(int argc, char *argv[])
{
	setvbuf(stdout, NULL, _IOLBF, 0);
	if (argc == 2 && strcmp(argv[1], "status") == 0)
		return status();
	if (argc == 2 && strcmp(argv[1], "kobject-reply") == 0)
		return kobject_reply();
	if (argc == 2 && strcmp(argv[1], "invalid-name") == 0)
		return invalid_name();
	if (argc == 2 && strcmp(argv[1], "abort-reason") == 0)
		return abort_reason();
	if (argc == 2 && strcmp(argv[1], "roundtrip") == 0)
		return roundtrip();
	if (argc == 2 && strcmp(argv[1], "launch-msg") == 0)
		return launch_msg_roundtrip();
	if (argc == 3 && strcmp(argv[1], "spawn") == 0)
		return spawn(argv[0], argv[2]);
	fprintf(stderr, "usage: mach-hardening status | kobject-reply | invalid-name | "
	    "abort-reason | roundtrip | launch-msg | spawn CASE\n");
	return 2;
}
