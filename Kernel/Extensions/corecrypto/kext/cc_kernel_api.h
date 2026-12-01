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

/* Darwin 25's entries of struct crypto_functions (cc_kernel_api.c). */

#ifndef CC_KERNEL_API_H
#define CC_KERNEL_API_H

#include <libkern/crypto/register_crypto.h>

size_t cc_random_kmem_ctx_size(void);
void cc_random_kmem_init(crypto_random_ctx_t ctx);
void cc_random_generate(crypto_random_ctx_t ctx, void *random, size_t random_size);
void cc_random_uniform(crypto_random_ctx_t ctx, uint64_t bound, uint64_t *random);

size_t cc_digest_ctx_size(crypto_digest_alg_t alg);
void cc_digest_init(crypto_digest_alg_t alg, void *ctx, size_t ctx_size);
void cc_digest_update(crypto_digest_alg_t alg, void *ctx, size_t ctx_size,
    const void *data, size_t data_size);
void cc_digest_final(crypto_digest_alg_t alg, void *ctx, size_t ctx_size,
    void *digest, size_t digest_size);
void cc_digest(crypto_digest_alg_t alg, const void *data, size_t data_size,
    void *digest, size_t digest_size);

size_t cc_hmac_ctx_size(crypto_digest_alg_t alg);
void cc_hmac_init(crypto_digest_alg_t alg, void *ctx, size_t ctx_size,
    const void *key, size_t key_size);
void cc_hmac_update(crypto_digest_alg_t alg, void *ctx, size_t ctx_size,
    const void *data, size_t data_size);
void cc_hmac_final_generate(crypto_digest_alg_t alg, void *ctx, size_t ctx_size,
    void *tag, size_t tag_size);
bool cc_hmac_final_verify(crypto_digest_alg_t alg, void *ctx, size_t ctx_size,
    const void *tag, size_t tag_size);
void cc_hmac_generate(crypto_digest_alg_t alg, const void *key, size_t key_size,
    const void *data, size_t data_size, void *tag, size_t tag_size);
bool cc_hmac_verify(crypto_digest_alg_t alg, const void *key, size_t key_size,
    const void *data, size_t data_size, const void *tag, size_t tag_size);

#endif /* CC_KERNEL_API_H */
