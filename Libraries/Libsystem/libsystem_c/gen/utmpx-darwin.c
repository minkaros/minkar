/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The Darwin side of utmpx(3), written for Minkar from its callers
 * (NetBSD/utmpx.c, util/logout.c and logwtmp.c, last, ac, finger and
 * sshd), the published utmpx(3), utmpx(5) and getlastlogx(3), and
 * syslogd, which keeps the system log and writes each boot's record in
 * the same form:
 *
 * - utmpx_t handles (_openutx, _closeutx);
 * - the 32-bit record of the utmpx file, and conversions to and from it;
 * - UTMPX_AUTOFILL_MASK: filling in what a record's type needs;
 * - the login history, the wtmpx and lastlogx of other systems: each
 *   record pututxline() writes to the system file is also sent to the
 *   system log, with facility com.apple.system.utmpx and one key per
 *   field, and each login again with facility com.apple.system.lastlog;
 *   getutxent_wtmp() reads the first back (or a file of records, after
 *   wtmpxname()), getlastlogx() the user's newest of the second. syslogd
 *   lets only the admin group read them, its default.
 *
 * What an application sees of all this (which records reach the log and
 * with which keys and values, which messages are read back and how, what
 * UTMPX_AUTOFILL_MASK fills in, and the answers for bad handles) was
 * measured on the clean-room reference build (clean-room group
 * libsystem_info, 11 Dec 2026), from outside: a program's calls to the
 * asl(3) API, the log's contents (syslog -F raw) and the calls' results.
 * The measurement is cited where each is done.
 */

#include <sys/types.h>
#include <sys/param.h>
#include <sys/stat.h>
#include <sys/time.h>

#include <asl.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdint.h>
#include <pthread.h>
#include <pwd.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <utmpx.h>

#include "utmpx-darwin.h"

#define FACILITY_UTMPX	"com.apple.system.utmpx"
#define FACILITY_LASTLOG	"com.apple.system.lastlog"

/*
 * Measured: the time limit every query of the login history gives
 * asl_match(), in microseconds (asl.h), so 4 seconds.
 */
#define HISTORY_SEARCH_LIMIT_USEC	4000000

const char __utx_magic__[UTMPX_MAGIC] = __UTX_MAGIC__;

/* utmpx_t handles */

utmpx_t
_openutx(const char *fname)
{
	struct _utmpx *U;

	if ((U = calloc(1, sizeof(*U))) == NULL)
		return (NULL);
	memcpy(U->magic, __utx_magic__, UTMPX_MAGIC);
	pthread_mutex_init(&U->utmpx_mutex, NULL);
	U->utfile = (char *)_PATH_UTMPX;
	U->utfile_system = 1;
	if (fname != NULL && __utmpxname(U, fname) != 1) {
		pthread_mutex_destroy(&U->utmpx_mutex);
		free(U);
		errno = EINVAL;
		return (NULL);
	}
	return (U);
}

int
_closeutx(utmpx_t U)
{
	/*
	 * Measured: NULL, or memory that is not a handle, gives -1 with errno
	 * EINVAL (the other calls stop the process, TEST_UTMPX_T).
	 */
	if (U == NULL || memcmp(U->magic, __utx_magic__, UTMPX_MAGIC) != 0) {
		errno = EINVAL;
		return (-1);
	}
	UTMPX_LOCK(U);
	__endutxent(U);
	if (!U->utfile_system)
		free(U->utfile);
	U->utfile = NULL;
	UTMPX_UNLOCK(U);
	pthread_mutex_destroy(&U->utmpx_mutex);
	memset(U->magic, 0, UTMPX_MAGIC);
	free(U);
	return (0);
}

/* The file's 32-bit record */

void
_utmpx32_64(const struct utmpx32 *u32, struct utmpx *u)
{
	memset(u, 0, sizeof(*u));
	memcpy(u->ut_user, u32->ut_user, sizeof(u->ut_user));
	memcpy(u->ut_id, u32->ut_id, sizeof(u->ut_id));
	memcpy(u->ut_line, u32->ut_line, sizeof(u->ut_line));
	u->ut_pid = u32->ut_pid;
	u->ut_type = u32->ut_type;
	u->ut_tv.tv_sec = u32->ut_tv.tv_sec;
	u->ut_tv.tv_usec = u32->ut_tv.tv_usec;
	memcpy(u->ut_host, u32->ut_host, sizeof(u->ut_host));
}

