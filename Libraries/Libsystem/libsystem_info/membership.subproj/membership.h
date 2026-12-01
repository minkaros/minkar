/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Users' and groups' UUIDs and SIDs, and group membership: see
 * mbr_uid_to_uuid(3) and mbr_check_membership(3). Written for Minkar from
 * the interface of the system's published header.
 */

#ifndef _MEMBERSHIP_H_
#define _MEMBERSHIP_H_

#include <uuid/uuid.h>
#include <ntsid.h>

/* The kinds of identifier mbr_identifier_to_uuid() takes. */
#define ID_TYPE_UID		0
#define ID_TYPE_GID		1
#define ID_TYPE_SID		3
#define ID_TYPE_USERNAME	4
#define ID_TYPE_GROUPNAME	5
#define ID_TYPE_UUID		6
#define ID_TYPE_GROUP_NFS	7
#define ID_TYPE_USER_NFS	8
#define ID_TYPE_GSS_EXPORT_NAME	10
#define ID_TYPE_X509_DN		11
#define ID_TYPE_KERBEROS	12

__BEGIN_DECLS

int	mbr_uid_to_uuid(uid_t id, uuid_t uu);
int	mbr_gid_to_uuid(gid_t id, uuid_t uu);
int	mbr_sid_to_uuid(const nt_sid_t *sid, uuid_t uu);
int	mbr_identifier_to_uuid(int id_type, const void *identifier,
	    size_t identifier_size, uuid_t uu);
int	mbr_uuid_to_id(const uuid_t uu, id_t *id, int *id_type);
int	mbr_uuid_to_sid(const uuid_t uu, nt_sid_t *sid);
int	mbr_sid_to_string(const nt_sid_t *sid, char *string);
int	mbr_string_to_sid(const char *string, nt_sid_t *sid);
int	mbr_check_membership(const uuid_t user, const uuid_t group,
	    int *ismember);
int	mbr_check_service_membership(const uuid_t user,
	    const char *servicename, int *ismember);

__END_DECLS

#endif /* _MEMBERSHIP_H_ */
