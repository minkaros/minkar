/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * What libsystem_info exports beside OpenBSD's RPC and YP code: the
 * hyper and long long XDR names of xdr_int64_t and xdr_u_int64_t,
 * _rpc_dtablesize(), getdomainname()/setdomainname(), and noisy stubs
 * for four private calls of the reference: three that take a timeout,
 * and pmap_wakeup().
 */

#include <sys/types.h>
#include <sys/param.h>
#include <sys/sysctl.h>
#include <string.h>
#include <unistd.h>
#include <rpc/rpc.h>
#include <minkar/stub.h>

bool_t
xdr_hyper(XDR *xdrs, quad_t *llp)
{
	return xdr_int64_t(xdrs, (int64_t *)llp);
}

bool_t
xdr_u_hyper(XDR *xdrs, u_quad_t *ullp)
{
	return xdr_u_int64_t(xdrs, (u_int64_t *)ullp);
}

bool_t
xdr_longlong_t(XDR *xdrs, quad_t *llp)
{
	return xdr_int64_t(xdrs, (int64_t *)llp);
}

bool_t
xdr_u_longlong_t(XDR *xdrs, u_quad_t *ullp)
{
	return xdr_u_int64_t(xdrs, (u_int64_t *)ullp);
}

/* The most descriptors select() can watch: the RPC servers' limit. */
int
_rpc_dtablesize(void)
{
	static int size;

	if (size == 0) {
		size = getdtablesize();
		if (size > FD_SETSIZE)
			size = FD_SETSIZE;
	}
	return size;
}

/* The NIS (YP) domain name, kern.nisdomainname. */
int
getdomainname(char *name, int namelen)
{
	int mib[2] = { CTL_KERN, KERN_NISDOMAINNAME };
	size_t len;

	if (namelen < 0)
		namelen = 0;
	len = (size_t)namelen;
	return sysctl(mib, 2, name, &len, NULL, 0) == -1 ? -1 : 0;
}

int
setdomainname(const char *name, int namelen)
{
	int mib[2] = { CTL_KERN, KERN_NISDOMAINNAME };

	if (namelen < 0)
		namelen = 0;
	return sysctl(mib, 2, NULL, NULL, (void *)name, (size_t)namelen);
}

/*
 * Private calls of the reference's libsystem_info, with a connection or
 * reply timeout. No header declares them and nothing in Minkar calls
 * them; whoever does gets the failure of the calls they stand for.
 */
int pmap_wakeup(void);
void *clnttcp_create_timeout(void);
void *clntudp_bufcreate_timeout(void);
unsigned short pmap_getport_timeout(void);

void *
clnttcp_create_timeout(void)
{
	MINKAR_STUB();
	rpc_createerr.cf_stat = RPC_SYSTEMERROR;
	return NULL;
}

void *
clntudp_bufcreate_timeout(void)
{
	MINKAR_STUB();
	rpc_createerr.cf_stat = RPC_SYSTEMERROR;
	return NULL;
}

unsigned short
pmap_getport_timeout(void)
{
	MINKAR_STUB();
	rpc_createerr.cf_stat = RPC_PMAPFAILURE;
	return 0;
}

int
pmap_wakeup(void)
{
	MINKAR_STUB();
	return -1;
}