void
_utmpx64_32(const struct utmpx *u, struct utmpx32 *u32)
{
	memset(u32, 0, sizeof(*u32));
	memcpy(u32->ut_user, u->ut_user, sizeof(u32->ut_user));
	memcpy(u32->ut_id, u->ut_id, sizeof(u32->ut_id));
	memcpy(u32->ut_line, u->ut_line, sizeof(u32->ut_line));
	u32->ut_pid = u->ut_pid;
	u32->ut_type = u->ut_type;
	u32->ut_tv.tv_sec = (int32_t)u->ut_tv.tv_sec;
	u32->ut_tv.tv_usec = u->ut_tv.tv_usec;
	memcpy(u32->ut_host, u->ut_host, sizeof(u32->ut_host));
}

/* UTMPX_AUTOFILL_MASK */

static int
is_empty(const char *s, size_t n)
{
	size_t i;

	for (i = 0; i < n; i++)
		if (s[i] != '\0')
			return (0);
	return (1);
}

/* The terminal on standard input, output or error, without "/dev/". */
static int
fill_line(struct utmpx *u)
{
	char path[MAXPATHLEN];
	const char *name;
	int fd;

	for (fd = 0; fd <= 2; fd++) {
		if (ttyname_r(fd, path, sizeof(path)) != 0)
			continue;
		name = path;
		if (strncmp(name, "/dev/", 5) == 0)
			name += 5;
		strncpy(u->ut_line, name, sizeof(u->ut_line));
		return (0);
	}
	errno = ENOTTY;
	return (-1);
}

/* The last four characters of ut_line, as utmpx(3) has it. */
static void
fill_id(struct utmpx *u)
{
	size_t len = strnlen(u->ut_line, sizeof(u->ut_line));
	size_t n = len < sizeof(u->ut_id) ? len : sizeof(u->ut_id);

	memset(u->ut_id, 0, sizeof(u->ut_id));
	memcpy(u->ut_id, u->ut_line + len - n, n);
}

static int
fill_user(struct utmpx *u)
{
	struct passwd pw, *res = NULL;
	long size = sysconf(_SC_GETPW_R_SIZE_MAX);
	char *buf;
	int error;

	if (size <= 0)
		size = 4096;
	if ((buf = malloc((size_t)size)) == NULL)
		return (-1);
	error = getpwuid_r(getuid(), &pw, buf, (size_t)size, &res);
	if (error == 0 && res != NULL)
		strncpy(u->ut_user, res->pw_name, sizeof(u->ut_user));
	free(buf);
	if (res == NULL) {
		errno = error != 0 ? error : ENOENT;
		return (-1);
	}
	return (0);
}

/*
 * What UTMPX_AUTOFILL_MASK fills in, as measured (endutxent(3) and
 * utmpx.h only say that it fills in what is missing):
 * - EMPTY: nothing.
 * - Every other type, known or not: ut_tv, when both its members are 0.
 * - INIT_PROCESS, LOGIN_PROCESS, USER_PROCESS, DEAD_PROCESS: ut_pid when
 *   it is 0, with the caller's.
 * - LOGIN_PROCESS, USER_PROCESS: an empty ut_user, with the name of the
 *   caller's real user ID (not getlogin()'s).
 * - USER_PROCESS, for pututxline(): an empty ut_line with the terminal's
 *   name (ENOTTY when there is no terminal, even when ut_id is set), then
 *   an empty ut_id with the last four characters of ut_line.
 * - DEAD_PROCESS, and USER_PROCESS for getutxid() (onlyid): only when
 *   ut_id is empty, an empty ut_line as above (ENOTTY without a terminal)
 *   and then ut_id from it; with ut_id set nothing is filled in and no
 *   terminal is needed, so getutxid() looks the record up by that ut_id.
 * - INIT_PROCESS and LOGIN_PROCESS never fill in ut_line or ut_id.
 * getutxid() with the mask was measured on the clean-room reference build
 * (clean-room group libsystem_info-2, 11 Dec 2026): for each type it
 * takes, with and without a terminal, with ut_id set and empty and ut_line
 * set and empty, on a file of known records; it never changes the
 * caller's record.
 */
