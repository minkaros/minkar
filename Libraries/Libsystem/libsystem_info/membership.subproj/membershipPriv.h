/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The private side of membership: names, string forms, identifier
 * translation and the membership cache. Written for Minkar from the
 * interface of the system's header and its users.
 */

#ifndef _MEMBERSHIPPRIV_H_
#define _MEMBERSHIPPRIV_H_

#include <uuid/uuid.h>
#include <ntsid.h>
#include <os/availability.h>

#define MBR_UU_STRING_SIZE	37
#define MBR_MAX_SID_STRING_SIZE	200

#define SID_TYPE_USER		0
#define SID_TYPE_GROUP		1

#define MBR_REC_TYPE_USER	1
#define MBR_REC_TYPE_GROUP	2

/* Further kinds of identifier, beside membership.h's. */
#define ID_TYPE_UID_OR_GID	30
#define ID_TYPE_NAME		31
#define ID_TYPE_WINDOWS_FQN	32

__BEGIN_DECLS

int	mbr_reset_cache(void);
int	mbr_user_name_to_uuid(const char *name, uuid_t uu);
int	mbr_group_name_to_uuid(const char *name, uuid_t uu);
int	mbr_check_membership_by_id(uuid_t user, gid_t group, int *ismember);
int	mbr_check_membership_refresh(const uuid_t user, uuid_t group,
	    int *ismember);

/* Use uuid_unparse_upper(3) and uuid_parse(3). */
int	mbr_uuid_to_string(const uuid_t uu, char *string)
	    API_DEPRECATED("No longer supported", macos(10.4, 10.8));
int	mbr_string_to_uuid(const char *string, uuid_t uu)
	    API_DEPRECATED("No longer supported", macos(10.4, 10.8));

int	mbr_uuid_to_sid_type(const uuid_t uu, nt_sid_t *sid, int *id_type);
int	mbr_set_identifier_ttl(int id_type, const void *identifier,
	    size_t identifier_size, unsigned int seconds);
int	mbr_identifier_translate(int id_type, const void *identifier,
	    size_t identifier_size, int target_type, void **result,
	    int *rec_type);
int	mbr_check_membership_ext(int userid_type, const void *userid,
	    size_t userid_size, int groupid_type, const void *groupid,
	    int refresh, int *ismember);

__END_DECLS

#endif /* _MEMBERSHIPPRIV_H_ */
