/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * <sys/acl.h>: the POSIX.1e-style interface to extended (NFSv4-like)
 * access control lists. Written for Minkar from the library that
 * implements it (posix1e/), the kernel's <sys/kauth.h> whose values the
 * rights and flags share, and the published ABI values of the constants.
 *
 * Sources of the acl_tag_t, acl_type_t, acl_entry_id_t and
 * ACL_FLAG_DEFER_INHERIT values (clean-room group libsystem_info,
 * 11 Dec 2026): Factor's io.files.acls.macos.ffi (BSD-2-Clause;
 * factor/factor at b06f8940900afa53f5673bca46525e765898bad7,
 * extra/io/files/acls/macos/ffi/ffi.factor) and posixutils-rs (MIT;
 * rustcoreutils/posixutils-rs at ed241d2f4e63646a12e1903a644775780a135503,
 * plib/src/acl/darwin.rs), with the line of each below; each was also
 * measured on the reference build (~/ref-libinfo): acl_get_entry() and
 * acl_create_entry_np() take the positions as given, acl_get_file() takes
 * only ACL_TYPE_EXTENDED, a new entry's tag is 0, and acl_to_text() names
 * flag 1 "defer_inherit".
 */

#ifndef _SYS_ACL_H
#define _SYS_ACL_H

#include <sys/cdefs.h>
#include <sys/types.h>
#include <sys/kauth.h>

#define __DARWIN_ACL_READ_DATA			(1 << 1)
#define __DARWIN_ACL_LIST_DIRECTORY		__DARWIN_ACL_READ_DATA
#define __DARWIN_ACL_WRITE_DATA			(1 << 2)
#define __DARWIN_ACL_ADD_FILE			__DARWIN_ACL_WRITE_DATA
#define __DARWIN_ACL_EXECUTE			(1 << 3)
#define __DARWIN_ACL_SEARCH			__DARWIN_ACL_EXECUTE
#define __DARWIN_ACL_DELETE			(1 << 4)
#define __DARWIN_ACL_APPEND_DATA		(1 << 5)
#define __DARWIN_ACL_ADD_SUBDIRECTORY		__DARWIN_ACL_APPEND_DATA
#define __DARWIN_ACL_DELETE_CHILD		(1 << 6)
#define __DARWIN_ACL_READ_ATTRIBUTES		(1 << 7)
#define __DARWIN_ACL_WRITE_ATTRIBUTES		(1 << 8)
#define __DARWIN_ACL_READ_EXTATTRIBUTES		(1 << 9)
#define __DARWIN_ACL_WRITE_EXTATTRIBUTES	(1 << 10)
#define __DARWIN_ACL_READ_SECURITY		(1 << 11)
#define __DARWIN_ACL_WRITE_SECURITY		(1 << 12)
#define __DARWIN_ACL_CHANGE_OWNER		(1 << 13)
#define __DARWIN_ACL_SYNCHRONIZE		(1 << 20)

#define __DARWIN_ACL_EXTENDED_ALLOW		1
#define __DARWIN_ACL_EXTENDED_DENY		2

#define __DARWIN_ACL_ENTRY_INHERITED		(1 << 4)
#define __DARWIN_ACL_ENTRY_FILE_INHERIT		(1 << 5)
#define __DARWIN_ACL_ENTRY_DIRECTORY_INHERIT	(1 << 6)
#define __DARWIN_ACL_ENTRY_LIMIT_INHERIT	(1 << 7)
#define __DARWIN_ACL_ENTRY_ONLY_INHERIT		(1 << 8)
#define __DARWIN_ACL_FLAG_NO_INHERIT		(1 << 17)

/* The most entries an ACL holds. */
#define ACL_MAX_ENTRIES		128

