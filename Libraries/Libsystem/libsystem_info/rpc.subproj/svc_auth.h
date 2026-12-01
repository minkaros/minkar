/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The server side's authenticator: svc_getreq() checks each request's
 * credentials with it. OpenBSD leaves this header empty and keeps the
 * declaration to its libc; libsystem_info exports it.
 */

#ifndef _RPC_SVCAUTH_H
#define _RPC_SVCAUTH_H

#include <sys/cdefs.h>

struct svc_req;
struct rpc_msg;

__BEGIN_DECLS
extern enum auth_stat _authenticate(struct svc_req *, struct rpc_msg *);
__END_DECLS

#endif /* !_RPC_SVCAUTH_H */
