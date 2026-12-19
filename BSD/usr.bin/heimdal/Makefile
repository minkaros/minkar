# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# kinit, klist, kdestroy: Heimdal 7.8.0 (BSD-3, dist/LICENSE; h5l.org),
# the Kerberos 5 macOS uses. dist/ holds the release tarball
# (sha256 fd87a207846fa650fd377219adc4b8a8193e55904d8a752c2c3715b4155d8d38,
# signature checked against Heimdal Security's key); the changes, in
# kuser/kinit.c and lib/krb5/krb5_locl.h, are marked Minkar.
#
# Heimdal builds with tools it makes itself (asn1_compile, slc,
# compile_et): they are built first for the build machine, in
# ${.OBJDIR}/host, and its configure takes them with --with-cross-tools
# for the Darwin build in ${.OBJDIR}/cross. Static libraries, the
# internal hcrypto, and none of the optional parts (OTP, KCM, AFS, the
# KDC databases, LDAP, digest, kx509); PKINIT stays (7.8 does not link
# without it). Installs kinit, kdestroy
# and klist (heimtools, which acts by the name it is run as) with their
# manuals. What configure runs on the target is answered for Darwin, and
# hcrypto uses its own algorithms, not CommonCrypto (which lacks MD4).
# Credentials go to a file cache (FILE:/tmp/krb5cc_<uid>): the API cache
# Heimdal defaults to on Apple systems needs a service Minkar lacks.
#
# Kerberos.framework is made here from the same static libraries, so that
# the programs that link it load (LibreOffice's libmergedlo, its PostgreSQL
# driver and its libcurl, for GSS-API; Cyberduck's Java runtime, for
# krb5). Its install name, compatibility version 5.0.0 and current
# version 6.0.0 are the ones those programs' load commands record. It
# exports only the 27 symbols they import (Kerberos.exports) and hides the
# rest; it installs no headers, as nothing in the tree builds against it.
# Kerberos_oids.c gives the two name-type variables RFC 2744 declares,
# which Heimdal has only as macros.
#
# GSS.framework is made the same way, for VSCodium (19 Dec 2026): the 7
# symbols it imports (GSS.exports), with its load command's install name
# and versions (1.0.0 and 1.0.0). Four of them are Heimdal's; GSS.c adds
# iterating over the credentials and three functions on credentials and
# names, from the GSS framework's documentation. Like Kerberos.framework,
# it installs no headers.

all: ${.OBJDIR}/.installed ${.OBJDIR}/.kerberos-installed ${.OBJDIR}/.gss-installed

HFLAGS =	--sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN}
H_OPTS =	--disable-shared --enable-static --without-openssl \
		--disable-otp --disable-kcm --disable-afs-support \
		--disable-ndbm-db --disable-mdb-db --without-berkeley-db \
		--disable-sqlite-cache --without-sqlite3 --without-ldap \
		--disable-digest --disable-kx509 \
		--without-readline --without-libedit --without-x \
		--disable-heimdal-documentation --without-libintl
H_DARWIN =	ac_cv_func_snprintf_working=yes ac_cv_func_vsnprintf_working=yes \
		ac_cv_func_realloc_broken=no ac_cv___function__=yes \
		krb_cv_c_bigendian=no ac_cv_func_getpwnam_r_posix=yes \
		ac_cv_func_getcwd_broken=no \
		ac_cv_header_CommonCrypto_CommonDigest_h=no \
		ac_cv_header_CommonCrypto_CommonCryptor_h=no \
		rk_cv_framework_security=no
GM =		env -u CFLAGS -u LDFLAGS -u CXXFLAGS -u MACOSX_DEPLOYMENT_TARGET \
		MAKEFLAGS="" ${TOOLS}/gmake