/* Rights an entry grants or denies; the kernel's KAUTH_VNODE_* bits. */
typedef enum {
	ACL_READ_DATA		= __DARWIN_ACL_READ_DATA,
	ACL_LIST_DIRECTORY	= __DARWIN_ACL_LIST_DIRECTORY,
	ACL_WRITE_DATA		= __DARWIN_ACL_WRITE_DATA,
	ACL_ADD_FILE		= __DARWIN_ACL_ADD_FILE,
	ACL_EXECUTE		= __DARWIN_ACL_EXECUTE,
	ACL_SEARCH		= __DARWIN_ACL_SEARCH,
	ACL_DELETE		= __DARWIN_ACL_DELETE,
	ACL_APPEND_DATA		= __DARWIN_ACL_APPEND_DATA,
	ACL_ADD_SUBDIRECTORY	= __DARWIN_ACL_ADD_SUBDIRECTORY,
	ACL_DELETE_CHILD	= __DARWIN_ACL_DELETE_CHILD,
	ACL_READ_ATTRIBUTES	= __DARWIN_ACL_READ_ATTRIBUTES,
	ACL_WRITE_ATTRIBUTES	= __DARWIN_ACL_WRITE_ATTRIBUTES,
	ACL_READ_EXTATTRIBUTES	= __DARWIN_ACL_READ_EXTATTRIBUTES,
	ACL_WRITE_EXTATTRIBUTES	= __DARWIN_ACL_WRITE_EXTATTRIBUTES,
	ACL_READ_SECURITY	= __DARWIN_ACL_READ_SECURITY,
	ACL_WRITE_SECURITY	= __DARWIN_ACL_WRITE_SECURITY,
	ACL_CHANGE_OWNER	= __DARWIN_ACL_CHANGE_OWNER,
	ACL_SYNCHRONIZE		= __DARWIN_ACL_SYNCHRONIZE
} acl_perm_t;

/* The kind of an entry. */
typedef enum {
	ACL_UNDEFINED_TAG	= 0,	/* ffi.factor:73 */
	ACL_EXTENDED_ALLOW	= __DARWIN_ACL_EXTENDED_ALLOW,
	ACL_EXTENDED_DENY	= __DARWIN_ACL_EXTENDED_DENY
} acl_tag_t;

/* Which ACL of an object; only ACL_TYPE_EXTENDED is supported. */
typedef enum {
	ACL_TYPE_EXTENDED	= 0x00000100,	/* ffi.factor:24, darwin.rs:69 */
	ACL_TYPE_ACCESS		= 0x00000000,	/* ffi.factor:26 */
	ACL_TYPE_DEFAULT	= 0x00000001,	/* ffi.factor:27 */
	ACL_TYPE_AFS		= 0x00000002,	/* ffi.factor:28 */
	ACL_TYPE_CODA		= 0x00000003,	/* ffi.factor:29 */
	ACL_TYPE_NTFS		= 0x00000004,	/* ffi.factor:30 */
	ACL_TYPE_NWFS		= 0x00000005	/* ffi.factor:31 */
} acl_type_t;

/* Positions for acl_get_entry() and acl_create_entry_np(). */
typedef enum {
	ACL_FIRST_ENTRY		= 0,	/* ffi.factor:19, darwin.rs:70 */
	ACL_NEXT_ENTRY		= -1,	/* ffi.factor:20, darwin.rs:71 */
	ACL_LAST_ENTRY		= -2	/* ffi.factor:21 */
} acl_entry_id_t;

/*
 * MINKAR-INTERFACE-UNSOURCED: ACL_UNDEFINED_ID is not defined. acl(9)
 * names it without a value, FreeBSD's ((uid_t)-1) is FreeBSD's only, and
 * no call of this interface returns or takes it, so it cannot be measured.
 */

/* Flags of an ACL (the first two) and of an entry (the others). */
typedef enum {
	ACL_FLAG_DEFER_INHERIT		= (1 << 0),	/* ffi.factor:85 */
	ACL_FLAG_NO_INHERIT		= __DARWIN_ACL_FLAG_NO_INHERIT,
	ACL_ENTRY_INHERITED		= __DARWIN_ACL_ENTRY_INHERITED,
	ACL_ENTRY_FILE_INHERIT		= __DARWIN_ACL_ENTRY_FILE_INHERIT,
	ACL_ENTRY_DIRECTORY_INHERIT	= __DARWIN_ACL_ENTRY_DIRECTORY_INHERIT,
	ACL_ENTRY_LIMIT_INHERIT		= __DARWIN_ACL_ENTRY_LIMIT_INHERIT,
	ACL_ENTRY_ONLY_INHERIT		= __DARWIN_ACL_ENTRY_ONLY_INHERIT
} acl_flag_t;

/* Opaque handles; their layout is private to the library. */
struct _acl;
struct _acl_entry;
struct _acl_permset;
struct _acl_flagset;

typedef struct _acl		*acl_t;
typedef struct _acl_entry	*acl_entry_t;
typedef struct _acl_permset	*acl_permset_t;
typedef struct _acl_flagset	*acl_flagset_t;
typedef u_int64_t		acl_permset_mask_t;

