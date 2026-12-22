/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The results of checking a user's password, written for Minkar from how
 * its users take them: authd's engine.c, which calls checkpw_internal and
 * goes on only on CHECKPW_SUCCESS, and Minkar's checkpw_internal
 * (minkar/authd/checkpw.c).
 *
 * MINKAR-INTERFACE-UNSOURCED-WAITING: the four values. No allowed input gives
 * them, and they cannot be measured: the clean-room reference build
 * exports no checkpw() (clean-room group libsystem_info, 11 Dec 2026).
 * The values written there (0, -1, -2, -3) are kept because apps use this
 * interface; their only recorded origin is the incident of 1 Dec 2026,
 * and they have no allowed source.
 * Searched for in group cr/unsourced-9 (20 Dec 2026) without a source; not
 * searched again (Docs/Licensing.md).
 */

#ifndef _SECURITY_CHECKPW_H_
#define _SECURITY_CHECKPW_H_

enum {
	CHECKPW_SUCCESS		= 0,	/* the password is the user's */
	CHECKPW_UNKNOWNUSER	= -1,	/* no such user */
	CHECKPW_BADPASSWORD	= -2,	/* a wrong password */
	CHECKPW_FAILURE		= -3	/* it could not be checked */
};

#endif /* _SECURITY_CHECKPW_H_ */
