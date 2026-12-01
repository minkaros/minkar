/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The private layout behind acl_t and acl_entry_t, and the checks the
 * posix1e functions make on their arguments. Written for Minkar from the
 * functions that use it.
 */

#ifndef _POSIX1E_ACLVAR_H_
#define _POSIX1E_ACLVAR_H_

#include <sys/types.h>
#include <sys/acl.h>
#include <sys/kauth.h>
#include <sys/fcntl.h>
#include <errno.h>
#include <stddef.h>

/*
 * The magic number is the first member of both structures:
 * acl_get_flagset_np() and acl_set_flagset_np() take either and tell
 * them apart by it.
 */
#define _ACL_ACL_MAGIC		0x4d4b4143u	/* "MKAC" */
#define _ACL_ENTRY_MAGIC	0x4d4b4145u	/* "MKAE" */

struct _acl_entry {
	u_int32_t	ae_magic;
	acl_tag_t	ae_tag;
	guid_t		ae_applicable;
	u_int32_t	ae_flags;
	u_int32_t	ae_perms;
};

struct _acl {
	u_int32_t		a_magic;
	int			a_entries;
	int			a_last_get;	/* index acl_get_entry gave last */
	u_int32_t		a_flags;
	struct _acl_entry	a_ace[ACL_MAX_ENTRIES];
};

/* acl_permset_t and acl_flagset_t point at an entry's or an ACL's word. */
struct _acl_permset {
	u_int32_t	ap_perms;
};

struct _acl_flagset {
	u_int32_t	af_flags;
};

/* Every right an entry may hold. */
#define _ACL_PERMS_MASK	(ACL_READ_DATA | ACL_WRITE_DATA | ACL_EXECUTE |	\
	ACL_DELETE | ACL_APPEND_DATA | ACL_DELETE_CHILD |		\
	ACL_READ_ATTRIBUTES | ACL_WRITE_ATTRIBUTES |			\
	ACL_READ_EXTATTRIBUTES | ACL_WRITE_EXTATTRIBUTES |		\
	ACL_READ_SECURITY | ACL_WRITE_SECURITY | ACL_CHANGE_OWNER |	\
	ACL_SYNCHRONIZE)

#define _ACL_VALID_ACL(a)						\
	((a) != NULL && (void *)(a) != _FILESEC_REMOVE_ACL &&		\
	    ((struct _acl *)(a))->a_magic == _ACL_ACL_MAGIC)
#define _ACL_VALID_ENTRY(e)						\
	((e) != NULL && ((struct _acl_entry *)(e))->ae_magic == _ACL_ENTRY_MAGIC)

/* These return -1 with errno EINVAL from the calling function. */
#define _ACL_VALIDATE_ACL(a)						\
	do {								\
		if (!_ACL_VALID_ACL(a)) {				\
			errno = EINVAL;					\
			return (-1);					\
		}							\
	} while (0)
#define _ACL_VALIDATE_ENTRY(e)						\
	do {								\
		if (!_ACL_VALID_ENTRY(e)) {				\
			errno = EINVAL;					\
			return (-1);					\
		}							\
	} while (0)
#define _ACL_VALIDATE_ENTRY_CONTAINED(a, e)				\
	do {								\
		if ((e) < &(a)->a_ace[0] ||				\
		    (e) >= &(a)->a_ace[(a)->a_entries]) {		\
			errno = EINVAL;					\
			return (-1);					\
		}							\
	} while (0)
#define _ACL_VALIDATE_PERM(p)						\
	do {								\
		if (((u_int64_t)(p) & ~(u_int64_t)_ACL_PERMS_MASK) != 0) { \
			errno = EINVAL;					\
			return (-1);					\
		}							\
	} while (0)

#endif /* _POSIX1E_ACLVAR_H_ */