const struct utmpx *
_utmpx_working_copy(const struct utmpx *utx, struct utmpx *temp, int onlyid)
{
	short type;

	if (utx == NULL) {
		errno = EINVAL;
		return (NULL);
	}
	memcpy(temp, utx, sizeof(*temp));
	type = utx->ut_type &
	    ~(UTMPX_AUTOFILL_MASK | UTMPX_DEAD_IF_CORRESPONDING_MASK);
	temp->ut_type = type;
	if ((utx->ut_type & UTMPX_AUTOFILL_MASK) == 0 || type == EMPTY)
		return (temp);

	/* ut_id is what getutxid() and pututxline() match records by. */
	if (type == USER_PROCESS && !onlyid) {
		if (is_empty(temp->ut_line, sizeof(temp->ut_line)) &&
		    fill_line(temp) != 0)
			return (NULL);
		if (is_empty(temp->ut_id, sizeof(temp->ut_id)))
			fill_id(temp);
	} else if ((type == USER_PROCESS || type == DEAD_PROCESS) &&
	    is_empty(temp->ut_id, sizeof(temp->ut_id))) {
		if (is_empty(temp->ut_line, sizeof(temp->ut_line)) &&
		    fill_line(temp) != 0)
			return (NULL);
		fill_id(temp);
	}
	if (onlyid)
		return (temp);

	switch (type) {
	case INIT_PROCESS:
	case LOGIN_PROCESS:
	case USER_PROCESS:
	case DEAD_PROCESS:
		if (temp->ut_pid == 0)
			temp->ut_pid = getpid();
		break;
	}
	if ((type == USER_PROCESS || type == LOGIN_PROCESS) &&
	    is_empty(temp->ut_user, sizeof(temp->ut_user)) &&
	    fill_user(temp) != 0)
		return (NULL);
	if (temp->ut_tv.tv_sec == 0 && temp->ut_tv.tv_usec == 0)
		(void)gettimeofday(&temp->ut_tv, NULL);
	return (temp);
}

/* The login history in the system log */

static const char *const type_names[] = {
	"EMPTY", "RUN_LVL", "BOOT_TIME", "OLD_TIME", "NEW_TIME",
	"INIT_PROCESS", "LOGIN_PROCESS", "USER_PROCESS", "DEAD_PROCESS",
	"ACCOUNTING", "SIGNATURE", "SHUTDOWN_TIME"
};

/* A field that need not end in a NUL, as a string. */
static void
field(char *out, size_t outsize, const char *in, size_t insize)
{
	size_t n = strnlen(in, insize);

	if (n >= outsize)
		n = outsize - 1;
	memcpy(out, in, n);
	out[n] = '\0';
}

/*
 * One message per record, as measured on the reference build:
 * - a client of its own, asl_open(NULL, NULL, ASL_OPT_NO_REMOTE), opened
 *   for every record, EMPTY included (ASL_OPT_NO_REMOTE: asl(3), and
 *   Libraries/Libsystem/libsystem_asl/asl.c, APSL 2.0, which then does
 *   not register for remote control);
 * - every type but EMPTY is logged, unknown types too;
 * - facility com.apple.system.lastlog for USER_PROCESS, and only that;
 *   com.apple.system.utmpx for every other type;
 * - the keys in this order: Facility, Level "5" (ASL_LEVEL_NOTICE as a
 *   number), ut_user (when not empty), ut_id, ut_line (when not empty),
 *   ut_pid (when above 0: -7 and -1 are left out), ut_type, ut_tv.tv_sec, ut_tv.tv_usec, ut_host
 *   (when not empty), Message; no Time or TimeNanoSec, so the log stamps
 *   the message with the time it is sent;
 * - ut_id as its four characters when all four are printable ASCII, and
 *   otherwise as "0x%02x 0x%02x 0x%02x 0x%02x" of the signed characters
 *   (0x80 gives 0xffffff80);
 * - the Message: see message() below.
 */
static int
id_printable(const char *id)
{
	int i;

	for (i = 0; i < _UTX_IDSIZE; i++)
		if ((unsigned char)id[i] < 0x20 || (unsigned char)id[i] > 0x7e)
			return (0);
	return (1);
}

