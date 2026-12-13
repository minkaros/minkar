SUBDIR =
MK_WERROR = no
LIB = system_info
SRCS = 	./dns.subproj/herror.c \
	./dns.subproj/res_comp.c \
	./dns.subproj/res_query.c \
	./gen.subproj/getifaddrs.c \
	./gen.subproj/if_indextoname.c \
	./gen.subproj/if_nameindex.c \
	./gen.subproj/if_nametoindex.c \
	./gen.subproj/ip6opt.c \
	./gen.subproj/map_v4v6.c \
	./gen.subproj/rthdr.c \
	./gen.subproj/vars.c \
	./lookup.subproj/cache_module.c \
	./lookup.subproj/ds_module.c \
	./lookup.subproj/file_module.c \
	./lookup.subproj/ils.c \
	./lookup.subproj/kvbuf.c \
	./lookup.subproj/libinfo.c \
	./lookup.subproj/mdns_module.c \
	./lookup.subproj/search_module.c \
	./lookup.subproj/si_data.c \
	./lookup.subproj/si_getaddrinfo.c \
	./lookup.subproj/si_module.c \
	./lookup.subproj/thread_data.c \
	./membership.subproj/membership.c \
	./nis.subproj/xdr_domainname.c \
	./nis.subproj/xdr_keydat.c \
	./nis.subproj/xdr_mapname.c \
	./nis.subproj/xdr_peername.c \
	./nis.subproj/xdr_valdat.c \
	./nis.subproj/xdr_ypbind_binding.c \
	./nis.subproj/xdr_ypbind_resp.c \
	./nis.subproj/xdr_ypbind_resptype.c \
	./nis.subproj/xdr_ypbind_setdom.c \
	./nis.subproj/xdr_ypmaplist.c \
	./nis.subproj/xdr_ypreq_key.c \
	./nis.subproj/xdr_ypreq_nokey.c \
	./nis.subproj/xdr_ypresp_all.c \
	./nis.subproj/xdr_ypresp_key_val.c \
	./nis.subproj/xdr_ypresp_maplist.c \
	./nis.subproj/xdr_ypresp_master.c \
	./nis.subproj/xdr_ypresp_order.c \
	./nis.subproj/xdr_ypresp_val.c \
	./nis.subproj/xdr_ypstat.c \
	./nis.subproj/yp_all.c \
	./nis.subproj/yp_bind.c \
	./nis.subproj/yp_first.c \
	./nis.subproj/yp_get_default_domain.c \
	./nis.subproj/yp_maplist.c \
	./nis.subproj/yp_master.c \
	./nis.subproj/yp_order.c \
	./nis.subproj/yperr_string.c \
	./nis.subproj/ypmatch_cache.c \
	./nis.subproj/yppasswd_xdr.c \
	./nis.subproj/ypprot_err.c \
	./rpc.subproj/auth_none.c \
	./rpc.subproj/auth_unix.c \
	./rpc.subproj/authunix_prot.c \
	./lookup.subproj/muser_module.c \
	./rpc.subproj/bindresvport.c \
	./rpc.subproj/clnt_generic.c \
	./rpc.subproj/clnt_perror.c \
	./rpc.subproj/clnt_raw.c \
	./rpc.subproj/clnt_simple.c \
	./rpc.subproj/clnt_tcp.c \
	./rpc.subproj/clnt_udp.c \
	./rpc.subproj/clnt_udp_bufcreate.c \
	./rpc.subproj/get_myaddress.c \
	./lookup.subproj/si_compare.c \
	./rpc.subproj/getrpcent.c \
	./rpc.subproj/getrpcport.c \
	./rpc.subproj/pmap_clnt.c \
	./rpc.subproj/pmap_getmaps.c \
	./rpc.subproj/pmap_getport.c \
	./rpc.subproj/pmap_prot.c \
	./rpc.subproj/pmap_prot2.c \
	./rpc.subproj/pmap_rmt.c \
	./rpc.subproj/rpc_callmsg.c \
	./rpc.subproj/rpc_commondata.c \
	./rpc.subproj/rpc_minkar.c \
	./rpc.subproj/rpc_prot.c \
	./rpc.subproj/svc.c \
	./rpc.subproj/svc_auth.c \
	./rpc.subproj/svc_auth_unix.c \
	./rpc.subproj/svc_raw.c \
	./rpc.subproj/svc_run.c \
	./rpc.subproj/svc_simple.c \
	./rpc.subproj/svc_tcp.c \
	./rpc.subproj/svc_udp.c \
	./rpc.subproj/xdr.c \
	./rpc.subproj/xdr_array.c \
	./rpc.subproj/xdr_float.c \
	./rpc.subproj/xdr_mem.c \
	./rpc.subproj/xdr_rec.c \
	./rpc.subproj/xdr_reference.c \
	./rpc.subproj/xdr_sizeof.c \
	./rpc.subproj/xdr_stdio.c \
	./util.subproj/hton.c \
	./util.subproj/rcmd.c \
	./gen.subproj/ethers.c \
	./gen.subproj/getifmaddrs.c \
	./lookup.subproj/getnameinfo_link.c \
	./gen.subproj/configuration_profile.c

.PATH: ${.OBJDIR}
SRCS += notify_ipcUser.c
SLF = /System/Library/Frameworks

