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
 * What a pointer must be before the structure behind it is read. Measured
 * on the clean-room reference build with every public function that takes
 * an acl_t or an acl_entry_t (clean-room groups libsystem_info-3 and
 * libsystem_info-4, 11 Dec 2026; the values and results are in
 * libsystem_info-4's record):
 *
 * - Small positive values (0x2 to 0x1100 one by one, then up to
 *   0x100000000): 0x2 to 0x10 are refused (EINVAL); from 0x11 up the
 *   reference build reads the address and dies of SIGSEGV.
 * - Small negative values (-0x1 to -0x1100 one by one, then down to
 *   -0x100000000): -0x1 to -0x10 are refused (EINVAL); from -0x11 down it
 *   dies of SIGSEGV.
 * - An ACL or an entry moved by -4 to +8 bytes, or one passed as the
 *   other and moved by 1 to 3: refused (EINVAL).
 * - Memory that is not mapped: SIGSEGV (SIGBUS for a PROT_NONE page);
 *   also a pointer 2 bytes before the end of a mapped page followed by an
 *   unmapped one. Mapped memory of zeros is refused (EINVAL).
 *
 * Minkar refuses (EINVAL) the first page and the last page of the address
 * space, and any pointer not aligned as struct _acl and struct _acl_entry
 * are, before it reads anything. Where the reference build crashes (0x11
 * to 0xfff, -0x11 to -0x1000, a misaligned pointer at a page's end) that
 * is a deliberate difference; the bounds are Minkar's own: no allocation
 * lies in either page, and every ACL and entry is aligned. Unmapped
 * memory that passes these checks still crashes, as on the reference
 * build.
 */
#define _ACL_MIN_ADDRESS	0x1000
#define _ACL_MAX_ADDRESS	(UINTPTR_MAX - _ACL_MIN_ADDRESS)
#define _ACL_ALIGN_MASK		(__alignof__(struct _acl_entry) - 1)
_Static_assert(__alignof__(struct _acl) == __alignof__(struct _acl_entry),
    "ACLs and entries are checked with one alignment");
#define _ACL_PLAUSIBLE(p)						\
	((uintptr_t)(p) >= _ACL_MIN_ADDRESS &&				\
	    (uintptr_t)(p) <= _ACL_MAX_ADDRESS &&			\
	    ((uintptr_t)(p) & _ACL_ALIGN_MASK) == 0)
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
/*
 * What an acl_permset_t or acl_flagset_t must be before the word behind
 * it is read or written. Measured on the clean-room reference build with
 * every public function that takes one (clean-room group
 * libsystem_info-5, 11 Dec 2026; the values and results are in its
 * record): it checks nothing.
 *
 * - NULL, _FILESEC_REMOVE_ACL, small positive values (0x2 to 0x1100 one
 *   by one, then up to 0x100000000) and small negative ones (-0x1 to
 *   -0x1100, then down to -0x100000000): SIGSEGV.
 * - A valid permset or flagset (of an entry, or of an ACL) moved by -4 to
 *   +8 bytes: the word at that address is used and the call succeeds.
 * - Memory that is not mapped: SIGSEGV (SIGBUS for a PROT_NONE page),
 *   also 2 bytes before the end of a mapped page followed by an unmapped
 *   one. Mapped memory of zeros, the last word of a mapped page and the
 *   permset or flagset of an ACL given back with acl_free(): the call
 *   succeeds.
 *
 * Minkar refuses (EINVAL) the first and the last page of the address
 * space, the bounds of _ACL_PLAUSIBLE, where the reference build crashes:
 * that is a deliberate difference. Alignment is not checked: a misaligned
 * word is used, as on the reference build, so a pointer that runs into an
 * unmapped page, and any other unmapped memory, still crashes.
 */
#define _ACL_VALID_SET(s)						\
	((uintptr_t)(s) >= _ACL_MIN_ADDRESS &&				\
	    (uintptr_t)(s) <= _ACL_MAX_ADDRESS)
#define _ACL_VALIDATE_SET(s)						\
	do {								\
		if (!_ACL_VALID_SET(s)) {				\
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