static void
message(char *out, size_t size, const struct utmpx *u, const char *line)
{
	switch (u->ut_type) {
	case RUN_LVL:
	case ACCOUNTING:
	case SIGNATURE:
		snprintf(out, size, "%s", type_names[u->ut_type]);
		break;
	case BOOT_TIME:
	case OLD_TIME:
	case NEW_TIME:
	case SHUTDOWN_TIME:
		snprintf(out, size, "%s: %ld %d", type_names[u->ut_type],
		    (long)u->ut_tv.tv_sec, (int)u->ut_tv.tv_usec);
		break;
	case INIT_PROCESS:
	case LOGIN_PROCESS:
		snprintf(out, size, "%s: %d", type_names[u->ut_type],
		    (int)u->ut_pid);
		break;
	case USER_PROCESS:
	case DEAD_PROCESS:
		snprintf(out, size, "%s: %d %s", type_names[u->ut_type],
		    (int)u->ut_pid, line);
		break;
	default:
		snprintf(out, size, "ut_type=%d", (int)u->ut_type);
		break;
	}
}

void
_utmpx_asl(const struct utmpx *u)
{
	char user[_UTX_USERSIZE + 1], line[_UTX_LINESIZE + 1];
	char host[_UTX_HOSTSIZE + 1], msg[_UTX_LINESIZE + 64], buf[64];
	const char *id = u->ut_id;
	asl_object_t client, m;

	client = asl_open(NULL, NULL, ASL_OPT_NO_REMOTE);
	if (u->ut_type == EMPTY || (m = asl_new(ASL_TYPE_MSG)) == NULL) {
		if (client != NULL)
			asl_release(client);
		return;
	}

	field(user, sizeof(user), u->ut_user, sizeof(u->ut_user));
	field(line, sizeof(line), u->ut_line, sizeof(u->ut_line));
	field(host, sizeof(host), u->ut_host, sizeof(u->ut_host));

	asl_set(m, ASL_KEY_FACILITY, u->ut_type == USER_PROCESS ?
	    FACILITY_LASTLOG : FACILITY_UTMPX);
	snprintf(buf, sizeof(buf), "%d", ASL_LEVEL_NOTICE);
	asl_set(m, ASL_KEY_LEVEL, buf);
	if (user[0] != '\0')
		asl_set(m, "ut_user", user);
	if (id_printable(id)) {
		memcpy(buf, id, _UTX_IDSIZE);
		buf[_UTX_IDSIZE] = '\0';
	} else
		snprintf(buf, sizeof(buf), "0x%02x 0x%02x 0x%02x 0x%02x",
		    id[0], id[1], id[2], id[3]);
	asl_set(m, "ut_id", buf);
	if (line[0] != '\0')
		asl_set(m, "ut_line", line);
	if (u->ut_pid > 0) {
		snprintf(buf, sizeof(buf), "%d", (int)u->ut_pid);
		asl_set(m, "ut_pid", buf);
	}
	snprintf(buf, sizeof(buf), "%d", (int)u->ut_type);
	asl_set(m, "ut_type", buf);
	snprintf(buf, sizeof(buf), "%ld", (long)u->ut_tv.tv_sec);
	asl_set(m, "ut_tv.tv_sec", buf);
	snprintf(buf, sizeof(buf), "%d", (int)u->ut_tv.tv_usec);
	asl_set(m, "ut_tv.tv_usec", buf);
	if (host[0] != '\0')
		asl_set(m, "ut_host", host);
	message(msg, sizeof(msg), u, line);
	asl_set(m, ASL_KEY_MSG, msg);

	asl_send(client, m);
	asl_release(m);
	if (client != NULL)
		asl_release(client);
}

/*
 * A message of the history as a record, as measured: every message
 * matched is one (a missing key leaves its field empty or 0), numbers are
 * read as strtol(3) reads them, and ut_id is the first four characters of
 * the key's value, copied as they are.
 */