HDRS = -I${.CURDIR} \
	-I${.CURDIR}/Libinfo \
	-I${.CURDIR}/gen.subproj \
	-I${.CURDIR}/nis.subproj \
	-I${.CURDIR}/lookup.subproj \
	-I${.CURDIR}/membership.subproj \
	-I${.CURDIR}/../liblaunch \
	-I${.CURDIR}/../libsystem_notify \
	-I${.CURDIR}/../libdispatch-1173/private \
	-I${.CURDIR}/../libresolv \
	-I${.CURDIR}/../../openbsm \
	-I${.CURDIR}/../libsystem_c/locale \
	-I${.CURDIR}/../libsystem_trace \
	-I${ROOT_SOURCE_DIR}/BSD/usr.sbin/mDNSResponder/mDNSShared \
	-I${ROOT_SOURCE_DIR}/BSD/usr.sbin/configd/dnsinfo \
	-I${ROOT_SOURCE_DIR}/BSD/sbin/launchd \
	-I${MINKAR_SDKROOT}/usr/include/arpa \
	-I${MINKAR_SDKROOT}/usr/local/include/kernel \
	-idirafter${XNU_USERLAND}/libkern \
	-I${MINKAR_SDKROOT}/System/Library/Frameworks/System.framework/Versions/B/PrivateHeaders

# DS_AVAILABLE: users and groups from the directory service (directoryd,
# 13 Nov 2026), which a sandboxed process may ask when it may not read
# /etc; membership.c keeps its local answers (no membership service).
CFLAGS = -Os --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-DPRIVATE -DDS_AVAILABLE=1 -D__APPLE__ -fblocks -fno-common -DDISPATCH_USE_DTRACE=0 \
	-DINET6 -D__DARWIN_NON_CANCELABLE -DCONFIG_MAC -DSYNTH_ROOTFS \
	-DTARGET_OS_BRIDGE=0 -Wno-int-conversion -Wno-implicit-int \
        ${HDRS} \
	-include${.CURDIR}/../libsystem_trace/log.h

# RPC and YP (rpc.subproj, nis.subproj) are OpenBSD's libc code: each
# file is built with what it expects from the rest of OpenBSD's libc.
.for f in ${SRCS:M*/rpc.subproj/*} ${SRCS:M*/nis.subproj/*}
CFLAGS.${f:T} += -include ${.CURDIR}/rpc.subproj/openbsd_compat.h \
	-I${.CURDIR}/rpc.subproj -I${.CURDIR}/nis.subproj
.endfor

# si_compare.c sends its requests to the kernel's netsrc control with
# sendmsg_x and reads the answers with recvmsg_x, from the SDK's private
# <sys/socket_private.h>; that directory comes after the public headers.
CFLAGS.si_compare.c += -idirafter ${MINKAR_SDKROOT}/usr/local/include

MIG_FLAGS = -mmacos-version-min=${MACOS_VERSION_MIN} ${HDRS} -D__MigTypeCheck

# The library's own versions, as its stub in Libraries/bootstrap/stubs
# says them: not the release's (PROD_VERSION).
LIBINFO_CURRENT_VERSION = 0.7.1
LIBINFO_COMPATIBILITY_VERSION = 1

LDFLAGS = -Wl,-syslibroot,${MINKAR_SDKROOT}/usr/lib -umbrella System \
    -L${MINKAR_SDKROOT}/usr/lib -L${MINKAR_SDKROOT}/usr/lib/system \
    -Wl,-current_version,${LIBINFO_CURRENT_VERSION} \
    -Wl,-compatibility_version,${LIBINFO_COMPATIBILITY_VERSION} \
    -Wl,-install_name,/usr/lib/system/libsystem_info.dylib -lsystem_c -lxpc \
    -lsystem_blocks -lsystem_malloc -lsystem_platform -lsystem_kernel \
    -lsystem_trace -lsystem_dnssd -lsystem_notify -ldispatch -ldyld \
    -lsystem_pthread -mmacos-version-min=${MACOS_VERSION_MIN}


all: ${.OBJDIR}/lib${LIB}.dylib

notify_ipc.h notify_ipcUser.c notify_ipcServer.c: ${.CURDIR}/../libsystem_notify/notify_ipc.defs
	${MIG} ${MIG_FLAGS} -novouchers -header notify_ipc.h \
		${.CURDIR}/../libsystem_notify/notify_ipc.defs

copyheaders:
	cd ${.CURDIR}; DSTROOT=${MINKAR_SDKROOT} SRCROOT=${.CURDIR} \
		bash ./xcodescripts/install_files.sh

lib${LIB}.a: copyheaders

${.OBJDIR}/lib${LIB}.dylib: notify_ipcUser.c lib${LIB}.a
	${CC} -fuse-ld=${LD} -shared -dylib -o ${.TARGET} \
		-Wl,-force_load,${.OBJDIR}/lib${LIB}.a ${LDFLAGS}
	mkdir -p ${MINKAR_SDKROOT}/usr/lib/system ${SYSROOT_DIR}/usr/lib/system
	rsync -cL ${.TARGET} ${MINKAR_SDKROOT}/usr/lib/system/
	rsync -cL ${.TARGET} ${SYSROOT_DIR}/usr/lib/system/

.include <bsd.lib.mk>

# The flags above change what the sources build (DS_AVAILABLE): the
# objects are rebuilt when this file changes.
${OBJS}: ${.CURDIR}/makefile
