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
 * The entries Darwin 25's kernel added to struct crypto_functions
 * (libkern/libkern/crypto/register_crypto.h): random generators, and
 * digests and HMACs named by algorithm.
 *
 * Random: the kernel's only caller is kmem (osfmk/vm/vm_map_store.c:718,
 * 1118), which sets up one generator per CPU at EARLY_BOOT, right after
 * this kext starts, and draws bounded values from it with preemption
 * disabled. libkern/libkern/crypto/rand.h states the contract: the kmem
 * generator need not be cryptographic, takes no lock once set up, does
 * not touch FP registers on Intel, and fits in CRYPTO_RANDOM_MAX_CTX_SIZE.
 * It is xoshiro256** (public domain, by Blackman and Vigna), seeded from
 * this kext's PRNG. Only kmem's generators exist, so random_generate takes
 * that kind of context.
 *
 * Digests: over this kext's ccdigest implementations. HMAC: over the
 * kext's own (algorithms/hmac.c), which the table's cchmac entries give
 * too. Nothing in the kernel calls these digest or HMAC entries yet; IPsec
 * AH and flow divert call the table's cchmac entries.
 */

#include <stddef.h>
#include <stdint.h>
#include <string.h>
#include <sys/systm.h>
#include <libkern/crypto/register_crypto.h>
#include <corecrypto/ccdigest.h>
#include <corecrypto/ccmd5.h>
#include <corecrypto/ccsha1.h>
#include <corecrypto/ccsha2.h>
#include <corecrypto/ccrng.h>
#include <corecrypto/cchmac.h>
#include "../algorithms/hmac.h"
#include "cc_kernel_api.h"

#pragma mark Random

struct kmem_rng {
	uint64_t s[4];
};

_Static_assert(sizeof(struct kmem_rng) <= CRYPTO_RANDOM_MAX_CTX_SIZE,
    "the kmem generator must fit in CRYPTO_RANDOM_MAX_CTX_SIZE");

static inline uint64_t
rotl(uint64_t x, int k)
{
	return (x << k) | (x >> (64 - k));
}

static uint64_t
kmem_rng_next(struct kmem_rng *rng)
{
	uint64_t *s = rng->s;
	uint64_t result = rotl(s[1] * 5, 7) * 9;
	uint64_t t = s[1] << 17;

	s[2] ^= s[0];
	s[3] ^= s[1];
	s[1] ^= s[2];
	s[0] ^= s[3];
	s[2] ^= t;
	s[3] = rotl(s[3], 45);
	return result;
}

size_t
cc_random_kmem_ctx_size(void)
{
	return sizeof(struct kmem_rng);
}

/* Seeded from the kext's PRNG; the time stamp counter if that fails. */
void
cc_random_kmem_init(crypto_random_ctx_t ctx)
{
	struct kmem_rng *rng = ctx;
	int error = -1;
	struct ccrng_state *state = ccrng(&error);

	if (state == NULL || ccrng_generate(state, sizeof(rng->s), rng->s) != 0) {
		uint64_t x = __builtin_ia32_rdtsc();
		for (int i = 0; i < 4; i++) {
			/* splitmix64, to spread the counter over the state */
			x += 0x9e3779b97f4a7c15ULL;
			uint64_t z = x;
			z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9ULL;
			z = (z ^ (z >> 27)) * 0x94d049bb133111ebULL;
			rng->s[i] = z ^ (z >> 31);
		}
	}
	if ((rng->s[0] | rng->s[1] | rng->s[2] | rng->s[3]) == 0) {
		rng->s[0] = 1;	/* the all-zero state would only give zeros */
	}
}

void
cc_random_generate(crypto_random_ctx_t ctx, void *random, size_t random_size)
{
	uint8_t *out = random;

	while (random_size > 0) {
		uint64_t v = kmem_rng_next(ctx);
		size_t n = random_size < sizeof(v) ? random_size : sizeof(v);
		memcpy(out, &v, n);
		out += n;
		random_size -= n;
	}
}

