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
 */

#include <sys/types.h>
#include <sys/param.h>
#include <sys/stat.h>
#include <sys/time.h>

#include <asl.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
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
	TEST_UTMPX_T("_closeutx", U);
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

const struct utmpx *
_utmpx_working_copy(const struct utmpx *utx, struct utmpx *temp, int onlyid)
{
	short type;
	int process;

	if (utx == NULL) {
		errno = EINVAL;
		return (NULL);
	}
	memcpy(temp, utx, sizeof(*temp));
	type = utx->ut_type &
	    ~(UTMPX_AUTOFILL_MASK | UTMPX_DEAD_IF_CORRESPONDING_MASK);
	temp->ut_type = type;
	if ((utx->ut_type & UTMPX_AUTOFILL_MASK) == 0)
		return (temp);

	switch (type) {
	case INIT_PROCESS:
	case LOGIN_PROCESS:
	case USER_PROCESS:
	case DEAD_PROCESS:
		process = 1;
		break;
	default:
		process = 0;
		break;
	}

	/* ut_id is what getutxid() and pututxline() match records by. */
	if (process && is_empty(temp->ut_id, sizeof(temp->ut_id))) {
		if (is_empty(temp->ut_line, sizeof(temp->ut_line)) &&
		    fill_line(temp) != 0)
			return (NULL);
		fill_id(temp);
	}
	if (onlyid)
		return (temp);

	if (type == USER_PROCESS &&
	    is_empty(temp->ut_line, sizeof(temp->ut_line)) &&
	    fill_line(temp) != 0)
		return (NULL);
	if (process && temp->ut_pid == 0)
		temp->ut_pid = getpid();
	if ((type == USER_PROCESS || type == LOGIN_PROCESS) &&
	    is_empty(temp->ut_user, sizeof(temp->ut_user)) &&
	    fill_user(temp) != 0)
		return (NULL);
	if (type != EMPTY && type != RUN_LVL &&
	    temp->ut_tv.tv_sec == 0 && temp->ut_tv.tv_usec == 0)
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

void
_utmpx_asl(const struct utmpx *u)
{
	char user[_UTX_USERSIZE + 1], line[_UTX_LINESIZE + 1];
	char host[_UTX_HOSTSIZE + 1], msg[_UTX_USERSIZE + _UTX_LINESIZE +
	    _UTX_HOSTSIZE + 64], buf[64];
	const unsigned char *id = (const unsigned char *)u->ut_id;
	asl_object_t m;

	/*
	 * syslogd writes each boot's record itself; nothing else in a
	 * record without a type belongs in the history.
	 */
	if (u->ut_type == BOOT_TIME || u->ut_type == EMPTY ||
	    u->ut_type == SIGNATURE || u->ut_type < 0 ||
	    u->ut_type > SHUTDOWN_TIME)
		return;
	if ((m = asl_new(ASL_TYPE_MSG)) == NULL)
		return;

	field(user, sizeof(user), u->ut_user, sizeof(u->ut_user));
	field(line, sizeof(line), u->ut_line, sizeof(u->ut_line));
	field(host, sizeof(host), u->ut_host, sizeof(u->ut_host));

	asl_set(m, ASL_KEY_FACILITY, FACILITY_UTMPX);
	asl_set(m, ASL_KEY_LEVEL, ASL_STRING_NOTICE);
	snprintf(buf, sizeof(buf), "%ld", (long)u->ut_tv.tv_sec);
	asl_set(m, ASL_KEY_TIME, buf);
	asl_set(m, "ut_tv.tv_sec", buf);
	snprintf(buf, sizeof(buf), "%d", (int)u->ut_tv.tv_usec);
	asl_set(m, "ut_tv.tv_usec", buf);
	snprintf(buf, sizeof(buf), "%u", (unsigned)u->ut_tv.tv_usec * 1000);
	asl_set(m, ASL_KEY_TIME_NSEC, buf);
	snprintf(buf, sizeof(buf), "%d", (int)u->ut_type);
	asl_set(m, "ut_type", buf);
	snprintf(buf, sizeof(buf), "%d", (int)u->ut_pid);
	asl_set(m, "ut_pid", buf);
	snprintf(buf, sizeof(buf), "0x%02x 0x%02x 0x%02x 0x%02x",
	    id[0], id[1], id[2], id[3]);
	asl_set(m, "ut_id", buf);
	if (user[0] != '\0')
		asl_set(m, "ut_user", user);
	if (line[0] != '\0')
		asl_set(m, "ut_line", line);
	if (host[0] != '\0')
		asl_set(m, "ut_host", host);

	snprintf(msg, sizeof(msg), "%s:%s%s%s%s%s%s pid %d",
	    type_names[u->ut_type], user[0] ? " " : "", user,
	    line[0] ? " " : "", line, host[0] ? " from " : "", host,
	    (int)u->ut_pid);
	asl_set(m, ASL_KEY_MSG, msg);

	asl_send(NULL, m);
	/* A login is also the user's last login. */
	if (u->ut_type == USER_PROCESS) {
		asl_set(m, ASL_KEY_FACILITY, FACILITY_LASTLOG);
		asl_send(NULL, m);
	}
	asl_release(m);
}

/* A message of the history as a record; -1 when it is not one. */
static int
from_message(asl_object_t m, struct utmpx *u)
{
	const char *v;
	char *end;
	int i;

	if ((v = asl_get(m, "ut_type")) == NULL)
		return (-1);
	memset(u, 0, sizeof(*u));
	u->ut_type = (short)strtol(v, NULL, 10);
	if ((v = asl_get(m, "ut_pid")) != NULL)
		u->ut_pid = (pid_t)strtol(v, NULL, 10);
	if ((v = asl_get(m, "ut_tv.tv_sec")) != NULL)
		u->ut_tv.tv_sec = (time_t)strtoll(v, NULL, 10);
	if ((v = asl_get(m, "ut_tv.tv_usec")) != NULL)
		u->ut_tv.tv_usec = (suseconds_t)strtol(v, NULL, 10);
	if ((v = asl_get(m, "ut_id")) != NULL)
		for (i = 0; i < _UTX_IDSIZE && *v != '\0'; i++, v = end) {
			u->ut_id[i] = (char)strtoul(v, &end, 16);
			if (end == v)
				break;
		}
	if ((v = asl_get(m, "ut_user")) != NULL)
		strncpy(u->ut_user, v, sizeof(u->ut_user));
	if ((v = asl_get(m, "ut_line")) != NULL)
		strncpy(u->ut_line, v, sizeof(u->ut_line));
	if ((v = asl_get(m, "ut_host")) != NULL)
		strncpy(u->ut_host, v, sizeof(u->ut_host));
	return (0);
}

/* The messages of a facility, all or those with key == value. */
static asl_object_t
history(const char *facility, const char *key, const char *value)
{
	asl_object_t q, list, res;
	size_t last = 0;

	if ((q = asl_new(ASL_TYPE_QUERY)) == NULL)
		return (NULL);
	asl_set_query(q, ASL_KEY_FACILITY, facility, ASL_QUERY_OP_EQUAL);
	if (key != NULL)
		asl_set_query(q, key, value, ASL_QUERY_OP_EQUAL);
	if ((list = asl_new(ASL_TYPE_LIST)) == NULL) {
		asl_release(q);
		return (NULL);
	}
	asl_append(list, q);
	asl_release(q);
	res = asl_match(NULL, list, &last, 0, 0, 0,
	    ASL_MATCH_DIRECTION_FORWARD);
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

static void
wtmp_load_log(void)
{
	asl_object_t res, m;
	struct utmpx u;
	size_t cap = 0;

	if ((res = history(FACILITY_UTMPX, NULL, NULL)) == NULL)
		return;
	while ((m = asl_next(res)) != NULL)
		if (from_message(m, &u) == 0 && wtmp_add(&u, &cap) != 0)
			break;
	asl_release(res);
}

static void
wtmp_load_file(const char *path)
{
	struct utmpx32 u32;
	struct utmpx u;
	size_t cap = 0;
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
	size_t i;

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
		i = wtmp.forward ? wtmp.next : wtmp.count - 1 - wtmp.next;
		wtmp.next++;
		wtmp.ut = wtmp.recs[i];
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

/* The last login: the user's newest lastlog record. */

struct lastlogx *
getlastlogxbyname(const char *name, struct lastlogx *ll)
{
	asl_object_t res, m;
	struct utmpx u, found;
	int have = 0;

	if (name == NULL || *name == '\0')
		return (NULL);
	if ((res = history(FACILITY_LASTLOG, "ut_user", name)) == NULL)
		return (NULL);
	while ((m = asl_next(res)) != NULL)
		if (from_message(m, &u) == 0 && u.ut_type == USER_PROCESS &&
		    strncmp(u.ut_user, name, sizeof(u.ut_user)) == 0) {
			found = u;
			have = 1;
		}
	asl_release(res);
	if (!have)
		return (NULL);
	if (ll == NULL && (ll = malloc(sizeof(*ll))) == NULL)
		return (NULL);
	memset(ll, 0, sizeof(*ll));
	ll->ll_tv = found.ut_tv;
	memcpy(ll->ll_line, found.ut_line, sizeof(ll->ll_line));
	memcpy(ll->ll_host, found.ut_host, sizeof(ll->ll_host));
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
