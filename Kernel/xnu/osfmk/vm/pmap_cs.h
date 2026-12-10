/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * <vm/pmap_cs.h>: code signing in the physical map layer.
 *
 * Code signing in the pmap needs a code signing monitor, and Minkar's
 * kernel has none (<sys/code_signing.h>, CODE_SIGNING_MONITOR). The pmap
 * functions that the rest of the kernel and kexts call for it
 * (pmap_cs_configuration, the trust cache lookups) are declared in
 * <vm/pmap.h> and answer "unsupported" on x86-64 (osfmk/x86_64/pmap.c).
 * The header stays because osfmk/x86_64/pmap.c includes it and
 * osfmk/vm/Makefile installs it for kexts; nothing in the tree that is
 * built for x86-64 uses a name from it.
 *
 * Written in a clean room from its callers in the tree; the commit and
 * the clean room's record give the details.
 */

#ifndef _VM_PMAP_CS_H_
#define _VM_PMAP_CS_H_

#include <sys/cdefs.h>

#endif /* _VM_PMAP_CS_H_ */