/* [0, bound) without bias (Lemire's multiply and reject). */
void
cc_random_uniform(crypto_random_ctx_t ctx, uint64_t bound, uint64_t *random)
{
	if (bound == 0) {
		*random = 0;
		return;
	}
	unsigned __int128 m = (unsigned __int128)kmem_rng_next(ctx) * bound;
	uint64_t low = (uint64_t)m;
	if (low < bound) {
		uint64_t threshold = -bound % bound;
		while (low < threshold) {
			m = (unsigned __int128)kmem_rng_next(ctx) * bound;
			low = (uint64_t)m;
		}
	}
	*random = (uint64_t)(m >> 64);
}

#pragma mark Digests

/* The implementations the kext's table gives (cc_functions.c). */
extern const struct ccdigest_info pdcmd5_di;
extern const struct ccdigest_info ccsha256_ltc_di;

static const struct ccdigest_info *
digest_info(crypto_digest_alg_t alg)
{
	switch (alg) {
	case CRYPTO_DIGEST_ALG_MD5:
		return &pdcmd5_di;
	case CRYPTO_DIGEST_ALG_SHA1:
		return &ccsha1_ltc_di;
	case CRYPTO_DIGEST_ALG_SHA256:
		return &ccsha256_ltc_di;
	case CRYPTO_DIGEST_ALG_SHA384:
		return &ccsha384_ltc_di;
	case CRYPTO_DIGEST_ALG_SHA512:
		return &ccsha512_ltc_di;
	default:
		return NULL;
	}
}

size_t
cc_digest_ctx_size(crypto_digest_alg_t alg)
{
	const struct ccdigest_info *di = digest_info(alg);
	return di != NULL ? ccdigest_di_size(di) : 0;
}

/* A context too small for the algorithm, or an unknown one, panics. */
static const struct ccdigest_info *
digest_info_checked(crypto_digest_alg_t alg, size_t ctx_size)
{
	const struct ccdigest_info *di = digest_info(alg);
	if (di == NULL || ctx_size < ccdigest_di_size(di)) {
		panic("corecrypto: digest %u with a context of %zu bytes", alg, ctx_size);
	}
	return di;
}

void
cc_digest_init(crypto_digest_alg_t alg, void *ctx, size_t ctx_size)
{
	ccdigest_init(digest_info_checked(alg, ctx_size), (ccdigest_ctx_t)ctx);
}

void
cc_digest_update(crypto_digest_alg_t alg, void *ctx, size_t ctx_size,
    const void *data, size_t data_size)
{
	ccdigest_update(digest_info_checked(alg, ctx_size), (ccdigest_ctx_t)ctx, data_size, data);
}

/* The digest, truncated to digest_size when that is shorter. */
void
cc_digest_final(crypto_digest_alg_t alg, void *ctx, size_t ctx_size,
    void *digest, size_t digest_size)
{
	const struct ccdigest_info *di = digest_info_checked(alg, ctx_size);
	uint8_t full[CCSHA512_OUTPUT_SIZE];

	di->final(di, (ccdigest_ctx_t)ctx, full);
	memcpy(digest, full, digest_size < di->output_size ? digest_size : di->output_size);
	memset(full, 0, sizeof(full));
}

/* The kext's one-shot digest (cc_digest.c). */
extern void pdcdigest_fn(const struct ccdigest_info *di, unsigned long len,
    const void *data, void *digest);

void
cc_digest(crypto_digest_alg_t alg, const void *data, size_t data_size,
    void *digest, size_t digest_size)
{
	const struct ccdigest_info *di = digest_info(alg);
	uint8_t full[CCSHA512_OUTPUT_SIZE];

	if (di == NULL) {
		panic("corecrypto: digest %u", alg);
	}
	pdcdigest_fn(di, data_size, data, full);
	memcpy(digest, full, digest_size < di->output_size ? digest_size : di->output_size);
	memset(full, 0, sizeof(full));
}