static void
from_message(asl_object_t m, struct utmpx *u)
{
	const char *v;

	memset(u, 0, sizeof(*u));
	if ((v = asl_get(m, "ut_type")) != NULL)
		u->ut_type = (short)strtol(v, NULL, 10);
	if ((v = asl_get(m, "ut_pid")) != NULL)
		u->ut_pid = (pid_t)strtol(v, NULL, 10);
	if ((v = asl_get(m, "ut_tv.tv_sec")) != NULL)
		u->ut_tv.tv_sec = (time_t)strtol(v, NULL, 10);
	if ((v = asl_get(m, "ut_tv.tv_usec")) != NULL)
		u->ut_tv.tv_usec = (suseconds_t)strtol(v, NULL, 10);
	if ((v = asl_get(m, "ut_id")) != NULL)
		strncpy(u->ut_id, v, sizeof(u->ut_id));
	if ((v = asl_get(m, "ut_user")) != NULL)
		strncpy(u->ut_user, v, sizeof(u->ut_user));
	if ((v = asl_get(m, "ut_line")) != NULL)
		strncpy(u->ut_line, v, sizeof(u->ut_line));
	if ((v = asl_get(m, "ut_host")) != NULL)
		strncpy(u->ut_host, v, sizeof(u->ut_host));
}

/*
 * The history's messages, as measured: getutxent_wtmp() asks for both
 * facilities (one query each, in one list), every message, oldest first
 * (start 0) or newest first (start SIZE_MAX); getlastlogxbyname() asks
 * for the newest lastlog message whose ut_user is the name (count 1).
 */
static asl_object_t
history(const char *const *facilities, const char *user, int forward,
    size_t count)
{
	asl_object_t q, list, res;
	size_t last = 0;

	if ((list = asl_new(ASL_TYPE_LIST)) == NULL)
		return (NULL);
	for (; *facilities != NULL; facilities++) {
		if ((q = asl_new(ASL_TYPE_QUERY)) == NULL) {
			asl_release(list);
			return (NULL);
		}
		asl_set_query(q, ASL_KEY_FACILITY, *facilities,
		    ASL_QUERY_OP_EQUAL);
		if (user != NULL)
			asl_set_query(q, "ut_user", user, ASL_QUERY_OP_EQUAL);
		asl_append(list, q);
		asl_release(q);
	}
	res = asl_match(NULL, list, &last, forward ? 0 : SIZE_MAX, count,
	    HISTORY_SEARCH_LIMIT_USEC, forward ? ASL_MATCH_DIRECTION_FORWARD :
	    ASL_MATCH_DIRECTION_REVERSE);
	asl_release(list);
	return (res);
}

/*
 * getutxent_wtmp() reads every record when it starts, oldest first, and
 * hands them out in the direction setutxent_wtmp() asked for: oldest
 * first for a nonzero argument, newest first otherwise. Before
 * setutxent_wtmp() (and after endutxent_wtmp()) there is nothing to read.
 */
static struct {
	pthread_mutex_t	lock;
	char		*file;		/* wtmpxname's, or NULL: the log */
	struct utmpx	*recs;
	size_t		count, next;
	int		open, loaded, forward;
	struct utmpx	ut;		/* what getutxent_wtmp returned */
} wtmp = { .lock = PTHREAD_MUTEX_INITIALIZER };

static void
wtmp_unload(void)
{
	free(wtmp.recs);
	wtmp.recs = NULL;
	wtmp.count = wtmp.next = 0;
	wtmp.loaded = 0;
}

static int
wtmp_add(const struct utmpx *u, size_t *cap)
{
	struct utmpx *r;

	if (wtmp.count == *cap) {
		size_t n = *cap ? *cap * 2 : 64;

		if ((r = reallocf(wtmp.recs, n * sizeof(*r))) == NULL) {
			wtmp.recs = NULL;
			wtmp.count = 0;
			return (-1);
		}
		wtmp.recs = r;
		*cap = n;
	}
	wtmp.recs[wtmp.count++] = *u;
	return (0);
}

/* The log's records, already in the order they are handed out. */
static void
wtmp_load_log(void)
{
	static const char *const facilities[] = {
		FACILITY_UTMPX, FACILITY_LASTLOG, NULL
	};
	asl_object_t res, m;
	struct utmpx u;
	size_t cap = 0;

	if ((res = history(facilities, NULL, wtmp.forward, 0)) == NULL)
		return;
	while ((m = asl_next(res)) != NULL) {
		from_message(m, &u);
		if (wtmp_add(&u, &cap) != 0)
			break;
	}
	asl_release(res);
}