__BEGIN_DECLS

/* ACLs */
extern acl_t	acl_dup(acl_t acl);
extern int	acl_free(void *obj_p);
extern acl_t	acl_init(int count);

/* Entries */
extern int	acl_copy_entry(acl_entry_t dest_d, acl_entry_t src_d);
extern int	acl_create_entry(acl_t *acl_p, acl_entry_t *entry_p);
extern int	acl_create_entry_np(acl_t *acl_p, acl_entry_t *entry_p,
		    int entry_index);
extern int	acl_delete_entry(acl_t acl, acl_entry_t entry_d);
extern int	acl_get_entry(acl_t acl, int entry_id, acl_entry_t *entry_p);
extern int	acl_valid(acl_t acl);
extern int	acl_valid_fd_np(int fd, acl_type_t type, acl_t acl);
extern int	acl_valid_file_np(const char *path, acl_type_t type,
		    acl_t acl);
extern int	acl_valid_link_np(const char *path, acl_type_t type,
		    acl_t acl);

/* Permissions */
extern int	acl_add_perm(acl_permset_t permset_d, acl_perm_t perm);
extern int	acl_calc_mask(acl_t *acl_p);
extern int	acl_clear_perms(acl_permset_t permset_d);
extern int	acl_delete_perm(acl_permset_t permset_d, acl_perm_t perm);
extern int	acl_get_perm_np(acl_permset_t permset_d, acl_perm_t perm);
extern int	acl_get_permset(acl_entry_t entry_d, acl_permset_t *permset_p);
extern int	acl_set_permset(acl_entry_t entry_d, acl_permset_t permset_d);
/*
 * MINKAR-INTERFACE-UNSOURCED: the availability annotations of the three
 * permset mask calls; none is written (no allowed input gives them, and
 * their manual page has no HISTORY).
 */
extern int	acl_maximal_permset_mask_np(acl_permset_mask_t *mask_p);
extern int	acl_get_permset_mask_np(acl_entry_t entry_d,
		    acl_permset_mask_t *mask_p);
extern int	acl_set_permset_mask_np(acl_entry_t entry_d,
		    acl_permset_mask_t mask);

/* Flags */
extern int	acl_add_flag_np(acl_flagset_t flagset_d, acl_flag_t flag);
extern int	acl_clear_flags_np(acl_flagset_t flagset_d);
extern int	acl_delete_flag_np(acl_flagset_t flagset_d, acl_flag_t flag);
extern int	acl_get_flag_np(acl_flagset_t flagset_d, acl_flag_t flag);
extern int	acl_get_flagset_np(void *obj_p, acl_flagset_t *flagset_p);
extern int	acl_set_flagset_np(void *obj_p, acl_flagset_t flagset_d);

/* Tags and qualifiers */
extern void	*acl_get_qualifier(acl_entry_t entry_d);
extern int	acl_get_tag_type(acl_entry_t entry_d, acl_tag_t *tag_type_p);
extern int	acl_set_qualifier(acl_entry_t entry_d,
		    const void *tag_qualifier_p);
extern int	acl_set_tag_type(acl_entry_t entry_d, acl_tag_t tag_type);

/* Objects */
extern int	acl_delete_def_file(const char *path_p);
extern acl_t	acl_get_fd(int fd);
extern acl_t	acl_get_fd_np(int fd, acl_type_t type);
extern acl_t	acl_get_file(const char *path_p, acl_type_t type);
extern acl_t	acl_get_link_np(const char *path_p, acl_type_t type);
extern int	acl_set_fd(int fd, acl_t acl);
extern int	acl_set_fd_np(int fd, acl_t acl, acl_type_t acl_type);
extern int	acl_set_file(const char *path_p, acl_type_t type, acl_t acl);
extern int	acl_set_link_np(const char *path_p, acl_type_t type,
		    acl_t acl);

/* Translation */
extern ssize_t	acl_copy_ext(void *buf_p, acl_t acl, ssize_t size);
extern ssize_t	acl_copy_ext_native(void *buf_p, acl_t acl, ssize_t size);
extern acl_t	acl_copy_int(const void *buf_p);
extern acl_t	acl_copy_int_native(const void *buf_p);
extern acl_t	acl_from_text(const char *buf_p);
extern ssize_t	acl_size(acl_t acl);
extern char	*acl_to_text(acl_t acl, ssize_t *len_p);

__END_DECLS

#endif /* _SYS_ACL_H */
