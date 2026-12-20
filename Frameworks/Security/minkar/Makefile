# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Security.framework: Minkar's own subset of the API (decided 9 Nov 2026),
# beside the APSL Security sources in the parent directory, which are to
# replace it. libcrypto (built in the BSD stage, after the frameworks) is
# opened at run time.

MK_WERROR = no
FRAMEWORK = Security
FMWK_VERSION = A
FMWK_COMPAT_VERSION = 1.0.0
# SecureTransport.c is Minkar's own, on libssl; its public headers are the
# APSL ones of OSX/libsecurity_ssl and protocol (their engine needs coreTLS,
# which is not in the tree).
# Authorization is Apple's client (APSL, OSX/libsecurity_authorization),
# which talks to authd (BSD/usr.sbin/authd), with its headers; only
# AuthorizationExecuteWithPrivileges is ours (AuthorizationExecute.c).
MINKAR_SRCS = SecBase.c AuthorizationExecute.c Keychain.c Access.c Crypto.c CertFields.c CMS.c Transform.c \
	Policy.c Trust.c SecTask.c Identity.c SecureTransport.c SecRandom.c CertValues.c SecAccessControl.c \
	SecProtocol.m Session.c
SRCS = ${MINKAR_SRCS} Authorization.c authutilities.c
HEADERS = Security.h SecBase.h SecBaseErrors.h include/Security/Authorization.h include/Security/AuthorizationTags.h \
	include/Security/AuthorizationDB.h include/Security/AuthorizationPlugin.h SecItem.h SecKeychain.h SecCertificate.h SecKey.h SecImportExport.h SecTransform.h SecPolicy.h \
	include/Security/CSCommon.h include/Security/SecCode.h include/Security/SecStaticCode.h \
	include/Security/SecRequirement.h \
	SecTrust.h SecTask.h SecTrustSettings.h SecIdentity.h SecAccessControl.h SecAccess.h \
	include/Security/SecureTransport.h include/Security/CipherSuite.h include/Security/SecProtocolTypes.h \
	include/Security/SecProtocolObject.h include/Security/SecProtocolOptions.h include/Security/SecProtocolMetadata.h \
	include/Security/SecRandom.h SecIdentitySearch.h SecPolicySearch.h AuthSession.h
SUBDIR =

APSL_AUTH = ${.CURDIR}/../OSX/libsecurity_authorization/lib
APSL_AUTHD = ${.CURDIR}/../OSX/authd
.PATH: ${APSL_AUTH} ${APSL_AUTHD}
APSL_CFLAGS = -fblocks -Wno-everything -include ${APSL_AUTHD}/security.auth-Prefix.pch \
	-I${.CURDIR}/authd/compat -I${APSL_AUTHD} -I${APSL_AUTH} -I${.CURDIR}/../header_symlinks/macOS \
	-I${.CURDIR}/../header_symlinks -I${.CURDIR}/.. -I${.CURDIR}/../OSX
CFLAGS.Authorization.c = ${MINKAR_INCS} ${APSL_CFLAGS}
CFLAGS.authutilities.c = ${MINKAR_INCS} ${APSL_CFLAGS}

FMWKS = ${MINKAR_SDKROOT}/System/Library/Frameworks
# include/Security: the APSL Authorization and code-signing headers, as
# <Security/...> while the framework itself builds. Only Minkar's own C
# sources see Minkar's headers; the APSL code-signing sources see their
# own (codesigning/codesigning.mk).
MINKAR_INCS = -I${.CURDIR} -I${.CURDIR}/include
.for f in ${MINKAR_SRCS}
CFLAGS.${f} = ${MINKAR_INCS}
.endfor
CFLAGS += -F${FMWKS}
LDFLAGS += -F${FMWKS} -framework CoreFoundation
# SecProtocol.m's OS objects: libobjc only. Security is built before
# Foundation, which bsd.sys.mk would link for an ObjC source.
LDFLAGS += -lobjc
MK_OBJC_RUNTIME = no
CFLAGS.SecProtocol.m += -fno-objc-arc -fblocks

fmwk-install-hook:
	mkdir -p ${MINKAR_SDKROOT}/System/Library/Frameworks \
	  ${SYSROOT_DIR}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${MINKAR_SDKROOT}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${SYSROOT_DIR}/System/Library/Frameworks

.include "codesigning/codesigning.mk"

# Optimised: it was built without any -O.
CFLAGS += -O2
.include <minkar.framework.mk>
