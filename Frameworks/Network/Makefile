# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Network.framework: path monitoring, endpoints, parameters, connections
# (TCP, UDP, TLS on Secure Transport, WebSocket, framers), listeners and
# Bonjour browsing. The public header has the path monitor's API (what C
# programs import, ~/network-importados.tsv); the rest is in the private
# header, for the Swift overlay (Libraries/swift/overlays/Network).
#
# Binaries built against a later SDK look up ProxyConfiguration in the
# framework: it re-exports libswiftNetwork (libswiftNetwork.tbd names it,
# for linking before the overlay is built).

MK_WERROR = no
FRAMEWORK = Network
FMWK_VERSION = A
FMWK_COMPAT_VERSION = 1.0.0
SRCS = object.m path.m protocols.m connection.m tls.m ws.m framer.m listener.m browser.m
HEADERS = Network.h nw_object.h interface.h path.h path_monitor.h
PRIVATE_HEADERS = NetworkPrivate.h
SUBDIR =

FMWKS = ${MINKAR_SDKROOT}/System/Library/Frameworks
# The sources include <Network/...>: include/Network is this directory.
CFLAGS += -I${.OBJDIR}/include -F${FMWKS} -fno-objc-arc -fblocks
# TLS is on Secure Transport, which its header marks deprecated.
CFLAGS += -Wno-deprecated-declarations
NW_INCLUDE = ${.OBJDIR}/include/Network
${NW_INCLUDE}:
	mkdir -p ${.TARGET:H}
	ln -sfn ${.CURDIR} ${.TARGET}
# Made before the objects (minkar.framework.mk orders these first).
_fmwk_headers = ${NW_INCLUDE}
LDFLAGS += -F${FMWKS} -framework CoreFoundation -framework Security -lobjc \
	-Wl,-reexport_library,${.CURDIR}/libswiftNetwork.tbd

fmwk-install-hook:
	mkdir -p ${MINKAR_SDKROOT}/System/Library/Frameworks \
	  ${SYSROOT_DIR}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${MINKAR_SDKROOT}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${SYSROOT_DIR}/System/Library/Frameworks

.include <minkar.framework.mk>

# network-path-test (test/): the path monitor from C, built as an app
# would be, installed in the image's /usr/local/bin.
all: install-network-path-test
${.OBJDIR}/network-path-test: ${.CURDIR}/test/network-path-test.c ${FRAMEWORK_BIN}
	# The framework re-exports libswiftNetwork, built a stage later: the
	# linker reads its stub instead.
	${CC} --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} -fblocks \
	    -F${.OBJDIR} ${.CURDIR}/test/network-path-test.c -framework Network \
	    -Wl,-dylib_file,/usr/lib/swift/libswiftNetwork.dylib:${.CURDIR}/libswiftNetwork.tbd \
	    -o ${.TARGET}

install-network-path-test: .PHONY ${.OBJDIR}/network-path-test
	mkdir -p ${SYSROOT_DIR}/usr/local/bin
	install -C -m 0755 ${.OBJDIR}/network-path-test ${SYSROOT_DIR}/usr/local/bin/network-path-test
.ORDER: fmwk-install-hook install-network-path-test