${.OBJDIR}/xtools/asn1_compile: ${.CURDIR}/Makefile
	sh ${ROOT_SOURCE_DIR}/tools/build/autotools-times.sh ${.CURDIR}/dist
	rm -rf ${.OBJDIR}/host ${.OBJDIR}/xtools
	mkdir -p ${.OBJDIR}/host ${.OBJDIR}/xtools
	cd ${.OBJDIR}/host && env -u CFLAGS -u LDFLAGS -u CXXFLAGS \
	    -u MACOSX_DEPLOYMENT_TARGET CC=cc PKG_CONFIG=false \
	    ${.CURDIR}/dist/configure ${H_OPTS}
	cd ${.OBJDIR}/host && ${GM} -j${.MAKE.JOBS:U1} ${NESTED_LOAD} -C include
.for d in lib/roken lib/vers lib/com_err lib/libedit lib/sl lib/asn1
	cd ${.OBJDIR}/host && ${GM} -j${.MAKE.JOBS:U1} ${NESTED_LOAD} -C ${d}
.endfor
	rsync -cL ${.OBJDIR}/host/lib/asn1/asn1_compile ${.OBJDIR}/host/lib/sl/slc \
	    ${.OBJDIR}/host/lib/com_err/compile_et ${.OBJDIR}/xtools/

${.OBJDIR}/cross/kuser/kinit: ${.OBJDIR}/xtools/asn1_compile
	rm -rf ${.OBJDIR}/cross
	mkdir -p ${.OBJDIR}/cross
	cd ${.OBJDIR}/cross && env -u CFLAGS -u LDFLAGS -u CXXFLAGS \
	    -u MACOSX_DEPLOYMENT_TARGET \
	    CC=${CC} AR=${AR} RANLIB=${RANLIB} LD=${LD} lt_cv_prog_gnu_ld=no \
	    PKG_CONFIG=false ${H_DARWIN} \
	    CFLAGS="${HFLAGS} -O2 -Wno-nullability-completeness -Wno-error -D__MINKAR__" \
	    LDFLAGS="${HFLAGS} -fuse-ld=${LD}" LIBS="-framework CoreFoundation" \
	    ${.CURDIR}/dist/configure --prefix=/usr --sysconfdir=/etc \
	    --host=${CpuArch}-apple-darwin19 \
	    --with-cross-tools=${.OBJDIR}/xtools/ ${H_OPTS}
	cd ${.OBJDIR}/cross && ${GM} -j${.MAKE.JOBS:U1} ${NESTED_LOAD} -C include
	# lib/gssapi's test programs include gkrb5_err.h but only the library's
	# objects depend on it, so with -j one may build before it exists.
	cd ${.OBJDIR}/cross && ${GM} -C lib/gssapi gkrb5_err.h
	cd ${.OBJDIR}/cross && ${GM} -j${.MAKE.JOBS:U1} ${NESTED_LOAD} -C lib
	cd ${.OBJDIR}/cross && ${GM} -j${.MAKE.JOBS:U1} ${NESTED_LOAD} -C kuser kinit kdestroy heimtools

${.OBJDIR}/.installed: ${.OBJDIR}/cross/kuser/kinit
	mkdir -p ${SYSROOT_DIR}/usr/bin ${SYSROOT_DIR}/usr/share/man/man1
	install -C -m 0555 -o 0 -g 0 ${.OBJDIR}/cross/kuser/kinit ${SYSROOT_DIR}/usr/bin/kinit
	install -C -m 0555 -o 0 -g 0 ${.OBJDIR}/cross/kuser/kdestroy ${SYSROOT_DIR}/usr/bin/kdestroy
	install -C -m 0555 -o 0 -g 0 ${.OBJDIR}/cross/kuser/heimtools ${SYSROOT_DIR}/usr/bin/klist
.for m in kinit klist kdestroy
	install -C -m 0444 ${.CURDIR}/dist/kuser/${m}.1 ${SYSROOT_DIR}/usr/share/man/man1/${m}.1
.endfor
	touch ${.TARGET}

