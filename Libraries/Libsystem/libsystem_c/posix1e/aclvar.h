/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The private layout behind acl_t and acl_entry_t, and the checks the
 * posix1e functions make on their arguments. Written for Minkar from the
 * functions that use it.
 *
 * The magic numbers and the layout of struct _acl and struct _acl_entry
 * are Minkar's own decision (11 Dec 2026): acl_t and acl_entry_t are
 * opaque, and no published binary sees inside them. (copyfile.c declares
 * its own struct acl_entry for a debugging macro with another magic
 * number, and reads only the permission word through acl_permset_t.)
 * What the checks accept and refuse is behavior an application sees: it
 * was measured on the clean-room reference build (clean-room group
 * libsystem_info, 11 Dec 2026), and each check says what.
 */

#ifndef _POSIX1E_ACLVAR_H_
#define _POSIX1E_ACLVAR_H_

#include <sys/types.h>
#include <sys/acl.h>
#include <sys/kauth.h>
#include <sys/fcntl.h>
#include <errno.h>
#include <stddef.h>
#include <stdint.h>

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

/*
 * A small integer cast to a pointer is never an ACL or an entry, and is
 * refused before it is read. Measured on the clean-room reference build
 * (clean-room group libsystem_info-3, 11 Dec 2026) with every value from
 * 0 to 256 as the acl_t or acl_entry_t argument of acl_valid, acl_dup,
 * acl_get_tag_type, acl_get_flagset_np and acl_delete_entry, and with 0,
 * 1, 2, 3, 4, 8, 0x10, 0xff, 0x100, 0xfff, 0x1000, 0xffff and 0x10000 for
 * every public function that takes one: 0 to 0x10 are refused (EINVAL),
 * and from 0x11 up the reference build reads the address and the program
 * dies of SIGSEGV. Minkar refuses everything below _ACL_MIN_ADDRESS
 * (EINVAL): a deliberate difference from the reference build, which
 * crashes on 0x11 to 0xfff. The bound is Minkar's own: the first page,
 * where no allocation lies.
 */
#define _ACL_MIN_ADDRESS	0x1000
#define _ACL_PLAUSIBLE(p)	((uintptr_t)(p) >= _ACL_MIN_ADDRESS)
/*
 * Measured: NULL, _FILESEC_REMOVE_ACL (both below _ACL_MIN_ADDRESS),
 * memory of zeros or of 0xff bytes, and an entry passed as an ACL are
 * refused (EINVAL) by acl_valid, acl_dup, acl_to_text, acl_get_entry and
 * acl_create_entry; acl_size, acl_copy_ext and acl_set_file treat
 * _FILESEC_REMOVE_ACL on their own.
 */
#define _ACL_VALID_ACL(a)						\
	(_ACL_PLAUSIBLE(a) &&						\
	    ((struct _acl *)(a))->a_magic == _ACL_ACL_MAGIC)
/*
 * Measured: acl_get_flagset_np(_FILESEC_REMOVE_ACL) is refused (EINVAL);
 * it tries the argument as an entry after an ACL, so an entry is not
 * _FILESEC_REMOVE_ACL either (nor NULL nor a small value, as above).
 */
#define _ACL_VALID_ENTRY(e)						\
	(_ACL_PLAUSIBLE(e) &&						\
	    ((struct _acl_entry *)(e))->ae_magic == _ACL_ENTRY_MAGIC)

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
/*
 * The entry must be one of the ACL's own: at or above its first entry,
 * below the end of its entries and on an entry's boundary; an entry that
 * lies below the ACL or above it (another ACL's, higher in memory) gives
 * EINVAL, and so does every entry when the ACL is empty. This is a
 * deliberate difference from the reference build, which checks only the
 * lower bound, takes an entry that lies above the ACL and removes the
 * ACL's last entry (maintainer's decision, 11 Dec 2026). The addresses
 * are compared as integers, since the entry need not point into the ACL.
 */
#define _ACL_VALIDATE_ENTRY_CONTAINED(a, e)				\
	do {								\
		uintptr_t _first = (uintptr_t)&(a)->a_ace[0];		\
		uintptr_t _end = (uintptr_t)&(a)->a_ace[(a)->a_entries]; \
		uintptr_t _at = (uintptr_t)(e);				\
		if (_at < _first || _at >= _end ||			\
		    (_at - _first) % sizeof(struct _acl_entry) != 0) {	\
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
