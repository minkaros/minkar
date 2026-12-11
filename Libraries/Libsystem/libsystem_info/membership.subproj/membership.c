/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Membership without a directory service: UUIDs of users and groups, and
 * group membership, from the local user and group databases (getpwuid(3),
 * getgrgid(3), getgrouplist(3)). Written for Minkar from the published
 * mbr_uid_to_uuid(3) and mbr_check_membership(3) (this directory) and the
 * interface of the headers.
 *
 * Only those manual pages are a source for what the calls answer: the
 * original asks a closed service, so it cannot be measured (clean-room
 * group libsystem_info, 11 Dec 2026). What they do not document is marked
 * MINKAR-INTERFACE-UNSOURCED below: what the code did before is kept
 * because apps use this interface; its only recorded origin is the
 * incident of 1 Dec 2026, and it has no allowed source.
 *
 * A user's UUID is FFFFEEEE-DDDD-CCCC-BBBB-AAAA followed by its uid in
 * hexadecimal, a group's ABCDEFAB-CDEF-ABCD-EFAB-CDEF followed by its gid
 * (as the documentation's "everyone" group, ...0000000C, shows), whether
 * or not the account exists. What needs a directory service (SIDs,
 * service access groups, the membership cache) answers EIO.
 */

#include <sys/types.h>
#include <errno.h>
#include <grp.h>
#include <pwd.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <uuid/uuid.h>

#include "membership.h"
#include "membershipPriv.h"

static const uint8_t user_prefix[12] = {
	0xff, 0xff, 0xee, 0xee, 0xdd, 0xdd, 0xcc, 0xcc, 0xbb, 0xbb, 0xaa, 0xaa
};
static const uint8_t group_prefix[12] = {
	0xab, 0xcd, 0xef, 0xab, 0xcd, 0xef, 0xab, 0xcd, 0xef, 0xab, 0xcd, 0xef
};

static void
make_uuid(const uint8_t prefix[12], uint32_t id, uuid_t uu)
{
	memcpy(uu, prefix, 12);
	uu[12] = (uint8_t)(id >> 24);
	uu[13] = (uint8_t)(id >> 16);
	uu[14] = (uint8_t)(id >> 8);
	uu[15] = (uint8_t)id;
}

/* ID_TYPE_UID or ID_TYPE_GID for one of our UUIDs, -1 for another. */
static int
parse_uuid(const uuid_t uu, uint32_t *id)
{
	int type;

	if (memcmp(uu, user_prefix, 12) == 0)
		type = ID_TYPE_UID;
	else if (memcmp(uu, group_prefix, 12) == 0)
		type = ID_TYPE_GID;
	else
		return -1;
	*id = (uint32_t)uu[12] << 24 | (uint32_t)uu[13] << 16 |
	    (uint32_t)uu[14] << 8 | uu[15];
	return type;
}

/*
 * A name given with its length, which may or may not count a NUL. The name
 * ends at its first NUL or after size bytes, whichever comes first: only
 * those bytes are read, so a size larger than the name (a caller's
 * sentinel such as (size_t)-1) never reads past its NUL.
 */
static char *
copy_name(const void *identifier, size_t size)
{
	const char *s = identifier;
	char *name;

	if (s == NULL)
		return NULL;
	size = strnlen(s, size);
	if ((name = malloc(size + 1)) == NULL)
		return NULL;
	memcpy(name, s, size);
	name[size] = '\0';
	return name;
}

int
mbr_uid_to_uuid(uid_t id, uuid_t uu)
{
	if (uu == NULL)
		return EINVAL;
	make_uuid(user_prefix, (uint32_t)id, uu);
	return 0;
}

int
mbr_gid_to_uuid(gid_t id, uuid_t uu)
{
	if (uu == NULL)
		return EINVAL;
	make_uuid(group_prefix, (uint32_t)id, uu);
	return 0;
}

int
mbr_user_name_to_uuid(const char *name, uuid_t uu)
{
	struct passwd *pw;

	if (name == NULL || uu == NULL)
		return EINVAL;
	if ((pw = getpwnam(name)) == NULL)
		return EIO;
	return mbr_uid_to_uuid(pw->pw_uid, uu);
}

int
mbr_group_name_to_uuid(const char *name, uuid_t uu)
{
	struct group *gr;

	if (name == NULL || uu == NULL)
		return EINVAL;
	if ((gr = getgrnam(name)) == NULL)
		return EIO;
	return mbr_gid_to_uuid(gr->gr_gid, uu);
}

int
mbr_uuid_to_id(const uuid_t uu, id_t *id, int *id_type)
{
	uint32_t n;
	int type;

	if (uu == NULL || id == NULL || id_type == NULL)
		return EINVAL;
	if ((type = parse_uuid(uu, &n)) < 0)
		return EIO;
	*id = (id_t)n;
	*id_type = type;
	return 0;
}

int
mbr_identifier_to_uuid(int id_type, const void *identifier,
    size_t identifier_size, uuid_t uu)
{
	char *name;
	int r;

	if (identifier == NULL || uu == NULL)
		return EINVAL;
	switch (id_type) {
	case ID_TYPE_UID:
		if (identifier_size < sizeof(uid_t))
			return EINVAL;
		return mbr_uid_to_uuid(*(const uid_t *)identifier, uu);
	case ID_TYPE_GID:
		if (identifier_size < sizeof(gid_t))
			return EINVAL;
		return mbr_gid_to_uuid(*(const gid_t *)identifier, uu);
	case ID_TYPE_USERNAME:
	case ID_TYPE_GROUPNAME:
		if ((name = copy_name(identifier, identifier_size)) == NULL)
			return ENOMEM;
		r = id_type == ID_TYPE_USERNAME ?
		    mbr_user_name_to_uuid(name, uu) :
		    mbr_group_name_to_uuid(name, uu);
		free(name);
		return r;
	default:
		return EIO;
	}
}

/* A user given by one of the identifier kinds, as a uid. */
static int
user_id(int type, const void *identifier, size_t size, uid_t *uid)
{
	struct passwd *pw;
	uint32_t n;
	char *name;

	switch (type) {
	case ID_TYPE_UID:
		if (size < sizeof(uid_t))
			return EINVAL;
		*uid = *(const uid_t *)identifier;
		return 0;
	case ID_TYPE_USERNAME:
		if ((name = copy_name(identifier, size)) == NULL)
			return ENOMEM;
		pw = getpwnam(name);
		free(name);
		if (pw == NULL)
			return ENOENT;
		*uid = pw->pw_uid;
		return 0;
	case ID_TYPE_UUID:
		if (size < sizeof(uuid_t))
			return EINVAL;
		if (parse_uuid(identifier, &n) != ID_TYPE_UID)
			return ENOENT;
		*uid = (uid_t)n;
		return 0;
	default:
		return EIO;
	}
}

int
mbr_identifier_translate(int id_type, const void *identifier,
    size_t identifier_size, int target_type, void **result, int *rec_type)
{
	uint32_t n;
	int type, rt;
	void *out = NULL;

	/*
	 * MINKAR-INTERFACE-UNSOURCED: the result for a NULL identifier or an
	 * identifier_size of 0 (EINVAL here, and EINVAL from the size checks
	 * below) is not documented. Kept because apps use this interface; its
	 * only recorded origin is the incident of 1 Dec 2026, and it has no
	 * allowed source.
	 */
	if (identifier == NULL || result == NULL)
		return EINVAL;

	switch (id_type) {
	case ID_TYPE_UID:
		if (identifier_size < sizeof(uid_t))
			return EINVAL;
		type = ID_TYPE_UID;
		n = *(const uid_t *)identifier;
		break;
	case ID_TYPE_GID:
		if (identifier_size < sizeof(gid_t))
			return EINVAL;
		type = ID_TYPE_GID;
		n = *(const gid_t *)identifier;
		break;
	case ID_TYPE_UUID:
		if (identifier_size < sizeof(uuid_t))
			return EINVAL;
		if ((type = parse_uuid(identifier, &n)) < 0)
			return EIO;
		break;
	default:
		return EIO;
	}
	rt = type == ID_TYPE_UID ? MBR_REC_TYPE_USER : MBR_REC_TYPE_GROUP;

	/*
	 * MINKAR-INTERFACE-UNSOURCED: what a translation to the same kind
	 * (UID to UID, GID to GID) gives, and the targets ID_TYPE_UID_OR_GID
	 * and ID_TYPE_NAME (not supported here: EIO), are not documented.
	 * Kept because apps use this interface; its only recorded origin is
	 * the incident of 1 Dec 2026, and it has no allowed source.
	 */
	switch (target_type) {
	case ID_TYPE_UUID:
		if ((out = malloc(sizeof(uuid_t))) == NULL)
			return ENOMEM;
		make_uuid(type == ID_TYPE_UID ? user_prefix : group_prefix, n,
		    out);
		break;
	case ID_TYPE_UID:
	case ID_TYPE_GID:
		if ((target_type == ID_TYPE_UID) != (type == ID_TYPE_UID))
			return EIO;
		if ((out = malloc(sizeof(uint32_t))) == NULL)
			return ENOMEM;
		*(uint32_t *)out = n;
		break;
	case ID_TYPE_USERNAME: {
		struct passwd *pw;

		if (type != ID_TYPE_UID || (pw = getpwuid((uid_t)n)) == NULL)
			return EIO;
		if ((out = strdup(pw->pw_name)) == NULL)
			return ENOMEM;
		break;
	}
	case ID_TYPE_GROUPNAME: {
		struct group *gr;

		if (type != ID_TYPE_GID || (gr = getgrgid((gid_t)n)) == NULL)
			return EIO;
		if ((out = strdup(gr->gr_name)) == NULL)
			return ENOMEM;
		break;
	}
	default:
		return EIO;
	}

	*result = out;
	if (rec_type != NULL)
		*rec_type = rt;
	return 0;
}

/*
 * Is the user uid a member of the group gid: its primary group, a group
 * that lists it, or a group that has one of those as a nested group, at
 * any depth, as mbr_check_membership(3) documents ("direct or indirect via
 * a nested group")? getgrouplist(3) gives that list: the local database
 * follows nested groups there (Minkar's own decision, 10 Dec 2026, see
 * file_module.c), so a user's list of groups (id) and this answer agree.
 */
static int
is_member(uid_t uid, gid_t gid, int *ismember)
{
	struct passwd *pw;
	gid_t *groups;
	int i, n;
	long max;

	*ismember = 0;
	if ((pw = getpwuid(uid)) == NULL || getgrgid(gid) == NULL)
		return ENOENT;
	if (pw->pw_gid == gid) {
		*ismember = 1;
		return 0;
	}
	max = sysconf(_SC_NGROUPS_MAX);
	if (max < 16)
		max = 16;
	for (;;) {
		n = (int)max;
		if ((groups = malloc((size_t)n * sizeof(gid_t))) == NULL)
			return ENOMEM;
		if (getgrouplist(pw->pw_name, (int)pw->pw_gid, (int *)groups,
		    &n) != -1)
			break;
		free(groups);
		if (max >= 65536)
			return ENOMEM;
		max *= 4;
	}
	for (i = 0; i < n; i++)
		if (groups[i] == gid) {
			*ismember = 1;
			break;
		}
	free(groups);
	return 0;
}

int
mbr_check_membership(const uuid_t user, const uuid_t group, int *ismember)
{
	uint32_t uid, gid;

	if (user == NULL || group == NULL || ismember == NULL)
		return EINVAL;
	*ismember = 0;
	if (parse_uuid(user, &uid) != ID_TYPE_UID ||
	    parse_uuid(group, &gid) != ID_TYPE_GID)
		return ENOENT;
	return is_member((uid_t)uid, (gid_t)gid, ismember);
}

int
mbr_check_membership_refresh(const uuid_t user, uuid_t group, int *ismember)
{
	return mbr_check_membership(user, group, ismember);
}

int
mbr_check_membership_by_id(uuid_t user, gid_t group, int *ismember)
{
	uuid_t gu;

	mbr_gid_to_uuid(group, gu);
	return mbr_check_membership(user, gu, ismember);
}

int
mbr_check_membership_ext(int userid_type, const void *userid,
    size_t userid_size, int groupid_type, const void *groupid, int refresh,
    int *ismember)
{
	uid_t uid;
	uint32_t gid;
	int r;

	(void)refresh;
	if (userid == NULL || groupid == NULL || ismember == NULL)
		return EINVAL;
	*ismember = 0;
	if ((r = user_id(userid_type, userid, userid_size, &uid)) != 0)
		return r;
	/*
	 * MINKAR-INTERFACE-UNSOURCED: which group identifier kinds are taken
	 * (ID_TYPE_GROUPNAME is not, here) and the result for one that is not
	 * (EIO here) are not documented. Kept because apps use this interface;
	 * its only recorded origin is the incident of 1 Dec 2026, and it has
	 * no allowed source.
	 */
	switch (groupid_type) {
	case ID_TYPE_GID:
		gid = *(const gid_t *)groupid;
		break;
	case ID_TYPE_UUID:
		if (parse_uuid(groupid, &gid) != ID_TYPE_GID)
			return ENOENT;
		break;
	default:
		return EIO;
	}
	return is_member(uid, (gid_t)gid, ismember);
}

/* Service access groups and SIDs need a directory service. */

int
mbr_check_service_membership(const uuid_t user, const char *servicename,
    int *ismember)
{
	(void)user;
	(void)servicename;
	(void)ismember;
	return EIO;
}

int
mbr_sid_to_uuid(const nt_sid_t *sid, uuid_t uu)
{
	(void)sid;
	if (uu != NULL)
		uuid_clear(uu);
	return EIO;
}

int
mbr_uuid_to_sid(const uuid_t uu, nt_sid_t *sid)
{
	(void)uu;
	(void)sid;
	return EIO;
}

int
mbr_uuid_to_sid_type(const uuid_t uu, nt_sid_t *sid, int *id_type)
{
	(void)uu;
	(void)sid;
	(void)id_type;
	return EIO;
}

int
mbr_sid_to_string(const nt_sid_t *sid, char *string)
{
	(void)sid;
	if (string != NULL)
		string[0] = '\0';
	return EIO;
}

int
mbr_string_to_sid(const char *string, nt_sid_t *sid)
{
	(void)string;
	if (sid != NULL)
		memset(sid, 0, sizeof(*sid));
	return EIO;
}

int
mbr_reset_cache(void)
{
	return EIO;
}

int
mbr_set_identifier_ttl(int id_type, const void *identifier,
    size_t identifier_size, unsigned int seconds)
{
	(void)id_type;
	(void)identifier;
	(void)identifier_size;
	(void)seconds;
	return EIO;
}

/* The old string forms of a UUID. */

int
mbr_uuid_to_string(const uuid_t uu, char *string)
{
	uuid_unparse_upper(uu, string);
	return 0;
}

int
mbr_string_to_uuid(const char *string, uuid_t uu)
{
	return uuid_parse(string, uu);
}