#pragma mark HMAC

static const struct ccdigest_info *
hmac_info_checked(crypto_digest_alg_t alg, size_t ctx_size)
{
	const struct ccdigest_info *di = digest_info(alg);
	if (di == NULL || ctx_size < cchmac_di_size(di)) {
		panic("corecrypto: HMAC %u with a context of %zu bytes", alg, ctx_size);
	}
	return di;
}

size_t
cc_hmac_ctx_size(crypto_digest_alg_t alg)
{
	const struct ccdigest_info *di = digest_info(alg);
	return di != NULL ? cchmac_di_size(di) : 0;
}

void
cc_hmac_init(crypto_digest_alg_t alg, void *ctx, size_t ctx_size,
    const void *key, size_t key_size)
{
	const struct ccdigest_info *di = hmac_info_checked(alg, ctx_size);
	pdchmac_init_fn(di, (cchmac_ctx_t)ctx, key_size, key);
}

void
cc_hmac_update(crypto_digest_alg_t alg, void *ctx, size_t ctx_size,
    const void *data, size_t data_size)
{
	const struct ccdigest_info *di = hmac_info_checked(alg, ctx_size);
	pdchmac_update_fn(di, (cchmac_ctx_t)ctx, data_size, data);
}

/* The tag, truncated to tag_size when that is shorter. */
void
cc_hmac_final_generate(crypto_digest_alg_t alg, void *ctx, size_t ctx_size,
    void *tag, size_t tag_size)
{
	const struct ccdigest_info *di = hmac_info_checked(alg, ctx_size);
	uint8_t full[CCSHA512_OUTPUT_SIZE];

	pdchmac_final_fn(di, (cchmac_ctx_t)ctx, full);
	memcpy(tag, full, tag_size < di->output_size ? tag_size : di->output_size);
	cc_clear(sizeof(full), full);
}

/*
 * A tag compared in constant time over tag_size bytes; an empty tag or one
 * longer than the digest is not accepted.
 */
static bool
tag_matches(const struct ccdigest_info *di, const uint8_t *full, const void *tag, size_t tag_size)
{
	return tag_size > 0 && tag_size <= di->output_size &&
	       cc_cmp_safe(tag_size, full, tag) == 0;
}

bool
cc_hmac_final_verify(crypto_digest_alg_t alg, void *ctx, size_t ctx_size,
    const void *tag, size_t tag_size)
{
	const struct ccdigest_info *di = hmac_info_checked(alg, ctx_size);
	uint8_t full[CCSHA512_OUTPUT_SIZE];
	bool ok;

	pdchmac_final_fn(di, (cchmac_ctx_t)ctx, full);
	ok = tag_matches(di, full, tag, tag_size);
	cc_clear(sizeof(full), full);
	return ok;
}

void
cc_hmac_generate(crypto_digest_alg_t alg, const void *key, size_t key_size,
    const void *data, size_t data_size, void *tag, size_t tag_size)
{
	const struct ccdigest_info *di = digest_info(alg);
	uint8_t full[CCSHA512_OUTPUT_SIZE];

	if (di == NULL) {
		panic("corecrypto: HMAC %u", alg);
	}
	pdchmac_fn(di, key_size, key, data_size, data, full);
	memcpy(tag, full, tag_size < di->output_size ? tag_size : di->output_size);
	cc_clear(sizeof(full), full);
}

bool
cc_hmac_verify(crypto_digest_alg_t alg, const void *key, size_t key_size,
    const void *data, size_t data_size, const void *tag, size_t tag_size)
{
	const struct ccdigest_info *di = digest_info(alg);
	uint8_t full[CCSHA512_OUTPUT_SIZE];
	bool ok;

	if (di == NULL) {
		panic("corecrypto: HMAC %u", alg);
	}
	pdchmac_fn(di, key_size, key, data_size, data, full);
	ok = tag_matches(di, full, tag, tag_size);
	cc_clear(sizeof(full), full);
	return ok;
}