# Kerberos.framework. The libraries libgssapi needs, in libtool's order
# (lib/gssapi/Makefile.am, lib/krb5/Makefile.am, lib/hcrypto/Makefile.am);
# ld64 loads from each archive only the objects that are used. The system
# libraries are configure's LIBS for the programs (libresolv for roken's
# DNS lookups, CoreFoundation).
KRB_FMWK =	${.OBJDIR}/Kerberos.framework
KRB_BIN =	${KRB_FMWK}/Versions/A/Kerberos
KRB_LIBS =	gssapi/.libs/libgssapi.a ntlm/.libs/libheimntlm.a \
		krb5/.libs/libkrb5.a hx509/.libs/libhx509.a \
		asn1/.libs/libasn1.a ipc/.libs/libheim-ipcc.a \
		wind/.libs/libwind.a base/.libs/libheimbase.a \
		hcrypto/.libs/libhcrypto.a com_err/.libs/libcom_err.a \
		roken/.libs/libroken.a

${.OBJDIR}/Kerberos_oids.o: ${.CURDIR}/Kerberos_oids.c ${.OBJDIR}/cross/kuser/kinit
	${CC} ${HFLAGS} -O2 -Wno-nullability-completeness \
	    -I${.OBJDIR}/cross/include -c ${.CURDIR}/Kerberos_oids.c -o ${.TARGET}

# -u makes the linker take each exported symbol from its archive.
${KRB_BIN}: ${.OBJDIR}/Kerberos_oids.o ${.CURDIR}/Kerberos.exports ${.CURDIR}/Makefile
	mkdir -p ${.TARGET:H}
	${CC} ${HFLAGS} -fuse-ld=${LD} -dynamiclib -o ${.TARGET} \
	    -Wl,-install_name,/System/Library/Frameworks/Kerberos.framework/Versions/A/Kerberos \
	    -Wl,-compatibility_version,5.0.0 -Wl,-current_version,6.0.0 \
	    -Wl,-exported_symbols_list,${.CURDIR}/Kerberos.exports \
	    $$(sed 's/^/-Wl,-u,/' ${.CURDIR}/Kerberos.exports) \
	    -Wl,-dead_strip -Wl,-dead_strip_dylibs \
	    ${.OBJDIR}/Kerberos_oids.o ${KRB_LIBS:S|^|${.OBJDIR}/cross/lib/|} \
	    -lresolv -framework CoreFoundation

${.OBJDIR}/.kerberos-installed: ${KRB_BIN}
	mkdir -p ${KRB_FMWK}/Versions/A/Resources
	(echo '<?xml version="1.0" encoding="UTF-8"?>'; \
	 echo '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">'; \
	 echo '<plist version="1.0">'; \
	 echo '<dict>'; \
	 echo '	<key>CFBundleDevelopmentRegion</key>'; \
	 echo '	<string>English</string>'; \
	 echo '	<key>CFBundleExecutable</key>'; \
	 echo '	<string>Kerberos</string>'; \
	 echo '	<key>CFBundleIdentifier</key>'; \
	 echo '	<string>org.minkar.Kerberos</string>'; \
	 echo '	<key>CFBundleInfoDictionaryVersion</key>'; \
	 echo '	<string>6.0</string>'; \
	 echo '	<key>CFBundleName</key>'; \
	 echo '	<string>Kerberos</string>'; \
	 echo '	<key>CFBundlePackageType</key>'; \
	 echo '	<string>FMWK</string>'; \
	 echo '	<key>CFBundleShortVersionString</key>'; \
	 echo '	<string>${PROD_VERSION:U1}</string>'; \
	 echo '	<key>CFBundleVersion</key>'; \
	 echo '	<string>${PROD_VERSION:U1}</string>'; \
	 echo '</dict>'; \
	 echo '</plist>') > ${KRB_FMWK}/Versions/A/Resources/Info.plist
	cd ${KRB_FMWK}/Versions && ln -sfn A Current
	cd ${KRB_FMWK} && ln -sfn Versions/Current/Kerberos Kerberos && \
	    ln -sfn Versions/Current/Resources Resources
	mkdir -p ${SYSROOT_DIR}/System/Library/Frameworks
	rsync -rlc --delete ${KRB_FMWK} ${SYSROOT_DIR}/System/Library/Frameworks/
	touch ${.TARGET}

