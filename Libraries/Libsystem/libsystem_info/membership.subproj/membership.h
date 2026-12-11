/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Users' and groups' UUIDs and SIDs, and group membership: see
 * mbr_uid_to_uuid(3) and mbr_check_membership(3).
 *
 * The ID_TYPE_* values are interface: a published binary passes them as
 * numbers. Their sources (clean-room group libsystem_info, 11 Dec 2026):
 * Factor's io.files.acls.macos.ffi (BSD-2-Clause; factor/factor at
 * b06f8940900afa53f5673bca46525e765898bad7,
 * extra/io/files/acls/macos/ffi/ffi.factor, lines 161-168), with
 * ID_TYPE_UID and ID_TYPE_GID also in posixutils-rs (MIT; rustcoreutils/
 * posixutils-rs at ed241d2f4e63646a12e1903a644775780a135503,
 * plib/src/acl/darwin.rs, lines 74-75). Those with no allowed source are
 * marked.
 */

#ifndef _MEMBERSHIP_H_
#define _MEMBERSHIP_H_

#include <uuid/uuid.h>
#include <ntsid.h>

/* The kinds of identifier mbr_identifier_to_uuid() takes. */
#define ID_TYPE_UID		0	/* ffi.factor:161, darwin.rs:74 */
#define ID_TYPE_GID		1	/* ffi.factor:162, darwin.rs:75 */
#define ID_TYPE_SID		3	/* ffi.factor:163 */
#define ID_TYPE_USERNAME	4	/* ffi.factor:164 */
#define ID_TYPE_GROUPNAME	5	/* ffi.factor:165 */
/*
 * MINKAR-INTERFACE-UNSOURCED: ID_TYPE_UUID, ID_TYPE_GROUP_NFS and
 * ID_TYPE_USER_NFS. No allowed input gives them, and membership is not
 * measured, since the reference build's answers are not the original's.
 * The values written there (6, 7, 8) are kept because apps use this
 * interface; their only recorded origin is the incident of 1 Dec 2026,
 * and they have no allowed source.
 */
#define ID_TYPE_UUID		6
#define ID_TYPE_GROUP_NFS	7
#define ID_TYPE_USER_NFS	8
#define ID_TYPE_GSS_EXPORT_NAME	10	/* ffi.factor:166 */
#define ID_TYPE_X509_DN		11	/* ffi.factor:167 */
#define ID_TYPE_KERBEROS	12	/* ffi.factor:168 */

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
