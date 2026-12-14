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
 * HMAC (RFC 2104) over the kext's digests, for the function table's
 * cchmac entries. The context is the published cchmac.h layout: a digest
 * context for the inner hash, then the outer hash's state after its keyed
 * block (ostate). Written for Minkar from RFC 2104 and the table's
 * published interface (Kernel/xnu/libkern/libkern/crypto/register_crypto.h).
 */

#include <stddef.h>
#include <stdint.h>
#include <string.h>
#include <corecrypto/cc.h>
#include <corecrypto/ccdigest.h>
#include <corecrypto/cchmac.h>
#include "hmac.h"

/* The largest block of the kext's digests: SHA-384 and SHA-512's. */
#define HMAC_MAX_BLOCK	128
#define HMAC_MAX_OUTPUT	64

/*
 * The context's fields by their offsets in the published layouts (ccdigest.h,
 * cchmac.h): bit count, then state, then the pending block and its length;
 * the outer state after the aligned digest context. Copied byte by byte, so
 * no pointer is cast to a wider alignment.
 */
static uint8_t *
ctx_bytes(cchmac_ctx_t ctx)
{
	return ctx->b;
}

static size_t
state_offset(void)
{
	return sizeof(uint64_t);
}

static size_t
num_offset(const struct ccdigest_info *di)
{
	return sizeof(uint64_t) + di->state_size + di->block_size;
}

static size_t
ostate_offset(const struct ccdigest_info *di)
{
	return cc_pad_align(ccdigest_di_size(di));
}

/* The digest's state after one whole block: the context's own fields. */
static void
start_with_block(const struct ccdigest_info *di, ccdigest_ctx_t ctx, const uint8_t *block)
{
	ccdigest_init(di, ctx);
	ccdigest_update(di, ctx, di->block_size, block);
}

void
pdchmac_init_fn(const struct ccdigest_info *di, cchmac_ctx_t ctx,
    unsigned long key_len, const void *key)
{
	uint8_t k[HMAC_MAX_BLOCK];
	size_t i;

	/* K0: the key, or its digest when longer than a block, zero-padded. */
	memset(k, 0, sizeof(k));
	if (key_len > di->block_size) {
		ccdigest_di_decl(di, kctx);
		ccdigest_init(di, kctx);
		ccdigest_update(di, kctx, key_len, key);
		di->final(di, kctx, k);
		ccdigest_di_clear(di, kctx);
	} else if (key_len > 0) {
		memcpy(k, key, key_len);
	}

	/* The outer hash's state after K0 ^ opad, kept for the end. */
	for (i = 0; i < di->block_size; i++) {
		k[i] ^= 0x5c;
	}
	start_with_block(di, cchmac_digest_ctx(di, ctx), k);
	memcpy(ctx_bytes(ctx) + ostate_offset(di), ctx_bytes(ctx) + state_offset(), di->state_size);

	/* The inner hash, started with K0 ^ ipad. */
	for (i = 0; i < di->block_size; i++) {
		k[i] ^= 0x5c ^ 0x36;
	}
	start_with_block(di, cchmac_digest_ctx(di, ctx), k);
	cc_clear(sizeof(k), k);
}

void
pdchmac_update_fn(const struct ccdigest_info *di, cchmac_ctx_t ctx,
    unsigned long data_len, const void *data)
{
	ccdigest_update(di, cchmac_digest_ctx(di, ctx), data_len, data);
}

void
pdchmac_final_fn(const struct ccdigest_info *di, cchmac_ctx_t ctx, unsigned char *mac)
{
	ccdigest_ctx_t dctx = cchmac_digest_ctx(di, ctx);
	uint8_t inner[HMAC_MAX_OUTPUT];
	uint64_t nbits = di->block_size * 8;
	unsigned int num = 0;

	di->final(di, dctx, inner);
	/* The outer hash resumes from its state after the keyed block. */
	memcpy(ctx_bytes(ctx) + state_offset(), ctx_bytes(ctx) + ostate_offset(di), di->state_size);
	memcpy(ctx_bytes(ctx), &nbits, sizeof(nbits));
	memcpy(ctx_bytes(ctx) + num_offset(di), &num, sizeof(num));
	ccdigest_update(di, dctx, di->output_size, inner);
	di->final(di, dctx, mac);
	cc_clear(sizeof(inner), inner);
}

void
pdchmac_fn(const struct ccdigest_info *di, unsigned long key_len, const void *key,
    unsigned long data_len, const void *data, unsigned char *mac)
{
	cchmac_di_decl(di, ctx);

	pdchmac_init_fn(di, ctx, key_len, key);
	pdchmac_update_fn(di, ctx, data_len, data);
	pdchmac_final_fn(di, ctx, mac);
	cchmac_di_clear(di, ctx);
}