# GSS.framework, from the same libraries and GSS.c (blocks: gss_iter_creds
# takes one).
GSS_FMWK =	${.OBJDIR}/GSS.framework
GSS_BIN =	${GSS_FMWK}/Versions/A/GSS

${.OBJDIR}/GSS.o: ${.CURDIR}/GSS.c ${.OBJDIR}/cross/kuser/kinit
	${CC} ${HFLAGS} -O2 -fblocks -Wno-nullability-completeness \
	    -I${.OBJDIR}/cross/include -c ${.CURDIR}/GSS.c -o ${.TARGET}

${GSS_BIN}: ${.OBJDIR}/GSS.o ${.CURDIR}/GSS.exports ${.CURDIR}/Makefile
	mkdir -p ${.TARGET:H}
	${CC} ${HFLAGS} -fuse-ld=${LD} -dynamiclib -o ${.TARGET} \
	    -Wl,-install_name,/System/Library/Frameworks/GSS.framework/Versions/A/GSS \
	    -Wl,-compatibility_version,1.0.0 -Wl,-current_version,1.0.0 \
	    -Wl,-exported_symbols_list,${.CURDIR}/GSS.exports \
	    $$(sed 's/^/-Wl,-u,/' ${.CURDIR}/GSS.exports) \
	    -Wl,-dead_strip -Wl,-dead_strip_dylibs \
	    ${.OBJDIR}/GSS.o ${KRB_LIBS:S|^|${.OBJDIR}/cross/lib/|} \
	    -lresolv -framework CoreFoundation

${.OBJDIR}/.gss-installed: ${GSS_BIN}
	mkdir -p ${GSS_FMWK}/Versions/A/Resources
	(echo '<?xml version="1.0" encoding="UTF-8"?>'; \
	 echo '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">'; \
	 echo '<plist version="1.0">'; \
	 echo '<dict>'; \
	 echo '	<key>CFBundleDevelopmentRegion</key>'; \
	 echo '	<string>English</string>'; \
	 echo '	<key>CFBundleExecutable</key>'; \
	 echo '	<string>GSS</string>'; \
	 echo '	<key>CFBundleIdentifier</key>'; \
	 echo '	<string>org.minkar.GSS</string>'; \
	 echo '	<key>CFBundleInfoDictionaryVersion</key>'; \
	 echo '	<string>6.0</string>'; \
	 echo '	<key>CFBundleName</key>'; \
	 echo '	<string>GSS</string>'; \
	 echo '	<key>CFBundlePackageType</key>'; \
	 echo '	<string>FMWK</string>'; \
	 echo '	<key>CFBundleShortVersionString</key>'; \
	 echo '	<string>${PROD_VERSION:U1}</string>'; \
	 echo '	<key>CFBundleVersion</key>'; \
	 echo '	<string>${PROD_VERSION:U1}</string>'; \
	 echo '</dict>'; \
	 echo '</plist>') > ${GSS_FMWK}/Versions/A/Resources/Info.plist
	cd ${GSS_FMWK}/Versions && ln -sfn A Current
	cd ${GSS_FMWK} && ln -sfn Versions/Current/GSS GSS && \
	    ln -sfn Versions/Current/Resources Resources
	mkdir -p ${SYSROOT_DIR}/System/Library/Frameworks
	rsync -rlc --delete ${GSS_FMWK} ${SYSROOT_DIR}/System/Library/Frameworks/
	touch ${.TARGET}
