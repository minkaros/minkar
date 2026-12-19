# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# CFNetwork.framework, linked a second time once Foundation is built: the
# same framework as ../minkar, which also re-exports the URL loading classes
# from Foundation (reexported-symbols.txt). Binaries built against newer
# SDKs bind those classes to CFNetwork; Foundation defines them and links
# CFNetwork (through CoreServices), so the first link, before Foundation,
# cannot name them.

CFNETWORK_REEXPORT :=	${.PARSEDIR:tA}
CFNETWORK_SRC :=	${CFNETWORK_REEXPORT:H}/minkar
.CURDIR :=		${CFNETWORK_SRC}
.PATH:			${CFNETWORK_SRC}
LDFLAGS +=		-framework Foundation \
			-Wl,-reexported_symbols_list,${CFNETWORK_REEXPORT}/reexported-symbols.txt
.include "${CFNETWORK_SRC}/Makefile"
