/*
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions
 * are met:
 * 1. Redistributions of source code must retain the above copyright
 *    notice, this list of conditions and the following disclaimer.
 * 2. Redistributions in binary form must reproduce the above copyright
 *    notice, this list of conditions and the following disclaimer in the
 *    documentation and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE AUTHOR AND CONTRIBUTORS ``AS IS'' AND
 * ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
 * IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
 * ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR OR CONTRIBUTORS BE LIABLE
 * FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
 * DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
 * OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
 * HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
 * LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
 * OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
 * SUCH DAMAGE.
 */

/*
 * Minkar: transparent compression (decmpfs) for the apfs kext. A file with
 * UF_COMPRESSED keeps its data in the com.apple.decmpfs xattr, or in the
 * com.apple.ResourceFork data stream; the kernel's decmpfs layer reads them
 * through VNOP_GETXATTR and the decompressors registered for each type
 * (MinkarFSCompression: zlib, LZVN, LZFSE). As the HFS kext does, the
 * file system keeps one decmpfs_cnode per such file, sends reads and
 * page-ins of compressed files to decmpfs, and hides the two xattrs from
 * everyone but decmpfs.
 */

#include "apfs.h"

#include <sys/decmpfs.h>
#include <sys/stat.h>
#include <sys/xattr.h>

void
apfs_decmpfs_node_init(struct apfs_node *node)
{
	decmpfs_cnode *dp;

	if (node->type != VREG || !(node->bsd_flags & UF_COMPRESSED) ||
	    node->a_decmp != NULL)
		return;
	dp = decmpfs_cnode_alloc();
	if (dp == NULL)
		return;
	decmpfs_cnode_init(dp);
	node->a_decmp = dp;
}

void
apfs_decmpfs_node_free(struct apfs_node *node)
{
	if (node->a_decmp == NULL)
		return;
	decmpfs_cnode_destroy(node->a_decmp);
	decmpfs_cnode_free(node->a_decmp);
	node->a_decmp = NULL;
}

int
apfs_decmpfs_is_compressed(struct apfs_node *node)
{
	if (node->a_decmp == NULL || node->vp == NULL)
		return 0;
	return decmpfs_file_is_compressed(node->vp, node->a_decmp);
}

int
apfs_decmpfs_hides(struct apfs_node *node, vfs_context_t ctx, int options,
    const char *name)
{
	if (node->a_decmp == NULL || (options & XATTR_SHOWCOMPRESSION))
		return 0;
	// decmpfs's own reads (decmpfs_file_is_compressed among them) see everything
	if (ctx == decmpfs_ctx)
		return 0;
	if (!apfs_decmpfs_is_compressed(node))
		return 0;
	return decmpfs_hides_xattr(ctx, node->a_decmp, name);
}