static void
wtmp_load_file(const char *path)
{
	struct utmpx32 u32;
	struct utmpx u;
	size_t cap = 0, i;
	FILE *fp;

	if ((fp = fopen(path, "r")) == NULL)
		return;
	while (fread(&u32, sizeof(u32), 1, fp) == 1) {
		if (u32.ut_type == SIGNATURE)
			continue;
		_utmpx32_64(&u32, &u);
		if (wtmp_add(&u, &cap) != 0)
			break;
	}
	fclose(fp);
	/* Oldest first in the file; newest first when asked. */
	for (i = 0; !wtmp.forward && i < wtmp.count / 2; i++) {
		u = wtmp.recs[i];
		wtmp.recs[i] = wtmp.recs[wtmp.count - 1 - i];
		wtmp.recs[wtmp.count - 1 - i] = u;
	}
}

void
setutxent_wtmp(int forward)
{
	pthread_mutex_lock(&wtmp.lock);
	wtmp_unload();
	wtmp.open = 1;
	wtmp.forward = forward != 0;
	pthread_mutex_unlock(&wtmp.lock);
}

struct utmpx *
getutxent_wtmp(void)
{
	struct utmpx *u = NULL;

	pthread_mutex_lock(&wtmp.lock);
	if (wtmp.open && !wtmp.loaded) {
		if (wtmp.file != NULL)
			wtmp_load_file(wtmp.file);
		else
			wtmp_load_log();
		wtmp.loaded = 1;
		wtmp.next = 0;
	}
	if (wtmp.next < wtmp.count) {
		wtmp.ut = wtmp.recs[wtmp.next++];
		u = &wtmp.ut;
	}
	pthread_mutex_unlock(&wtmp.lock);
	return (u);
}

void
endutxent_wtmp(void)
{
	pthread_mutex_lock(&wtmp.lock);
	wtmp_unload();
	wtmp.open = 0;
	wtmp.forward = 0;
	pthread_mutex_unlock(&wtmp.lock);
}

/* Like utmpxname(): NULL goes back to the log; a name must end in 'x'. */
int
wtmpxname(const char *fname)
{
	char *copy = NULL;
	size_t len;

	if (fname != NULL) {
		len = strlen(fname);
		if (len == 0 || len >= MAXPATHLEN || fname[len - 1] != 'x')
			return (0);
		if ((copy = strdup(fname)) == NULL)
			return (0);
	}
	pthread_mutex_lock(&wtmp.lock);
	free(wtmp.file);
	wtmp.file = copy;
	wtmp_unload();
	pthread_mutex_unlock(&wtmp.lock);
	return (1);
}

/*
 * The last login, as measured: the newest com.apple.system.lastlog
 * message whose ut_user is the name, whatever its ut_type.
 */
struct lastlogx *
getlastlogxbyname(const char *name, struct lastlogx *ll)
{
	static const char *const facilities[] = { FACILITY_LASTLOG, NULL };
	asl_object_t res, m;
	struct utmpx u;
	int have = 0;

	if (name == NULL || *name == '\0')
		return (NULL);
	if ((res = history(facilities, name, 0, 1)) == NULL)
		return (NULL);
	if ((m = asl_next(res)) != NULL) {
		from_message(m, &u);
		have = 1;
	}
	asl_release(res);
	/*
	 * Minkar: when nothing is found, errno is not set to the reference
	 * build's 21; a deliberate difference, ratified by the maintainer
	 * (11 Dec 2026).
	 */
	if (!have)
		return (NULL);
	if (ll == NULL && (ll = malloc(sizeof(*ll))) == NULL)
		return (NULL);
	memset(ll, 0, sizeof(*ll));
	ll->ll_tv = u.ut_tv;
	memcpy(ll->ll_line, u.ut_line, sizeof(ll->ll_line));
	memcpy(ll->ll_host, u.ut_host, sizeof(ll->ll_host));
	return (ll);
}

struct lastlogx *
getlastlogx(uid_t uid, struct lastlogx *ll)
{
	struct passwd pw, *res = NULL;
	long size = sysconf(_SC_GETPW_R_SIZE_MAX);
	struct lastlogx *ret = NULL;
	char *buf;

	if (size <= 0)
		size = 4096;
	if ((buf = malloc((size_t)size)) == NULL)
		return (NULL);
	if (getpwuid_r(uid, &pw, buf, (size_t)size, &res) == 0 && res != NULL)
		ret = getlastlogxbyname(res->pw_name, ll);
	free(buf);
	return (ret);
}
